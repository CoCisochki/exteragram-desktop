import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/apple_emoji_catalog.dart';
import '../apple_emoji_atlas.dart';
import 'photo_editor_models.dart';

const List<double> _kIdMatrix = <double>[1,0,0,0,0, 0,1,0,0,0, 0,0,1,0,0, 0,0,0,1,0];

List<double> _mulColorMatrix(List<double> a, List<double> b) {
  final out = List<double>.filled(20, 0.0);
  for (var r = 0; r < 4; r++) { final ri = r * 5;
    for (var c = 0; c < 4; c++) { out[ri + c] = a[ri] * b[c] + a[ri + 1] * b[5 + c] + a[ri + 2] * b[10 + c] + a[ri + 3] * b[15 + c]; }
    out[ri + 4] = a[ri] * b[4] + a[ri + 1] * b[9] + a[ri + 2] * b[14] + a[ri + 3] * b[19] + a[ri + 4];
  }
  return out;
}

/// 4x5 matrix for `ColorFilter.matrix`, reused identically in live preview and PNG bake.
List<double> buildPhotoColorMatrix(PhotoAdjustments adj) {
  if (adj.isIdentity) return _kIdMatrix;
  var m = List<double>.of(_kIdMatrix);
  if (adj.saturation.abs() > 0.001) {
    final s = (1.0 + adj.saturation).clamp(0.0, 2.0), inv = 1.0 - s;
    const rw = 0.2126, gw = 0.7152, bw = 0.0722;
    m = _mulColorMatrix(<double>[
      inv * rw + s, inv * gw, inv * bw, 0, 0,
      inv * rw, inv * gw + s, inv * bw, 0, 0,
      inv * rw, inv * gw, inv * bw + s, 0, 0,
      0, 0, 0, 1, 0,
    ], m);
  }
  if (adj.warmth.abs() > 0.001) {
    final w = adj.warmth.clamp(-1.0, 1.0);
    m = _mulColorMatrix(<double>[1 + w * 0.18,0,0,0,0, 0,1 + w * 0.03,0,0,0, 0,0,1 - w * 0.18,0,0, 0,0,0,1,0], m);
  }
  if (adj.contrast.abs() > 0.001) {
    final c = (adj.contrast >= 0 ? 1.0 + adj.contrast * 1.2 : 1.0 + adj.contrast * 0.65).clamp(0.25, 2.5);
    final t = 128.0 * (1.0 - c);
    m = _mulColorMatrix(<double>[c,0,0,0,t, 0,c,0,0,t, 0,0,c,0,t, 0,0,0,1,0], m);
  }
  if (adj.brightness.abs() > 0.001) {
    final b = adj.brightness.clamp(-1.0, 1.0) * 90.0;
    m = _mulColorMatrix(<double>[1,0,0,0,b, 0,1,0,0,b, 0,0,1,0,b, 0,0,0,1,0], m);
  }
  return m;
}

Size orientedImageSize(Size src, int quarterTurns) =>
    (quarterTurns % 4).isOdd ? Size(src.height, src.width) : src;

void paintPhotoBaseImage(
  Canvas canvas, ui.Image srcImg, Rect destRect, {
  required int quarterTurns, required bool flipH, required bool flipV,
  required Rect cropRect, List<double>? colorMatrix,
}) {
  final srcW = srcImg.width.toDouble(), srcH = srcImg.height.toDouble();
  final turns = quarterTurns % 4;
  final rotW = turns.isOdd ? srcH : srcW, rotH = turns.isOdd ? srcW : srcH;
  final cropL = (cropRect.left * rotW).clamp(0.0, rotW - 1.0);
  final cropT = (cropRect.top * rotH).clamp(0.0, rotH - 1.0);
  final cropW = (cropRect.width * rotW).clamp(1.0, rotW - cropL);
  final cropH = (cropRect.height * rotH).clamp(1.0, rotH - cropT);
  canvas.save();
  canvas.clipRect(destRect);
  canvas.translate(destRect.left, destRect.top);
  canvas.scale(destRect.width / cropW, destRect.height / cropH);
  canvas.translate(-cropL, -cropT);
  if (flipH || flipV) {
    canvas.translate(flipH ? rotW : 0.0, flipV ? rotH : 0.0);
    canvas.scale(flipH ? -1.0 : 1.0, flipV ? -1.0 : 1.0);
  }
  if (turns == 1) { canvas.translate(rotW, 0.0); canvas.rotate(math.pi / 2); }
  else if (turns == 2) { canvas.translate(rotW, rotH); canvas.rotate(math.pi); }
  else if (turns == 3) { canvas.translate(0.0, rotH); canvas.rotate(-math.pi / 2); }
  final paint = Paint()..filterQuality = FilterQuality.high;
  if (colorMatrix != null) paint.colorFilter = ColorFilter.matrix(colorMatrix);
  canvas.drawImage(srcImg, Offset.zero, paint);
  canvas.restore();
}

void paintPhotoVignette(Canvas canvas, Rect bounds, double vignette) {
  final alpha = vignette.clamp(0.0, 1.0) * 0.85;
  if (alpha <= 0.001 || bounds.isEmpty) return;
  canvas.drawRect(bounds, Paint()
    ..shader = RadialGradient(
      center: Alignment.center, radius: 0.78, stops: const <double>[0.35, 1.0],
      colors: <Color>[Colors.transparent, Colors.black.withValues(alpha: alpha)],
    ).createShader(bounds));
}

void paintPhotoStrokes(Canvas canvas, Rect bounds, List<EditorStroke> strokes, {ui.Image? mosaicImage}) {
  if (strokes.isEmpty || bounds.isEmpty) return;
  final scale = math.min(bounds.width, bounds.height) / kEditorReferenceEdge;
  canvas.save(); canvas.clipRect(bounds);
  for (final s in strokes) {
    if (s.points.isEmpty) continue;
    final w = math.max(1.0, s.strokeWidth * scale);
    final pts = <Offset>[for (final p in s.points) Offset(bounds.left + p.dx * bounds.width, bounds.top + p.dy * bounds.height)];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    if (pts.length == 1) {
      path.lineTo(pts.first.dx + 0.01, pts.first.dy);
    } else if (s.kind == EditorBrushKind.arrow) {
      path.lineTo(pts.last.dx, pts.last.dy);
    } else {
      for (var i = 1; i < pts.length - 1; i++) {
        path.quadraticBezierTo(pts[i].dx, pts[i].dy, (pts[i].dx + pts[i + 1].dx) * 0.5, (pts[i].dy + pts[i + 1].dy) * 0.5);
      }
      path.lineTo(pts.last.dx, pts.last.dy);
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = s.kind == EditorBrushKind.marker ? w * 2.1 : (s.kind == EditorBrushKind.blur ? w * 2.8 : w);
    if (s.kind == EditorBrushKind.blur) {
      if (mosaicImage != null) {
        final m = Float64List(16)
          ..[0] = bounds.width / mosaicImage.width ..[5] = bounds.height / mosaicImage.height
          ..[10] = 1.0 ..[12] = bounds.left ..[13] = bounds.top ..[15] = 1.0;
        paint..filterQuality = FilterQuality.none..shader = ui.ImageShader(mosaicImage, TileMode.clamp, TileMode.clamp, m);
      } else { paint.color = const Color(0x9930343C); }
      canvas.drawPath(path, paint);
      continue;
    }
    paint.color = s.kind == EditorBrushKind.marker ? s.color.withValues(alpha: 0.44) : s.color;
    canvas.drawPath(path, paint);
    if (s.kind == EditorBrushKind.arrow && pts.length >= 2) {
      final delta = pts.last - pts[math.max(0, pts.length - 2)];
      if (delta.distance > 2.0) {
        final a = math.atan2(delta.dy, delta.dx), head = math.max(12.0 * scale, w * 3.8), tip = pts.last;
        canvas.drawPath(Path()
          ..moveTo(tip.dx - head * math.cos(a - 0.52), tip.dy - head * math.sin(a - 0.52))
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(tip.dx - head * math.cos(a + 0.52), tip.dy - head * math.sin(a + 0.52)), paint);
      }
    }
  }
  canvas.restore();
}

void paintPhotoTextItem(Canvas canvas, Rect bounds, EditorTextItem item) {
  if (item.text.isEmpty || bounds.isEmpty) return;
  final scale = math.min(bounds.width, bounds.height) / kEditorReferenceEdge;
  final tp = TextPainter(
    text: TextSpan(text: item.text, style: TextStyle(
      color: item.color, fontSize: item.fontSize * scale, fontWeight: FontWeight.w700, height: 1.18,
      shadows: item.boxed ? null : const <Shadow>[Shadow(color: Color(0xAA000000), blurRadius: 6, offset: Offset(0, 1.5))],
    )),
    textAlign: TextAlign.center, textDirection: TextDirection.ltr, maxLines: 6,
  )..layout(maxWidth: bounds.width * 0.9);
  final tl = Offset(bounds.left + item.position.dx * bounds.width - tp.width * 0.5, bounds.top + item.position.dy * bounds.height - tp.height * 0.5);
  if (item.boxed) {
    final px = 12.0 * scale, py = 6.0 * scale;
    final bg = item.color.computeLuminance() > 0.45 ? const Color(0xCC0D1117) : const Color(0xE6FFFFFF);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(tl.dx - px, tl.dy - py, tp.width + px * 2, tp.height + py * 2), Radius.circular(10.0 * scale)), Paint()..color = bg);
  }
  tp.paint(canvas, tl);
  tp.dispose();
}

Future<ui.Image> buildMosaicImage(ui.Image baseImg) async {
  final blocks = (math.min(baseImg.width, baseImg.height) / 36.0).round().clamp(16, 42);
  final aspect = baseImg.width / math.max(1, baseImg.height);
  final mW = aspect >= 1.0 ? math.max(1, (blocks * aspect).round()) : blocks;
  final mH = aspect >= 1.0 ? blocks : math.max(1, (blocks / aspect).round());
  final rec = ui.PictureRecorder();
  Canvas(rec).drawImageRect(baseImg, Rect.fromLTWH(0, 0, baseImg.width.toDouble(), baseImg.height.toDouble()), Rect.fromLTWH(0, 0, mW.toDouble(), mH.toDouble()), Paint()..filterQuality = FilterQuality.low);
  final pic = rec.endRecording(); final out = await pic.toImage(mW, mH); pic.dispose(); return out;
}

Future<String> renderEditedPhotoToPng(String sourcePath, PhotoEditorDocument doc, {int maxDim = 2560}) async {
  if (doc.isIdentity) return sourcePath;
  ui.Codec? codec;
  ui.Image? srcImg, baseImg, mosaicImg, outImg;
  final ownedSheets = <ui.Image>[];
  try {
    codec = await ui.instantiateImageCodec(await File(sourcePath).readAsBytes());
    srcImg = (await codec.getNextFrame()).image;
    final rot = orientedImageSize(Size(srcImg.width.toDouble(), srcImg.height.toDouble()), doc.quarterTurns);
    final cropW = (doc.cropRect.width * rot.width).clamp(16.0, rot.width);
    final cropH = (doc.cropRect.height * rot.height).clamp(16.0, rot.height);
    final scale = (maxDim > 0 && math.max(cropW, cropH) > maxDim) ? maxDim / math.max(cropW, cropH) : 1.0;
    final outW = math.max(1, (cropW * scale).round()), outH = math.max(1, (cropH * scale).round());
    final bounds = Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble());
    final baseRec = ui.PictureRecorder();
    paintPhotoBaseImage(Canvas(baseRec), srcImg, bounds, quarterTurns: doc.quarterTurns, flipH: doc.flipH, flipV: doc.flipV, cropRect: doc.cropRect, colorMatrix: doc.adjustments.isIdentity ? null : buildPhotoColorMatrix(doc.adjustments));
    final basePic = baseRec.endRecording(); baseImg = await basePic.toImage(outW, outH); basePic.dispose();
    if (doc.strokes.any((s) => s.kind == EditorBrushKind.blur)) mosaicImg = await buildMosaicImage(baseImg);
    final sheets = <int, ui.Image>{};
    for (final item in doc.emojis) {
      final hit = AppleEmojiAtlas.instance.lookup(item.emoji);
      if (hit == null || sheets.containsKey(hit.sheet)) continue;
      final cached = AppleEmojiAtlas.instance.imageForSheet(hit.sheet);
      if (cached != null) { sheets[hit.sheet] = cached; continue; }
      try {
        final sc = await ui.instantiateImageCodec((await rootBundle.load(kAppleEmojiSheetAssets[hit.sheet])).buffer.asUint8List());
        final img = (await sc.getNextFrame()).image; sc.dispose();
        sheets[hit.sheet] = img; ownedSheets.add(img);
      } on Object {}
    }
    final outRec = ui.PictureRecorder();
    final canvas = Canvas(outRec)..drawImage(baseImg, Offset.zero, Paint());
    paintPhotoVignette(canvas, bounds, doc.adjustments.vignette);
    paintPhotoStrokes(canvas, bounds, doc.strokes, mosaicImage: mosaicImg);
    for (final t in doc.texts) { paintPhotoTextItem(canvas, bounds, t); }
    final uiScale = math.min(bounds.width, bounds.height) / kEditorReferenceEdge;
    for (final item in doc.emojis) {
      final sz = 58.0 * item.scale * uiScale;
      final dst = Rect.fromCenter(center: Offset(item.position.dx * bounds.width, item.position.dy * bounds.height), width: sz, height: sz);
      final hit = AppleEmojiAtlas.instance.lookup(item.emoji);
      final sheetImg = hit != null ? sheets[hit.sheet] : null;
      if (hit != null && sheetImg != null) {
        const fullSheetPx = kAppleEmojiCols * kAppleEmojiTilePx;
        final s = sheetImg.width / fullSheetPx;
        final scaledSrc = s == 1.0
            ? hit.srcRect
            : Rect.fromLTWH(
                hit.srcRect.left * s,
                hit.srcRect.top * s,
                hit.srcRect.width * s,
                hit.srcRect.height * s,
              );
        canvas.drawImageRect(sheetImg, scaledSrc, dst, Paint()..filterQuality = FilterQuality.medium..isAntiAlias = true);
      } else {
        final tp = TextPainter(text: TextSpan(text: item.emoji, style: TextStyle(fontSize: sz * 0.85)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, dst.center - Offset(tp.width * 0.5, tp.height * 0.5)); tp.dispose();
      }
    }
    final outPic = outRec.endRecording(); outImg = await outPic.toImage(outW, outH); outPic.dispose();
    final png = await outImg.toByteData(format: ui.ImageByteFormat.png); if (png == null) return sourcePath;
    final tmp = File('${Directory.systemTemp.path}${Platform.pathSeparator}extera_photo_edit_${DateTime.now().microsecondsSinceEpoch}.png');
    await tmp.writeAsBytes(Uint8List.view(png.buffer), flush: true); return tmp.path;
  } on Object { return sourcePath; } finally {
    srcImg?.dispose(); baseImg?.dispose(); mosaicImg?.dispose(); outImg?.dispose(); codec?.dispose();
    for (final s in ownedSheets) { s.dispose(); }
  }
}
