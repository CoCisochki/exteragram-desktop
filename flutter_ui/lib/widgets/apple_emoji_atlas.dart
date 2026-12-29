import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/apple_emoji_catalog.dart';
import '../state/controllers/performance_controller.dart';

class AppleEmojiLookup {
  const AppleEmojiLookup({
    required this.sheet,
    required this.srcRect,
  });

  final int sheet;
  final Rect srcRect;
}

class AppleEmojiAtlas {
  AppleEmojiAtlas._();

  static final AppleEmojiAtlas instance = AppleEmojiAtlas._();

  final List<ui.Image?> _sheets =
      List<ui.Image?>.filled(kAppleEmojiSheetAssets.length, null);
  final List<bool> _loading =
      List<bool>.filled(kAppleEmojiSheetAssets.length, false);
  final List<ValueNotifier<int>> _sheetNotifiers = List<ValueNotifier<int>>.generate(
    kAppleEmojiSheetAssets.length,
    (_) => ValueNotifier<int>(0),
  );

  ValueListenable<int> sheetNotifier(int sheet) => _sheetNotifiers[sheet];

  ui.Image? imageForSheet(int sheet) {
    if (sheet < 0 || sheet >= _sheets.length) {
      return null;
    }
    return _sheets[sheet];
  }

  AppleEmojiLookup? lookup(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final key = normalizeAppleEmojiKey(trimmed);
    final packed = kAppleEmojiIndex[key];
    if (packed == null) {
      return null;
    }
    final sheet = packed >> 12;
    if (sheet < 0 || sheet >= kAppleEmojiSheetAssets.length) {
      return null;
    }
    final row = (packed >> 6) & 63;
    final col = packed & 63;
    final tile = kAppleEmojiTilePx.toDouble();
    return AppleEmojiLookup(
      sheet: sheet,
      srcRect: Rect.fromLTWH(col * tile, row * tile, tile, tile),
    );
  }

  void ensureLoaded(int sheet) {
    if (sheet < 0 ||
        sheet >= kAppleEmojiSheetAssets.length ||
        _sheets[sheet] != null ||
        _loading[sheet]) {
      return;
    }
    _loading[sheet] = true;
    _loadSheet(sheet);
  }

  Future<void> _loadSheet(int sheet) async {
    try {
      final data = await rootBundle.load(kAppleEmojiSheetAssets[sheet]);
      // 1024px gives 64px per emoji tile and saves ~48 MiB over 4x 2048px sheets.
      const targetWidth = 1024;
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: targetWidth,
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      _sheets[sheet] = frame.image;
      _sheetNotifiers[sheet].value++;
    } catch (_) {
      // Allow retry if asset load fails transiently.
    } finally {
      _loading[sheet] = false;
    }
  }
}

class AppleEmojiGlyph extends StatelessWidget {
  const AppleEmojiGlyph({
    super.key,
    required this.emoji,
    this.size = 22.0,
    this.style,
  });

  final String emoji;
  final double size;
  final TextStyle? style;

  Widget _buildFallback() {
    final effective = (style ?? const TextStyle()).copyWith(
      fontSize: size * 0.84,
      height: 1.0,
    );
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Text(
          emoji,
          textAlign: TextAlign.center,
          style: effective,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hit = AppleEmojiAtlas.instance.lookup(emoji);
    if (hit == null) {
      return _buildFallback();
    }
    AppleEmojiAtlas.instance.ensureLoaded(hit.sheet);
    return ValueListenableBuilder<int>(
      valueListenable: AppleEmojiAtlas.instance.sheetNotifier(hit.sheet),
      builder: (context, _, __) {
        final image = AppleEmojiAtlas.instance.imageForSheet(hit.sheet);
        if (image == null) {
          return _buildFallback();
        }
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _AppleEmojiTilePainter(
              image: image,
              srcRect: hit.srcRect,
            ),
          ),
        );
      },
    );
  }
}

class _AppleEmojiTilePainter extends CustomPainter {
  const _AppleEmojiTilePainter({
    required this.image,
    required this.srcRect,
  });

  final ui.Image image;
  final Rect srcRect;

  static final Paint _tilePaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    const fullSheetPx = kAppleEmojiCols * kAppleEmojiTilePx;
    final scale = image.width / fullSheetPx;
    final scaledSrc = scale == 1.0
        ? srcRect
        : Rect.fromLTRB(
            srcRect.left * scale,
            srcRect.top * scale,
            srcRect.right * scale,
            srcRect.bottom * scale,
          );
    canvas.drawImageRect(
      image,
      scaledSrc,
      Offset.zero & size,
      _tilePaint,
    );
  }

  @override
  bool shouldRepaint(_AppleEmojiTilePainter oldDelegate) {
    return image != oldDelegate.image || srcRect != oldDelegate.srcRect;
  }
}

List<InlineSpan> buildAppleEmojiSpans(
  String text, {
  TextStyle? style,
  double? emojiSize,
  GestureRecognizer? recognizer,
  MouseCursor? mouseCursor,
  PointerEnterEventListener? onEnter,
  PointerExitEventListener? onExit,
}) {
  if (text.isEmpty) {
    return const <InlineSpan>[];
  }
  final effectiveStyle = style ?? const TextStyle();
  final resolvedSize =
      emojiSize ?? ((effectiveStyle.fontSize ?? 14.5) * 1.15);
  final spans = <InlineSpan>[];
  final buffer = StringBuffer();

  void flushBuffer() {
    if (buffer.isNotEmpty) {
      spans.add(
        TextSpan(
          text: buffer.toString(),
          style: style,
          recognizer: recognizer,
          mouseCursor: mouseCursor,
          onEnter: onEnter,
          onExit: onExit,
        ),
      );
      buffer.clear();
    }
  }

  for (final cluster in text.characters) {
    if (AppleEmojiAtlas.instance.lookup(cluster) != null) {
      flushBuffer();
      Widget emojiChild = AppleEmojiGlyph(
        emoji: cluster,
        size: resolvedSize,
        style: effectiveStyle,
      );
      if (recognizer is TapGestureRecognizer) {
        final onTap = recognizer.onTap;
        if (onTap != null) {
          emojiChild = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: emojiChild,
          );
        }
      }
      if (mouseCursor != null || onEnter != null || onExit != null) {
        emojiChild = MouseRegion(
          cursor: mouseCursor ?? MouseCursor.defer,
          onEnter: onEnter,
          onExit: onExit,
          child: emojiChild,
        );
      }
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: emojiChild,
        ),
      );
    } else {
      buffer.write(cluster);
    }
  }
  flushBuffer();
  return spans;
}
