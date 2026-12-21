import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

enum Premium3dKind { premiumStar, goldenStar, businessCoin }

enum StarParticleMode { premium, stars, dollar }

class _RgbaTexture {
  const _RgbaTexture({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;

  double sampleG(double u, double v, {required bool repeat}) =>
      _sampleChannel(u, v, 1, repeat: repeat);

  double sampleA(double u, double v, {required bool repeat}) =>
      _sampleChannel(u, v, 3, repeat: repeat);

  void sampleRgb(
    double u,
    double v,
    Float64List outRgb, {
    required bool repeat,
  }) {
    final w = width;
    final h = height;
    if (w <= 0 || h <= 0) {
      outRgb[0] = 0.0;
      outRgb[1] = 0.0;
      outRgb[2] = 0.0;
      return;
    }
    var su = repeat ? (u - u.floorToDouble()) : u.clamp(0.0, 1.0);
    var sv = repeat ? (v - v.floorToDouble()) : v.clamp(0.0, 1.0);
    final fx = su * (w - 1);
    final fy = sv * (h - 1);
    final x0 = fx.floor();
    final y0 = fy.floor();
    final x1 = repeat ? ((x0 + 1) % w) : math.min(x0 + 1, w - 1);
    final y1 = repeat ? ((y0 + 1) % h) : math.min(y0 + 1, h - 1);
    final tx = fx - x0;
    final ty = fy - y0;
    final i00 = (y0 * w + x0) * 4;
    final i10 = (y0 * w + x1) * 4;
    final i01 = (y1 * w + x0) * 4;
    final i11 = (y1 * w + x1) * 4;
    final w00 = (1.0 - tx) * (1.0 - ty) / 255.0;
    final w10 = tx * (1.0 - ty) / 255.0;
    final w01 = (1.0 - tx) * ty / 255.0;
    final w11 = tx * ty / 255.0;
    outRgb[0] = bytes[i00] * w00 +
        bytes[i10] * w10 +
        bytes[i01] * w01 +
        bytes[i11] * w11;
    outRgb[1] = bytes[i00 + 1] * w00 +
        bytes[i10 + 1] * w10 +
        bytes[i01 + 1] * w01 +
        bytes[i11 + 1] * w11;
    outRgb[2] = bytes[i00 + 2] * w00 +
        bytes[i10 + 2] * w10 +
        bytes[i01 + 2] * w01 +
        bytes[i11 + 2] * w11;
  }

  double _sampleChannel(
    double u,
    double v,
    int ch, {
    required bool repeat,
  }) {
    final w = width;
    final h = height;
    if (w <= 0 || h <= 0) {
      return 0.0;
    }
    final su = repeat ? (u - u.floorToDouble()) : u.clamp(0.0, 1.0);
    final sv = repeat ? (v - v.floorToDouble()) : v.clamp(0.0, 1.0);
    final fx = su * (w - 1);
    final fy = sv * (h - 1);
    final x0 = fx.floor();
    final y0 = fy.floor();
    final x1 = repeat ? ((x0 + 1) % w) : math.min(x0 + 1, w - 1);
    final y1 = repeat ? ((y0 + 1) % h) : math.min(y0 + 1, h - 1);
    final tx = fx - x0;
    final ty = fy - y0;
    final c00 = bytes[(y0 * w + x0) * 4 + ch];
    final c10 = bytes[(y0 * w + x1) * 4 + ch];
    final c01 = bytes[(y1 * w + x0) * 4 + ch];
    final c11 = bytes[(y1 * w + x1) * 4 + ch];
    final top = c00 + (c10 - c00) * tx;
    final bot = c01 + (c11 - c01) * tx;
    return (top + (bot - top) * ty) / 255.0;
  }
}

class _MeshShell {
  const _MeshShell({
    required this.vertexCount,
    required this.indexCount,
    required this.vertices,
    required this.indices,
  });

  final int vertexCount;
  final int indexCount;
  final Float32List vertices; // stride 8: px,py,pz, nx,ny,nz, u,v
  final Uint16List indices;
}

class Premium3dAssets {
  Premium3dAssets._({
    required this.star,
    required this.coinShells,
    required this.starTexture,
    required this.flecksTexture,
    required this.coinBorderTexture,
  });

  final _MeshShell star;
  final List<_MeshShell> coinShells;
  final _RgbaTexture starTexture;
  final _RgbaTexture flecksTexture;
  final _RgbaTexture coinBorderTexture;

  static Future<Premium3dAssets?>? _cachedFuture;

  static Future<Premium3dAssets?> load() {
    return _cachedFuture ??= _loadInternal();
  }

  static _MeshShell _parseShell(ByteData bd, int offset) {
    if (offset + 8 > bd.lengthInBytes) {
      throw StateError('Truncated mesh shell header');
    }
    final vertexCount = bd.getUint32(offset, Endian.little);
    final indexCount = bd.getUint32(offset + 4, Endian.little);
    final vertBytes = vertexCount * 8 * 4;
    final idxBytes = indexCount * 2;
    final vertStart = offset + 8;
    final idxStart = vertStart + vertBytes;
    if (idxStart + idxBytes > bd.lengthInBytes) {
      throw StateError('Truncated mesh shell binary asset');
    }
    final vertices = Float32List(vertexCount * 8);
    for (var i = 0; i < vertices.length; i++) {
      vertices[i] = bd.getFloat32(vertStart + i * 4, Endian.little);
    }
    final indices = Uint16List(indexCount);
    for (var i = 0; i < indexCount; i++) {
      indices[i] = bd.getUint16(idxStart + i * 2, Endian.little);
    }
    return _MeshShell(
      vertexCount: vertexCount,
      indexCount: indexCount,
      vertices: vertices,
      indices: indices,
    );
  }

  static Future<_RgbaTexture> _decodeRgba(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final completer = Completer<ui.Image>();
    ui.decodeImageFromList(bytes, completer.complete);
    final image = await completer.future;
    try {
      final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (raw == null) {
        throw StateError('Failed to extract RGBA bytes from $assetPath');
      }
      return _RgbaTexture(
        bytes: raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes),
        width: image.width,
        height: image.height,
      );
    } finally {
      image.dispose();
    }
  }

  static Future<Premium3dAssets?> _loadInternal() async {
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        rootBundle.load('assets/models/star.bin'),
        rootBundle.load('assets/models/coin.bin'),
        _decodeRgba('assets/models/star_texture.png'),
        _decodeRgba('assets/models/flecks.png'),
        _decodeRgba('assets/models/coin_border.png'),
      ]);

      final starData = results[0] as ByteData;
      final star = _parseShell(starData, 0);

      final coinData = results[1] as ByteData;
      final shellCount = coinData.getUint32(0, Endian.little);
      final coinShells = <_MeshShell>[];
      var offset = 4;
      for (var i = 0; i < shellCount; i++) {
        final shell = _parseShell(coinData, offset);
        coinShells.add(shell);
        offset += 8 + shell.vertexCount * 8 * 4 + shell.indexCount * 2;
      }

      return Premium3dAssets._(
        star: star,
        coinShells: coinShells,
        starTexture: results[2] as _RgbaTexture,
        flecksTexture: results[3] as _RgbaTexture,
        coinBorderTexture: results[4] as _RgbaTexture,
      );
    } catch (e, st) {
      debugPrint('Premium3dAssets load failed: $e\n$st');
      _cachedFuture = null;
      return null;
    }
  }
}

double _cubicBezier(double x1, double y1, double x2, double y2, double t) {
  if (t <= 0.0) return 0.0;
  if (t >= 1.0) return 1.0;
  var u = t;
  for (var i = 0; i < 6; i++) {
    final inv = 1.0 - u;
    final bx = 3.0 * inv * inv * u * x1 +
        3.0 * inv * u * u * x2 +
        u * u * u -
        t;
    final dbx = 3.0 * inv * inv * x1 +
        6.0 * inv * u * (x2 - x1) +
        3.0 * u * u * (1.0 - x2);
    if (dbx.abs() < 1e-6) break;
    u = (u - bx / dbx).clamp(0.0, 1.0);
  }
  final inv = 1.0 - u;
  return 3.0 * inv * inv * u * y1 + 3.0 * inv * u * u * y2 + u * u * u;
}

double _overshoot(double t) {
  const tension = 2.0;
  final u = t - 1.0;
  return u * u * ((tension + 1.0) * u + tension) + 1.0;
}

double _easeOutQuint(double t) => _cubicBezier(0.23, 1.0, 0.32, 1.0, t);
double _easeOut(double t) => _cubicBezier(0.0, 0.0, 0.58, 1.0, t);
double _easeDefault(double t) => _cubicBezier(0.25, 0.1, 0.25, 1.0, t);

enum _TrackChannel { yaw, pitch, bob }

enum _TrackEasing { linear, defaultCurve, easeOut, easeOutQuint, overshoot }

class _GestureTrack {
  const _GestureTrack({
    required this.channel,
    required this.values,
    required this.durationMs,
    this.delayMs = 0,
    this.easing = _TrackEasing.linear,
  });

  final _TrackChannel channel;
  final List<double> values;
  final int durationMs;
  final int delayMs;
  final _TrackEasing easing;
}

class _ActiveGesture {
  _ActiveGesture(this.tracks, this.startMs)
      : totalMs = tracks.fold<int>(
          0,
          (acc, tr) => math.max(acc, tr.delayMs + tr.durationMs),
        );

  final List<_GestureTrack> tracks;
  int startMs;
  final int totalMs;
}

int _packArgb(double r, double g, double b, double a) {
  final ai = (a.clamp(0.0, 1.0) * 255.0).round();
  final ri = (r.clamp(0.0, 1.0) * 255.0).round();
  final gi = (g.clamp(0.0, 1.0) * 255.0).round();
  final bi = (b.clamp(0.0, 1.0) * 255.0).round();
  return (ai << 24) | (ri << 16) | (gi << 8) | bi;
}

class _MeshRenderBuffers {
  _MeshRenderBuffers({
    required int maxVerts,
    required int maxTris,
  })  : screenX = Float32List(maxVerts),
        screenY = Float32List(maxVerts),
        viewZ = Float32List(maxVerts),
        colors = Int32List(maxVerts),
        triA = Int32List(maxTris),
        triB = Int32List(maxTris),
        triC = Int32List(maxTris),
        triZ = Float32List(maxTris),
        triOrder = Int32List(maxTris),
        xyOut = Float32List(maxTris * 6),
        argbOut = Int32List(maxTris * 3),
        bucketCounts = Int32List(256),
        bucketOffsets = Int32List(256),
        rgbScratch = Float64List(3);

  final Float32List screenX;
  final Float32List screenY;
  final Float32List viewZ;
  final Int32List colors;

  final Int32List triA;
  final Int32List triB;
  final Int32List triC;
  final Float32List triZ;
  final Int32List triOrder;

  final Float32List xyOut;
  final Int32List argbOut;

  final Int32List bucketCounts;
  final Int32List bucketOffsets;
  final Float64List rgbScratch;
}

class _Premium3dPainter extends CustomPainter {
  _Premium3dPainter({
    required this.assets,
    required this.buffers,
    required this.kind,
    required this.yawDeg,
    required this.pitchDeg,
    required this.bob,
    required this.shimmer,
    required this.coinTime,
    required this.isDark,
    required this.repaint,
  }) : super(repaint: repaint);

  final Premium3dAssets assets;
  final _MeshRenderBuffers buffers;
  final Premium3dKind kind;
  final double Function() yawDeg;
  final double Function() pitchDeg;
  final double Function() bob;
  final double Function() shimmer;
  final double Function() coinTime;
  final bool isDark;
  final Listenable repaint;

  static const double _kCameraDistance = 100.0;
  static const double _kFovRad = 53.13 * math.pi / 180.0;
  static final double _kTanHalfFov = math.tan(_kFovRad * 0.5);
  static const double _kDegToRad = math.pi / 180.0;

  static final Paint _paint = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0.0 || size.height <= 0.0) {
      return;
    }
    final yawRad = -yawDeg() * _kDegToRad;
    final pitchRad = -pitchDeg() * _kDegToRad;
    final cY = math.cos(yawRad);
    final sY = math.sin(yawRad);
    final cP = math.cos(pitchRad);
    final sP = math.sin(pitchRad);
    final bobY = kind == Premium3dKind.businessCoin ? 0.0 : bob();

    // world = T(0, bob, 0) * Rx(-pitch) * Ry(-yaw)
    final r00 = cY;
    final r01 = 0.0;
    final r02 = sY;
    final r10 = sP * sY;
    final r11 = cP;
    final r12 = -sP * cY;
    final r20 = -cP * sY;
    final r21 = sP;
    final r22 = cP * cY;

    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final halfW = cx;
    final halfH = cy;
    final aspect = size.width / size.height;

    final buf = buffers;
    var triCount = 0;

    if (kind == Premium3dKind.businessCoin) {
      final shells = assets.coinShells;
      final t = coinTime();
      var vOffset = 0;
      for (var s = 0; s < shells.length; s++) {
        final shell = shells[s];
        final vCount = shell.vertexCount;
        final verts = shell.vertices;
        _shadeCoinShellVertices(
          shellIndex: s,
          verts: verts,
          vCount: vCount,
          vOffset: vOffset,
          r00: r00,
          r01: r01,
          r02: r02,
          r10: r10,
          r11: r11,
          r12: r12,
          r20: r20,
          r21: r21,
          r22: r22,
          cx: cx,
          cy: cy,
          halfW: halfW,
          halfH: halfH,
          aspect: aspect,
          time: t,
          night: isDark,
          buf: buf,
        );
        // Tiny sort bias keeps recessed inner disk behind logo/stars at grazing angles.
        final zBias = switch (s) {
          1 => -0.25,
          2 => 0.10,
          3 => 0.15,
          _ => 0.0,
        };
        final idxs = shell.indices;
        for (var i = 0; i < idxs.length; i += 3) {
          final a = vOffset + idxs[i];
          final b = vOffset + idxs[i + 1];
          final c = vOffset + idxs[i + 2];
          final x0 = buf.screenX[a];
          final y0 = buf.screenY[a];
          final area = (buf.screenX[b] - x0) * (buf.screenY[c] - y0) -
              (buf.screenY[b] - y0) * (buf.screenX[c] - x0);
          // Screen Y points down, so front-facing 3D CCW triangles have negative area.
          if (area >= 0.0) continue;
          buf.triA[triCount] = a;
          buf.triB[triCount] = b;
          buf.triC[triCount] = c;
          buf.triZ[triCount] =
              (buf.viewZ[a] + buf.viewZ[b] + buf.viewZ[c]) * (1.0 / 3.0) + zBias;
          triCount++;
        }
        vOffset += vCount;
      }
    } else {
      final shell = assets.star;
      final isGolden = kind == Premium3dKind.goldenStar;
      final verts = shell.vertices;
      final vCount = shell.vertexCount;
      final sh = shimmer();
      if (isGolden) {
        _shadeGoldenStarVertices(
          verts: verts,
          vCount: vCount,
          r00: r00,
          r01: r01,
          r02: r02,
          r10: r10,
          r11: r11,
          r12: r12,
          r20: r20,
          r21: r21,
          r22: r22,
          bobY: bobY,
          cx: cx,
          cy: cy,
          halfW: halfW,
          halfH: halfH,
          aspect: aspect,
          shimmer: sh,
          buf: buf,
        );
      } else {
        _shadePremiumStarVertices(
          verts: verts,
          vCount: vCount,
          r00: r00,
          r01: r01,
          r02: r02,
          r10: r10,
          r11: r11,
          r12: r12,
          r20: r20,
          r21: r21,
          r22: r22,
          bobY: bobY,
          cx: cx,
          cy: cy,
          halfW: halfW,
          halfH: halfH,
          aspect: aspect,
          shimmer: sh,
          buf: buf,
        );
      }
      final idxs = shell.indices;
      for (var i = 0; i < idxs.length; i += 3) {
        final a = idxs[i];
        final b = idxs[i + 1];
        final c = idxs[i + 2];
        final x0 = buf.screenX[a];
        final y0 = buf.screenY[a];
        final area = (buf.screenX[b] - x0) * (buf.screenY[c] - y0) -
            (buf.screenY[b] - y0) * (buf.screenX[c] - x0);
        if (area >= 0.0) continue;
        buf.triA[triCount] = a;
        buf.triB[triCount] = b;
        buf.triC[triCount] = c;
        buf.triZ[triCount] =
            (buf.viewZ[a] + buf.viewZ[b] + buf.viewZ[c]) * (1.0 / 3.0);
        triCount++;
      }
    }

    if (triCount == 0) {
      return;
    }

    // 256-bucket counting sort back-to-front (smallest/most-negative viewZ first).
    var minZ = buf.triZ[0];
    var maxZ = minZ;
    for (var i = 1; i < triCount; i++) {
      final z = buf.triZ[i];
      if (z < minZ) minZ = z;
      if (z > maxZ) maxZ = z;
    }
    final zSpan = maxZ - minZ;
    final invSpan = zSpan > 1e-5 ? (255.0 / zSpan) : 0.0;
    final counts = buf.bucketCounts;
    counts.fillRange(0, 256, 0);
    for (var i = 0; i < triCount; i++) {
      final bucket = ((buf.triZ[i] - minZ) * invSpan).toInt().clamp(0, 255);
      counts[bucket]++;
    }
    final offsets = buf.bucketOffsets;
    var sum = 0;
    for (var b = 0; b < 256; b++) {
      offsets[b] = sum;
      sum += counts[b];
    }
    final order = buf.triOrder;
    for (var i = 0; i < triCount; i++) {
      final bucket = ((buf.triZ[i] - minZ) * invSpan).toInt().clamp(0, 255);
      final dst = offsets[bucket]++;
      order[dst] = i;
    }

    final xyOut = buf.xyOut;
    final argbOut = buf.argbOut;
    final sx = buf.screenX;
    final sy = buf.screenY;
    final col = buf.colors;
    for (var i = 0; i < triCount; i++) {
      final tIdx = order[i];
      final a = buf.triA[tIdx];
      final b = buf.triB[tIdx];
      final c = buf.triC[tIdx];
      final pBase = i * 6;
      xyOut[pBase] = sx[a];
      xyOut[pBase + 1] = sy[a];
      xyOut[pBase + 2] = sx[b];
      xyOut[pBase + 3] = sy[b];
      xyOut[pBase + 4] = sx[c];
      xyOut[pBase + 5] = sy[c];
      final cBase = i * 3;
      argbOut[cBase] = col[a];
      argbOut[cBase + 1] = col[b];
      argbOut[cBase + 2] = col[c];
    }

    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.sublistView(xyOut, 0, triCount * 6),
      colors: Int32List.sublistView(argbOut, 0, triCount * 3),
    );
    canvas.drawVertices(vertices, BlendMode.dst, _paint);
    vertices.dispose();
  }

  void _shadePremiumStarVertices({
    required Float32List verts,
    required int vCount,
    required double r00,
    required double r01,
    required double r02,
    required double r10,
    required double r11,
    required double r12,
    required double r20,
    required double r21,
    required double r22,
    required double bobY,
    required double cx,
    required double cy,
    required double halfW,
    required double halfH,
    required double aspect,
    required double shimmer,
    required _MeshRenderBuffers buf,
  }) {
    // Vibrant sky-blue -> violet -> magenta-violet gradient matching mobile hero.
    const g1r = 0x5A / 255.0;
    const g1g = 0x9B / 255.0;
    const g1b = 0xFF / 255.0;
    const gmr = 0x9A / 255.0;
    const gmg = 0x6B / 255.0;
    const gmb = 0xFF / 255.0;
    const g2r = 0xD2 / 255.0;
    const g2g = 0x6B / 255.0;
    const g2b = 0xF6 / 255.0;

    // Pre-normalized half-vectors matching premium_star.frag:96-126 (viewDir = (0,0,1)).
    // angleW = normalize(vec3(0,0,1) + L)
    const l2x = -400.0, l2y = 400.0, l2z = 401.0;
    final invL2 = 1.0 / math.sqrt(l2x * l2x + l2y * l2y + l2z * l2z);
    final h2x = l2x * invL2, h2y = l2y * invL2, h2z = l2z * invL2;

    const lnx = 100.0, lny = -200.0, lnz = 401.0;
    final invLn = 1.0 / math.sqrt(lnx * lnx + lny * lny + lnz * lnz);
    final hnx = lnx * invLn, hny = lny * invLn, hnz = lnz * invLn;

    final starTex = assets.starTexture;
    final flecks = assets.flecksTexture;
    final rgb = buf.rgbScratch;

    for (var i = 0; i < vCount; i++) {
      final base = i * 8;
      final px = verts[base];
      final py = verts[base + 1];
      final pz = verts[base + 2];
      final nx = verts[base + 3];
      final ny = verts[base + 4];
      final nz = verts[base + 5];
      final u = verts[base + 6];
      final v = verts[base + 7];

      final wx = r00 * px + r01 * py + r02 * pz;
      final wy = r10 * px + r11 * py + r12 * pz + bobY;
      final wz = r20 * px + r21 * py + r22 * pz;
      final vz = wz - _kCameraDistance;
      final invD = 1.0 / (-vz * _kTanHalfFov);
      buf.screenX[i] = cx + (wx * invD / aspect) * halfW;
      buf.screenY[i] = cy - (wy * invD) * halfH;
      buf.viewZ[i] = vz;

      var nwx = r00 * nx + r01 * ny + r02 * nz;
      var nwy = r10 * nx + r11 * ny + r12 * nz;
      var nwz = r20 * nx + r21 * ny + r22 * nz;
      final invN = 1.0 / math.sqrt(nwx * nwx + nwy * nwy + nwz * nwz + 1e-12);
      nwx *= invN;
      nwy *= invN;
      nwz *= invN;

      flecks.sampleRgb(
        (u - shimmer) * 2.0,
        (v + shimmer) * 2.0,
        rgb,
        repeat: true,
      );
      var tnx = rgb[0] * 2.0 - 1.0;
      var tny = rgb[1] * 2.0 - 1.0;
      var tnz = rgb[2] * 2.0 - 1.0;
      final invTn = 1.0 / math.sqrt(tnx * tnx + tny * tny + tnz * tnz + 1e-12);
      tnx *= invTn;
      tny *= invTn;
      tnz *= invTn;

      var fnx = nwx + tnx;
      var fny = nwy + tny;
      var fnz = nwz + tnz;
      final invFn = 1.0 / math.sqrt(fnx * fnx + fny * fny + fnz * fnz + 1e-12);
      fnx *= invFn;
      fny *= invFn;
      fnz *= invFn;

      starTex.sampleRgb(u, v, rgb, repeat: false);
      final sr = rgb[0];
      final sg = rgb[1];
      final sb = rgb[2];

      final d2 = nwx * h2x + nwy * h2y + nwz * h2z;
      final specComp2 = d2 > 0.0 ? math.pow(d2, 128.0).toDouble() * 2.0 : 0.0;
      final specComp3 = nwz > 0.0 ? math.pow(nwz, 26.0).toDouble() * 0.18 : 0.0;

      final diffuse = math.max(nwz, 0.22);

      final du = u - 1.0;
      final mixVal = math.sqrt(du * du + v * v).clamp(0.0, 1.0);
      final double gr;
      final double gg;
      final double gb;
      if (mixVal < 0.5) {
        final t = mixVal * 2.0;
        gr = g1r + (gmr - g1r) * t;
        gg = g1g + (gmg - g1g) * t;
        gb = g1b + (gmb - g1b) * t;
      } else {
        final t = (mixVal - 0.5) * 2.0;
        gr = gmr + (g2r - gmr) * t;
        gg = gmg + (g2g - gmg) * t;
        gb = gmb + (g2b - gmb) * t;
      }

      final dn1 = fnx * hnx + fny * hny + fnz * hnz;
      final normalSpec1 =
          dn1 > 0.0 ? math.pow(dn1, 112.0).toDouble() * 0.36 : 0.0;
      final dn2 = fnx * h2x + fny * h2y + fnz * h2z;
      final normalSpec2 =
          dn2 > 0.0 ? math.pow(dn2, 112.0).toDouble() * 0.36 : 0.0;
      final ns = normalSpec1 + normalSpec2;
      final sp = specComp2 + specComp3;

      final ndotv = nwz.clamp(0.0, 1.0);
      final rim = math.pow(1.0 - ndotv, 2.5).toDouble() * 0.38;

      // Bake grazing diffuse into opaque RGB so overlapping star arms never bleed through.
      final shade = 0.72 + 0.28 * diffuse;
      final baseR = gr * shade + sr * sp + ns;
      final baseG = gg * shade + sg * sp + ns;
      final baseB = gb * shade + sb * sp + ns;
      final r = baseR + (0.86 - baseR) * rim;
      final g = baseG + (0.80 - baseG) * rim;
      final b = baseB + (1.0 - baseB) * rim;
      buf.colors[i] = _packArgb(r, g, b, 1.0);
    }
  }

  static double _goldenSpec(
    double lx,
    double ly,
    double lz,
    double px,
    double py,
    double pz,
    double nx,
    double ny,
    double nz,
    double ex,
    double ey,
    double ez,
    double k,
  ) {
    final dx = lx - px;
    final dy = ly - py;
    final dz = lz - pz;
    final inv = 1.0 / math.sqrt(dx * dx + dy * dy + dz * dz + 1e-12);
    final dlx = dx * inv;
    final dly = dy * inv;
    final dlz = dz * inv;
    final dnl = nx * dlx + ny * dly + nz * dlz;
    final rx = 2.0 * dnl * nx - dlx;
    final ry = 2.0 * dnl * ny - dly;
    final rz = 2.0 * dnl * nz - dlz;
    final edr = ex * rx + ey * ry + ez * rz;
    if (edr <= 0.0) return 0.0;
    return (k * edr * edr).clamp(0.0, 1.0);
  }

  void _shadeGoldenStarVertices({
    required Float32List verts,
    required int vCount,
    required double r00,
    required double r01,
    required double r02,
    required double r10,
    required double r11,
    required double r12,
    required double r20,
    required double r21,
    required double r22,
    required double bobY,
    required double cx,
    required double cy,
    required double halfW,
    required double halfH,
    required double aspect,
    required double shimmer,
    required _MeshRenderBuffers buf,
  }) {
    // grad1 = #FEC846, grad2 = #EC920A
    const g1r = 0xFE / 255.0;
    const g1g = 0xC8 / 255.0;
    const g1b = 0x46 / 255.0;
    const g2r = 0xEC / 255.0;
    const g2g = 0x92 / 255.0;
    const g2b = 0x0A / 255.0;

    final starTex = assets.starTexture;
    final flecks = assets.flecksTexture;
    final rgb = buf.rgbScratch;

    for (var i = 0; i < vCount; i++) {
      final base = i * 8;
      final px = verts[base];
      final py = verts[base + 1];
      final pz = verts[base + 2];
      final nx = verts[base + 3];
      final ny = verts[base + 4];
      final nz = verts[base + 5];
      final u = verts[base + 6];
      final v = verts[base + 7];

      final wx = r00 * px + r01 * py + r02 * pz;
      final wy = r10 * px + r11 * py + r12 * pz + bobY;
      final wz = r20 * px + r21 * py + r22 * pz;
      final vz = wz - _kCameraDistance;
      final invD = 1.0 / (-vz * _kTanHalfFov);
      buf.screenX[i] = cx + (wx * invD / aspect) * halfW;
      buf.screenY[i] = cy - (wy * invD) * halfH;
      buf.viewZ[i] = vz;

      final posx = px * 0.01 + 0.5;
      final posy = py * 0.01 + 0.5;
      final posz = pz * 0.01 + 0.5;

      final specTexture =
          starTex.sampleG(u, v, repeat: false) * nz.clamp(0.0, 1.0);
      final gx = posx - 1.0;
      final gy = posy - 1.0;
      final gradMix =
          (math.sqrt(gx * gx + gy * gy) - 0.05 * specTexture).clamp(0.0, 1.0);
      var r = g1r + (g2r - g1r) * gradMix;
      var g = g1g + (g2g - g1g) * gradMix;
      var b = g1b + (g2b - g1b) * gradMix;

      var nwx = r00 * nx + r01 * ny + r02 * nz;
      var nwy = r10 * nx + r11 * ny + r12 * nz;
      var nwz = r20 * nx + r21 * ny + r22 * nz;
      final invN = 1.0 / math.sqrt(nwx * nwx + nwy * nwy + nwz * nwz + 1e-12);
      nwx *= invN;
      nwy *= invN;
      nwz *= invN;

      flecks.sampleRgb(
        (u - 0.7 * shimmer) * 2.0,
        (v + 0.7 * shimmer) * 2.0,
        rgb,
        repeat: true,
      );
      final fx = 1.0 - rgb[0];
      final fy = 1.0 - rgb[1];
      final fz = 1.0 - rgb[2];
      final flecksNormalZ = fz / math.sqrt(fx * fx + fy * fy + fz * fz + 1e-12);

      final invEye =
          1.0 / math.sqrt(posx * posx + posy * posy + posz * posz + 1e-12);
      final ex = -posx * invEye;
      final ey = -posy * invEye;
      final ez = -posz * invEye;

      final dlx = -3.0 - posx;
      final dly = -3.0 - posy;
      final dlz = 20.0 - posz;
      final invDl = 1.0 / math.sqrt(dlx * dlx + dly * dly + dlz * dlz + 1e-12);
      final diffuse = math.max(
        nwx * dlx * invDl + nwy * dly * invDl + nwz * dlz * invDl,
        0.0,
      );

      var spec = 0.0;
      spec += specTexture *
          _goldenSpec(-1.0, 0.7, 0.2, posx, posy, posz, nwx, nwy, nwz, ex, ey, ez, 2.0) /
          6.0;
      spec += specTexture *
          _goldenSpec(8.0, 0.7, 0.5, posx, posy, posz, nwx, nwy, nwz, ex, ey, ez, 2.0) /
          6.0;
      spec += _goldenSpec(-3.0, -3.0, 0.5, posx, posy, posz, nwx, nwy, nwz, ex, ey, ez, 2.0) /
          4.0;
      spec += _goldenSpec(4.0, 3.0, 2.5, posx, posy, posz, nwx, nwy, nwz, ex, ey, ez, 1.5) /
          6.0;
      spec += _goldenSpec(-33.0, 0.5, 30.0, posx, posy, posz, nwx, nwy, nwz, ex, ey, ez, 2.0) /
          12.0;
      spec = spec.clamp(0.0, 0.7);
      final specMix = 0.8 + 0.2 * specTexture;
      spec += specMix *
          _goldenSpec(10.0, 0.5, 3.3, posx, posy, posz, nwx, nwy, nwz, ex, ey, ez, 2.0) /
          8.0;
      spec += specMix *
          _goldenSpec(-10.0, 0.5, 3.7, posx, posy, posz, nwx, nwy, nwz, ex, ey, ez, 2.0) /
          8.0;
      spec += specMix *
          _goldenSpec(0.5, 12.0, 1.5, posx, posy, posz, nwx, nwy, nwz, ex, ey, ez, 2.0) /
          8.0;
      spec = spec.clamp(0.0, 0.9);

      final shade = 0.8 + 0.3 * diffuse;
      r *= shade;
      g *= shade;
      b *= shade;

      final specMul = 1.8 + 0.2 * specTexture;
      final sr = specMul * g1r;
      final sg = specMul * g1g;
      final sb = specMul * g1b;
      r += (sr - r) * spec;
      g += (sg - g) * spec;
      b += (sb - b) * spec;

      final flecksSpec = _goldenSpec(
        1.2,
        -0.2,
        0.5,
        posx,
        posy,
        posz,
        nwx,
        nwy,
        nwz,
        ex,
        ey,
        ez,
        2.0,
      );
      final fm = (flecksSpec * nz.abs() * flecksNormalZ).clamp(0.2, 0.3) - 0.2;
      r += (sr - r) * fm;
      g += (sg - g) * fm;
      b += (sb - b) * fm;

      buf.colors[i] = _packArgb(r, g, b, 1.0);
    }
  }

  void _shadeCoinShellVertices({
    required int shellIndex,
    required Float32List verts,
    required int vCount,
    required int vOffset,
    required double r00,
    required double r01,
    required double r02,
    required double r10,
    required double r11,
    required double r12,
    required double r20,
    required double r21,
    required double r22,
    required double cx,
    required double cy,
    required double halfW,
    required double halfH,
    required double aspect,
    required double time,
    required bool night,
    required _MeshRenderBuffers buf,
  }) {
    final borderTex = assets.coinBorderTexture;
    final flecks = assets.flecksTexture;
    final rgb = buf.rgbScratch;

    for (var i = 0; i < vCount; i++) {
      final base = i * 8;
      final dst = vOffset + i;
      final px = verts[base];
      final py = verts[base + 1];
      final pz = verts[base + 2];
      final nx = verts[base + 3];
      final ny = verts[base + 4];
      final nz = verts[base + 5];
      final origU = verts[base + 6];
      final origV = verts[base + 7];

      final wx = r00 * px + r01 * py + r02 * pz;
      final wy = r10 * px + r11 * py + r12 * pz;
      final wz = r20 * px + r21 * py + r22 * pz;
      final vz = wz - _kCameraDistance;
      final invD = 1.0 / (-vz * _kTanHalfFov);
      buf.screenX[dst] = cx + (wx * invD / aspect) * halfW;
      buf.screenY[dst] = cy - (wy * invD) * halfH;
      buf.viewZ[dst] = vz;

      var uvx = origU;
      var uvy = origV;
      if (shellIndex == 2) {
        final su = uvx * 2.0;
        final sv = uvy * 2.0;
        uvx = su - su.floorToDouble();
        uvy = sv - sv.floorToDouble();
      }
      uvx = 1.0 - uvx;

      final diagonal = (((uvx + uvy) * 0.5) - 0.15) / 0.6;
      final diag = diagonal.clamp(0.0, 1.0);
      double r, g, b;
      if (shellIndex == 0) {
        r = 0.95686 + (0.46274 - 0.95686) * diag;
        g = 0.47451 + (0.49411 - 0.47451) * diag;
        b = 0.93725 + (0.99600 - 0.93725) * diag;
      } else if (shellIndex == 3) {
        r = 0.95686 + (0.46274 - 0.95686) * diag;
        g = 0.47451 + (0.49411 - 0.47451) * diag;
        b = 0.93725 + (0.99600 - 0.93725) * diag;
        r += (1.0 - r) * 0.3;
        g += (1.0 - g) * 0.3;
        b += (1.0 - b) * 0.3;
      } else if (shellIndex == 1) {
        r = 0.67059 + (0.39608 - 0.67059) * diag;
        g = 0.25490 + (0.18824 - 0.25490) * diag;
        b = 0.80000 + (0.98039 - 0.80000) * diag;
      } else {
        final lt = ((uvy - 0.1) / 0.8).clamp(0.0, 1.0);
        r = 0.91373 + (0.67451 - 0.91373) * lt;
        g = 0.62353 + (0.58824 - 0.62353) * lt;
        b = 0.99608 + (1.00000 - 0.99608) * lt;
        final borderA = borderTex.sampleA(origU, origV, repeat: false);
        final whiteMix = 0.1 + 0.45 * borderA;
        r += (1.0 - r) * whiteMix;
        g += (1.0 - g) * whiteMix;
        b += (1.0 - b) * whiteMix;
        if (night) {
          r *= 0.94;
          g *= 0.94;
          b *= 0.94;
        }
      }

      final posx = px * 0.01 + 0.5;
      final posy = py * 0.01 + 0.5;
      final posz = pz * 0.01 + 0.5;

      var nwx = r00 * nx + r01 * ny + r02 * nz;
      var nwy = r10 * nx + r11 * ny + r12 * nz;
      var nwz = r20 * nx + r21 * ny + r22 * nz;
      final invN = 1.0 / math.sqrt(nwx * nwx + nwy * nwy + nwz * nwz + 1e-12);
      nwx *= invN;
      nwy *= invN;
      nwz *= invN;

      final invEye =
          1.0 / math.sqrt(posx * posx + posy * posy + posz * posz + 1e-12);
      final ex = -posx * invEye;
      final ey = -posy * invEye;
      final ez = -posz * invEye;

      final flx = 0.5 - posx;
      final fly = 0.5 - posy;
      final flz = 0.5 - posz;
      final invFl = 1.0 / math.sqrt(flx * flx + fly * fly + flz * flz + 1e-12);
      final flnx = flx * invFl;
      final flny = fly * invFl;
      final flnz = flz * invFl;
      final dfn = nwx * flnx + nwy * flny + nwz * flnz;
      final frx = 2.0 * dfn * nwx - flnx;
      final fry = 2.0 * dfn * nwy - flny;
      final frz = 2.0 * dfn * nwz - flnz;
      final fdot = ex * frx + ey * fry + ez * frz;
      final flecksSpec = fdot > 0.0 ? math.pow(fdot, 8.0).toDouble() : 0.0;

      flecks.sampleRgb(
        (uvx * 1.3 + 0.02 * time) * 2.0,
        (uvy * 1.3 + 0.06 * time) * 2.0,
        rgb,
        repeat: true,
      );
      var fnx = rgb[0] * 2.0 - 1.0;
      var fny = rgb[1] * 2.0 - 1.0;
      var fnz = rgb[2] * 2.0 - 1.0;
      final invFn = 1.0 / math.sqrt(fnx * fnx + fny * fny + fnz * fnz + 1e-12);
      fnx *= invFn;
      fny *= invFn;
      fnz *= invFn;

      nwx += flecksSpec * fnx;
      nwy += flecksSpec * fny;
      nwz += flecksSpec * fnz;
      final invN2 = 1.0 / math.sqrt(nwx * nwx + nwy * nwy + nwz * nwz + 1e-12);
      nwx *= invN2;
      nwy *= invN2;
      nwz *= invN2;

      final dlx = -3.0 - posx;
      final dly = -3.0 - posy;
      final dlz = 20.0 - posz;
      final invDl = 1.0 / math.sqrt(dlx * dlx + dly * dly + dlz * dlz + 1e-12);
      final diffuse = math.max(
        nwx * dlx * invDl + nwy * dly * invDl + nwz * dlz * invDl,
        0.0,
      );

      var spec = 0.0;
      final s1x = -3.0 - posx;
      final s1y = -3.0 - posy;
      final s1z = 0.5 - posz;
      final invS1 = 1.0 / math.sqrt(s1x * s1x + s1y * s1y + s1z * s1z + 1e-12);
      final l1x = s1x * invS1, l1y = s1y * invS1, l1z = s1z * invS1;
      final dn1 = nwx * l1x + nwy * l1y + nwz * l1z;
      final edr1 = ex * (2.0 * dn1 * nwx - l1x) +
          ey * (2.0 * dn1 * nwy - l1y) +
          ez * (2.0 * dn1 * nwz - l1z);
      if (edr1 > 0.0) {
        spec += 2.0 * edr1 * edr1;
      }

      final s2x = -3.0 - posx;
      final s2y = 0.5 - posy;
      final s2z = 30.0 - posz;
      final invS2 = 1.0 / math.sqrt(s2x * s2x + s2y * s2y + s2z * s2z + 1e-12);
      final l2x = s2x * invS2, l2y = s2y * invS2, l2z = s2z * invS2;
      final dn2 = nwx * l2x + nwy * l2y + nwz * l2z;
      final edr2 = ex * (2.0 * dn2 * nwx - l2x) +
          ey * (2.0 * dn2 * nwy - l2y) +
          ez * (2.0 * dn2 * nwz - l2z);
      if (edr2 > 0.0) {
        spec += (shellIndex == 1 ? 1.5 : 0.5) * math.pow(edr2, 32.0).toDouble();
      }
      if (shellIndex >= 1) {
        spec *= 0.25;
      }

      final shade = 0.94 + 0.22 * diffuse;
      final sm = spec.clamp(0.0, 1.0);
      r = r * shade;
      g = g * shade;
      b = b * shade;
      r += (1.0 - r) * sm;
      g += (1.0 - g) * sm;
      b += (1.0 - b) * sm;

      buf.colors[dst] = _packArgb(r, g, b, 1.0);
    }
  }

  @override
  bool shouldRepaint(covariant _Premium3dPainter oldDelegate) {
    return oldDelegate.assets != assets ||
        oldDelegate.kind != kind ||
        oldDelegate.isDark != isDark;
  }
}

class Premium3dHeroWidget extends StatefulWidget {
  const Premium3dHeroWidget({
    super.key,
    required this.kind,
    this.size = 140,
    this.animationsEnabled = true,
    this.overrideYaw,
    this.overridePitch,
    this.interactive = true,
    this.isDark = true,
  });

  final Premium3dKind kind;
  final double size;
  final bool animationsEnabled;
  final double? overrideYaw;
  final double? overridePitch;
  final bool interactive;
  final bool isDark;

  @override
  State<Premium3dHeroWidget> createState() => _Premium3dHeroWidgetState();
}

class _Premium3dHeroWidgetState extends State<Premium3dHeroWidget>
    with SingleTickerProviderStateMixin {
  static const int _kEnterDelayMs = 200;
  static const int _kBackDurationMs = 600;
  static const int _kIdleDelayMs = 2000;
  static const int _kCoinSpinMs = 3000;
  static const double _kMaxPitch = 50.0;

  Premium3dAssets? _assets;
  _MeshRenderBuffers? _buffers;

  late final Ticker _ticker;
  final ValueNotifier<int> _frameTick = ValueNotifier<int>(0);
  final math.Random _rng = math.Random();
  final List<int> _idleBag = <int>[];

  Timer? _enterTimer;
  _ActiveGesture? _gesture;
  int _idleAtMs = 0;
  int _lastMs = 0;
  bool _dragging = false;

  double _yaw = 0.0;
  double _pitch = 0.0;
  double _bob = 0.0;
  double _shimmer = 0.0;
  double _coinTime = 0.0;

  bool get _hasOverride =>
      widget.overrideYaw != null || widget.overridePitch != null;

  bool get _shouldAnimate => widget.animationsEnabled && !_hasOverride;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _loadAssets();
    if (_shouldAnimate) {
      _scheduleEnter();
    }
  }

  Future<void> _loadAssets() async {
    final assets = await Premium3dAssets.load();
    if (!mounted || assets == null) {
      return;
    }
    final maxVerts = widget.kind == Premium3dKind.businessCoin
        ? assets.coinShells.fold<int>(0, (acc, s) => acc + s.vertexCount)
        : assets.star.vertexCount;
    final maxTris = widget.kind == Premium3dKind.businessCoin
        ? assets.coinShells.fold<int>(0, (acc, s) => acc + s.indexCount ~/ 3)
        : assets.star.indexCount ~/ 3;
    setState(() {
      _assets = assets;
      _buffers = _MeshRenderBuffers(maxVerts: maxVerts, maxTris: maxTris);
    });
    if (_shouldAnimate && !_ticker.isActive) {
      _lastMs = _nowMs;
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(covariant Premium3dHeroWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind && _assets != null) {
      final assets = _assets!;
      final maxVerts = widget.kind == Premium3dKind.businessCoin
          ? assets.coinShells.fold<int>(0, (acc, s) => acc + s.vertexCount)
          : assets.star.vertexCount;
      final maxTris = widget.kind == Premium3dKind.businessCoin
          ? assets.coinShells.fold<int>(0, (acc, s) => acc + s.indexCount ~/ 3)
          : assets.star.indexCount ~/ 3;
      _buffers = _MeshRenderBuffers(maxVerts: maxVerts, maxTris: maxTris);
      _gesture = null;
      _idleBag.clear();
    }
    if (_shouldAnimate) {
      if (_assets != null && !_ticker.isActive) {
        _lastMs = _nowMs;
        _ticker.start();
      }
      if (!oldWidget.animationsEnabled) {
        _scheduleIdle(_kIdleDelayMs);
      }
    } else {
      _enterTimer?.cancel();
      _enterTimer = null;
      if (_ticker.isActive) {
        _ticker.stop();
      }
      _gesture = null;
      _idleAtMs = 0;
      _yaw = 0.0;
      _pitch = 0.0;
      _bob = 0.0;
      _shimmer = 0.0;
      _coinTime = 0.0;
      _frameTick.value++;
    }
  }

  @override
  void dispose() {
    _enterTimer?.cancel();
    _ticker.dispose();
    _frameTick.dispose();
    super.dispose();
  }

  void _scheduleEnter() {
    _enterTimer?.cancel();
    _enterTimer = Timer(const Duration(milliseconds: _kEnterDelayMs), () {
      if (!mounted || !_shouldAnimate || _dragging) {
        return;
      }
      _yaw -= 360.0;
      _startBackSpring(fling: false);
    });
  }

  void _scheduleIdle(int delayMs) {
    _idleAtMs = _nowMs + delayMs;
  }

  void _play(List<_GestureTrack> tracks) {
    _idleAtMs = 0;
    _gesture = _ActiveGesture(tracks, _nowMs);
  }

  void _startBackSpring({bool fling = true}) {
    final fromYaw = _yaw;
    final fromPitch = _pitch;
    final fromBob = _bob;
    _play(<_GestureTrack>[
      _GestureTrack(
        channel: _TrackChannel.yaw,
        values: <double>[fromYaw, 0.0],
        durationMs: _kBackDurationMs,
        easing: _TrackEasing.overshoot,
      ),
      _GestureTrack(
        channel: _TrackChannel.pitch,
        values: <double>[fromPitch, 0.0],
        durationMs: _kBackDurationMs,
        easing: _TrackEasing.overshoot,
      ),
      if (widget.kind != Premium3dKind.businessCoin)
        _GestureTrack(
          channel: _TrackChannel.bob,
          values: <double>[fromBob, 0.0],
          durationMs: _kBackDurationMs,
          easing: _TrackEasing.overshoot,
        ),
    ]);
    if (fling) {
      final strength = fromYaw.abs() + fromPitch.abs();
      if (strength > 0.0) {
        TelegramStarParticlesWidget.maybeFling(context, strength);
      }
    }
  }

  void _startIdleGesture() {
    if (widget.kind == Premium3dKind.businessCoin) {
      _play(const <_GestureTrack>[
        _GestureTrack(
          channel: _TrackChannel.yaw,
          values: <double>[0.0, 360.0],
          durationMs: _kCoinSpinMs,
          easing: _TrackEasing.easeOutQuint,
        ),
      ]);
      return;
    }
    if (_idleBag.isEmpty) {
      _idleBag.addAll(const <int>[0, 1, 2, 3, 4]);
      for (var i = _idleBag.length - 1; i > 0; i--) {
        final j = _rng.nextInt(i + 1);
        final tmp = _idleBag[i];
        _idleBag[i] = _idleBag[j];
        _idleBag[j] = tmp;
      }
    }
    final pick = _idleBag.removeLast();
    switch (pick) {
      case 0:
        final variant = _rng.nextInt(4);
        if (variant == 0) {
          _play(const <_GestureTrack>[
            _GestureTrack(
              channel: _TrackChannel.pitch,
              values: <double>[0.0, 48.0],
              durationMs: 2300,
              easing: _TrackEasing.easeOutQuint,
            ),
            _GestureTrack(
              channel: _TrackChannel.pitch,
              values: <double>[48.0, 0.0],
              delayMs: 2300,
              durationMs: 500,
              easing: _TrackEasing.overshoot,
            ),
          ]);
        } else {
          final target = variant == 2 ? -485.0 : 485.0;
          _play(<_GestureTrack>[
            _GestureTrack(
              channel: _TrackChannel.yaw,
              values: <double>[0.0, target],
              durationMs: 3000,
              easing: _TrackEasing.easeOutQuint,
            ),
            _GestureTrack(
              channel: _TrackChannel.yaw,
              values: <double>[target, 0.0],
              delayMs: 3000,
              durationMs: 1000,
              easing: _TrackEasing.overshoot,
            ),
          ]);
        }
        break;
      case 1:
        _play(const <_GestureTrack>[
          _GestureTrack(
            channel: _TrackChannel.yaw,
            values: <double>[0.0, 360.0],
            durationMs: 8000,
            easing: _TrackEasing.defaultCurve,
          ),
        ]);
        break;
      case 2:
        _play(const <_GestureTrack>[
          _GestureTrack(
            channel: _TrackChannel.yaw,
            values: <double>[0.0, 184.0],
            durationMs: 600,
            easing: _TrackEasing.easeOut,
          ),
          _GestureTrack(
            channel: _TrackChannel.pitch,
            values: <double>[0.0, 50.0],
            durationMs: 600,
            easing: _TrackEasing.easeOut,
          ),
          _GestureTrack(
            channel: _TrackChannel.yaw,
            values: <double>[180.0, 0.0],
            delayMs: 10000,
            durationMs: 800,
            easing: _TrackEasing.overshoot,
          ),
          _GestureTrack(
            channel: _TrackChannel.pitch,
            values: <double>[60.0, 0.0],
            delayMs: 10000,
            durationMs: 800,
            easing: _TrackEasing.overshoot,
          ),
          _GestureTrack(
            channel: _TrackChannel.bob,
            values: <double>[0.0, 2.0, -3.0, 2.0, -1.0, 2.0, -3.0, 2.0, -1.0, 0.0],
            durationMs: 10000,
            easing: _TrackEasing.linear,
          ),
        ]);
        break;
      default:
        _play(const <_GestureTrack>[
          _GestureTrack(
            channel: _TrackChannel.yaw,
            values: <double>[0.0, 180.0],
            durationMs: 600,
            easing: _TrackEasing.defaultCurve,
          ),
          _GestureTrack(
            channel: _TrackChannel.yaw,
            values: <double>[180.0, 360.0],
            delayMs: 2000,
            durationMs: 600,
            easing: _TrackEasing.defaultCurve,
          ),
        ]);
        break;
    }
  }

  void _onTick(Duration _) {
    final now = _nowMs;
    final dtMs = (now - _lastMs).clamp(1, 66);
    _lastMs = now;
    final dt = dtMs / 1000.0;

    _shimmer += dt * 0.03;
    _shimmer -= _shimmer.floorToDouble();
    _coinTime += dt;
    if (_coinTime >= 50.0) {
      _coinTime -= 50.0 * (_coinTime / 50.0).floorToDouble();
    }

    final g = _gesture;
    if (g != null) {
      final elapsed = now - g.startMs;
      for (final tr in g.tracks) {
        if (elapsed < tr.delayMs) continue;
        final local = math.min(elapsed - tr.delayMs, tr.durationMs);
        final t = tr.durationMs > 0 ? local / tr.durationMs : 1.0;
        final eased = switch (tr.easing) {
          _TrackEasing.linear => t,
          _TrackEasing.defaultCurve => _easeDefault(t),
          _TrackEasing.easeOut => _easeOut(t),
          _TrackEasing.easeOutQuint => _easeOutQuint(t),
          _TrackEasing.overshoot => _overshoot(t),
        };
        final vals = tr.values;
        final last = vals.length - 1;
        double value;
        if (last <= 0) {
          value = vals.isEmpty ? 0.0 : vals.first;
        } else if (last == 1) {
          value = vals[0] + eased * (vals[1] - vals[0]);
        } else {
          final pos = eased * last;
          final seg = pos.floor().clamp(0, last - 1);
          final localFrac = pos - seg;
          value = vals[seg] + localFrac * (vals[seg + 1] - vals[seg]);
        }
        switch (tr.channel) {
          case _TrackChannel.yaw:
            _yaw = value;
            break;
          case _TrackChannel.pitch:
            _pitch = value;
            break;
          case _TrackChannel.bob:
            _bob = value;
            break;
        }
      }
      if (elapsed >= g.totalMs) {
        _yaw = 0.0;
        _gesture = null;
        _scheduleIdle(_kIdleDelayMs);
      }
    } else if (_idleAtMs != 0 && now >= _idleAtMs && !_dragging) {
      _idleAtMs = 0;
      _startIdleGesture();
    }

    _frameTick.value++;
  }

  void _onTap() {
    if (!widget.interactive || !_shouldAnimate) {
      return;
    }
    _yaw -= 360.0;
    _startBackSpring(fling: false);
    TelegramStarParticlesWidget.maybeFling(context, 120.0);
  }

  void _onPanStart(DragStartDetails _) {
    if (!widget.interactive || !_shouldAnimate) {
      return;
    }
    _dragging = true;
    _gesture = null;
    _idleAtMs = 0;
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (!_dragging) {
      return;
    }
    _yaw -= details.delta.dx * 0.5;
    _pitch = (_pitch - details.delta.dy * 0.3).clamp(-_kMaxPitch, _kMaxPitch);
    if (!_ticker.isActive) {
      _frameTick.value++;
    }
  }

  void _onPanEnd() {
    if (!_dragging) {
      return;
    }
    _dragging = false;
    _startBackSpring(fling: true);
  }

  @override
  Widget build(BuildContext context) {
    final assets = _assets;
    final buffers = _buffers;
    if (assets == null || buffers == null) {
      return SizedBox(width: widget.size, height: widget.size);
    }

    Widget painted = RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          painter: _Premium3dPainter(
            assets: assets,
            buffers: buffers,
            kind: widget.kind,
            yawDeg: () => widget.overrideYaw ?? _yaw,
            pitchDeg: () => widget.overridePitch ?? _pitch,
            bob: () => _bob,
            shimmer: () => _shimmer,
            coinTime: () => _coinTime,
            isDark: widget.isDark,
            repaint: _frameTick,
          ),
        ),
      ),
    );

    if (widget.interactive && _shouldAnimate) {
      painted = MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _onTap,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: (_) => _onPanEnd(),
          onPanCancel: _onPanEnd,
          child: painted,
        ),
      );
    }
    return painted;
  }
}

class TelegramStarParticlesController {
  void Function(double strength)? _onFling;

  void fling(double strength) => _onFling?.call(strength);

  void _attach(void Function(double strength) cb) => _onFling = cb;
  void _detach() => _onFling = null;
}

class _StarParticlesScope extends InheritedWidget {
  const _StarParticlesScope({
    required this.onFling,
    required super.child,
  });

  final void Function(double strength) onFling;

  @override
  bool updateShouldNotify(covariant _StarParticlesScope oldWidget) =>
      onFling != oldWidget.onFling;
}

class _StarParticle {
  int sizeIndex = 0;
  double radiusFactor = 0.0;
  double angle = 0.0;
  double alpha = 1.0;
  int colorIndex = 0;
  double flipProgress = 0.0;
  int birthMs = 0;
  int deathMs = 0;
  double distance = 0.0;
}

class _ParticleSprite {
  const _ParticleSprite({
    required this.image,
    required this.logicalSize,
  });

  final ui.Image image;
  final double logicalSize;
}

class _StarParticlesPainter extends CustomPainter {
  _StarParticlesPainter({
    required this.particles,
    required this.sprites,
    required this.mode,
    required this.fieldAngles,
    required this.nowMs,
    required this.repaint,
  }) : super(repaint: repaint);

  final List<_StarParticle> particles;
  final List<List<_ParticleSprite>> sprites;
  final StarParticleMode mode;
  final List<double> fieldAngles;
  final int Function() nowMs;
  final Listenable repaint;

  static final Paint _paint = Paint()..filterQuality = FilterQuality.low;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || sprites.isEmpty || particles.isEmpty) {
      return;
    }
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final rx = size.width * 0.44;
    final ry = size.height * 0.48;
    final rBase = math.max(1.0, math.min(rx, ry));
    final now = nowMs();

    for (final pt in particles) {
      final age = now - pt.birthMs;
      final remaining = pt.deathMs - now;
      if (age < 0 || remaining <= 0) {
        continue;
      }
      final appear = (age / 200.0).clamp(0.0, 1.0);
      final scale = _overshoot(appear);
      if (scale <= 0.0) {
        continue;
      }
      final fade = (remaining / 150.0).clamp(0.0, 1.0);
      final alpha = (pt.alpha * fade).clamp(0.0, 1.0);
      if (alpha <= 0.01) {
        continue;
      }

      final rf = pt.radiusFactor + (pt.distance / rBase);
      final theta = pt.angle +
          (mode == StarParticleMode.dollar ? 0.0 : fieldAngles[pt.sizeIndex]);
      final px = cx + rf * rx * math.cos(theta);
      final py = cy + rf * ry * math.sin(theta);

      final sprite = sprites[pt.sizeIndex][pt.colorIndex];
      final side = sprite.logicalSize * scale;
      final src = Rect.fromLTWH(
        0.0,
        0.0,
        sprite.image.width.toDouble(),
        sprite.image.height.toDouble(),
      );
      _paint.color = Color.fromARGB((alpha * 255.0).round(), 255, 255, 255);

      if (mode == StarParticleMode.dollar && pt.sizeIndex == 0) {
        final flip = math.cos(math.pi * pt.flipProgress);
        canvas.save();
        canvas.translate(px, py);
        canvas.scale(flip, 1.0);
        canvas.drawImageRect(
          sprite.image,
          src,
          Rect.fromCenter(center: Offset.zero, width: side, height: side),
          _paint,
        );
        canvas.restore();
      } else {
        canvas.drawImageRect(
          sprite.image,
          src,
          Rect.fromCenter(center: Offset(px, py), width: side, height: side),
          _paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StarParticlesPainter oldDelegate) {
    return oldDelegate.mode != mode || oldDelegate.sprites != sprites;
  }
}

class TelegramStarParticlesWidget extends StatefulWidget {
  const TelegramStarParticlesWidget({
    super.key,
    required this.mode,
    required this.child,
    this.speedMultiplier = 1.0,
    this.particleCountOverride,
    this.animationsEnabled = true,
    this.controller,
  });

  final StarParticleMode mode;
  final Widget child;
  final double speedMultiplier;
  final int? particleCountOverride;
  final bool animationsEnabled;
  final TelegramStarParticlesController? controller;

  static void maybeFling(BuildContext context, double strength) {
    context
        .getInheritedWidgetOfExactType<_StarParticlesScope>()
        ?.onFling(strength);
  }

  @override
  State<TelegramStarParticlesWidget> createState() =>
      _TelegramStarParticlesWidgetState();
}

class _TelegramStarParticlesWidgetState
    extends State<TelegramStarParticlesWidget>
    with SingleTickerProviderStateMixin {
  static const int _kColorSteps = 8;
  static const double _kFatness = 0.74;
  static const double _kBoundsFactor = 1.6;
  static const double _kDriftDp = 4.0;
  static const double _kDriftDivisor = 660.0;
  static const double _kDollarSpawnChance = 0.13;
  static const double _kDollarSpeedScale = 2.5;
  static const double _kDollarLifeScale = 2.5;
  static const double _kDollarSpawnRadiusFactor = 0.2;
  static const double _kDollarFlipPerSecond = 1.1;
  static const List<double> _kRotDegPerSec = <double>[9.0, 7.2, 6.0];

  late final Ticker _ticker;
  final ValueNotifier<int> _frameTick = ValueNotifier<int>(0);
  final math.Random _rng = math.Random();
  final List<_StarParticle> _particles = <_StarParticle>[];
  final List<double> _fieldAngles = <double>[0.0, 0.0, 0.0];

  List<List<_ParticleSprite>> _sprites = const <List<_ParticleSprite>>[];
  bool _spritesLoading = false;
  StarParticleMode? _spritesMode;

  int _lastMs = 0;
  int _flingStartMs = 0;
  double _flingMax = 1.0;
  double _speedScale = 1.0;
  double _lastRadius = 70.0;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    widget.controller?._attach(_fling);
    _ticker = createTicker(_onTick);
    _initParticles();
    _rebuildSprites();
    if (widget.animationsEnabled) {
      _lastMs = _nowMs;
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(covariant TelegramStarParticlesWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach();
      widget.controller?._attach(_fling);
    }
    if (oldWidget.mode != widget.mode ||
        oldWidget.particleCountOverride != widget.particleCountOverride) {
      _initParticles();
      _rebuildSprites();
    }
    if (widget.animationsEnabled && !_ticker.isActive) {
      _lastMs = _nowMs;
      _ticker.start();
    } else if (!widget.animationsEnabled && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    widget.controller?._detach();
    _ticker.dispose();
    _disposeSprites();
    _frameTick.dispose();
    super.dispose();
  }

  void _disposeSprites() {
    for (final group in _sprites) {
      for (final sp in group) {
        sp.image.dispose();
      }
    }
    _sprites = const <List<_ParticleSprite>>[];
  }

  int _particleCount() {
    if (widget.particleCountOverride != null) {
      return widget.particleCountOverride!;
    }
    return switch (widget.mode) {
      StarParticleMode.premium => 100,
      StarParticleMode.stars => 75,
      StarParticleMode.dollar => 60,
    };
  }

  void _resetParticle(int now, _StarParticle p) {
    if (widget.mode == StarParticleMode.dollar) {
      p.sizeIndex = _rng.nextDouble() < _kDollarSpawnChance
          ? 0
          : (1 + _rng.nextInt(2));
    } else {
      p.sizeIndex = _rng.nextInt(3);
    }
    final isDollar = widget.mode == StarParticleMode.dollar && p.sizeIndex == 0;
    p.radiusFactor = _rng.nextDouble();
    if (isDollar) {
      p.radiusFactor *= _kDollarSpawnRadiusFactor;
    }
    p.angle = _rng.nextInt(360) * (math.pi / 180.0);
    p.alpha = (50 + _rng.nextInt(50)) / 100.0;
    p.colorIndex = _rng.nextInt(_kColorSteps);
    p.flipProgress = isDollar ? (_rng.nextDouble() * 2.0) : 0.0;
    p.birthMs = now;
    final life = 2000 + _rng.nextInt(1000);
    p.deathMs = now + (isDollar ? (life * _kDollarLifeScale).round() : life);
    p.distance = 0.0;
  }

  void _initParticles() {
    final now = _nowMs;
    final count = _particleCount();
    final perMs = (_kDriftDp / _kDriftDivisor) * widget.speedMultiplier;
    _particles.clear();
    for (var i = 0; i < count; i++) {
      final p = _StarParticle();
      _resetParticle(now, p);
      final life = math.max(1, p.deathMs - p.birthMs);
      final shift = _rng.nextInt(life);
      p.birthMs = now - shift;
      p.deathMs = p.birthMs + life;
      p.distance = perMs * shift;
      _particles.add(p);
    }
  }

  void _fling(double strength) {
    _flingMax = strength < 60.0
        ? 5.0
        : (strength < 180.0 ? 9.0 : 15.0);
    _flingStartMs = _nowMs;
    if (widget.animationsEnabled && !_ticker.isActive) {
      _lastMs = _flingStartMs;
      _ticker.start();
    }
  }

  void _updateSpeedScale(int now) {
    if (_flingStartMs == 0) {
      _speedScale = 1.0;
      return;
    }
    final elapsed = math.max(0, now - _flingStartMs);
    if (elapsed >= 2000) {
      _flingStartMs = 0;
      _speedScale = 1.0;
    } else if (elapsed < 600) {
      _speedScale = 1.0 + (_flingMax - 1.0) * (elapsed / 600.0);
    } else {
      final progress = (elapsed - 600) / 1400.0;
      _speedScale = _flingMax + (1.0 - _flingMax) * progress;
    }
  }

  void _onTick(Duration _) {
    final now = _nowMs;
    final delta = (now - _lastMs).clamp(4, 50);
    _lastMs = now;
    _updateSpeedScale(now);

    final radius = _lastRadius;
    final bound = radius * _kBoundsFactor;
    final step = (_kDriftDp * (delta / _kDriftDivisor)) *
        _speedScale *
        widget.speedMultiplier;
    final flipStep = (delta / 1000.0) *
        _kDollarFlipPerSecond *
        _speedScale *
        widget.speedMultiplier;

    for (final p in _particles) {
      if (now >= p.deathMs) {
        _resetParticle(now, p);
        continue;
      }
      final isDollar =
          widget.mode == StarParticleMode.dollar && p.sizeIndex == 0;
      p.distance += isDollar ? (step * _kDollarSpeedScale) : step;
      if (isDollar) {
        p.flipProgress += flipStep;
      }
      if (radius > 0.0 && (p.radiusFactor * radius + p.distance) > bound) {
        _resetParticle(now, p);
      }
    }
    for (var i = 0; i < 3; i++) {
      _fieldAngles[i] +=
          _kRotDegPerSec[i] * (delta / 1000.0) * (math.pi / 180.0);
      if (_fieldAngles[i] >= 2.0 * math.pi) {
        _fieldAngles[i] -= 2.0 * math.pi;
      }
    }
    _frameTick.value++;
  }

  static Path _fourPointStarPath(double size) {
    final half = size * 0.5;
    final mid = half * _kFatness;
    return Path()
      ..moveTo(0.0, half)
      ..lineTo(mid, mid)
      ..lineTo(half, 0.0)
      ..lineTo(size - mid, mid)
      ..lineTo(size, half)
      ..lineTo(size - mid, size - mid)
      ..lineTo(half, size)
      ..lineTo(mid, size - mid)
      ..close();
  }

  static Path _fivePointStarPath(double size) {
    final r = size * 0.5;
    final inner = r * 0.45;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rad = i.isEven ? r : inner;
      final ang = -math.pi * 0.5 + i * math.pi / 5.0;
      final x = r + rad * math.cos(ang);
      final y = r + rad * math.sin(ang);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  }

  Future<void> _rebuildSprites() async {
    if (_spritesLoading && _spritesMode == widget.mode) {
      return;
    }
    final mode = widget.mode;
    _spritesLoading = true;
    _spritesMode = mode;

    final (Color c1, Color c2, List<double> sizes) = switch (mode) {
      StarParticleMode.premium => (
          const Color(0xFF6B93FF),
          const Color(0xFFE46ACE),
          const <double>[6.0, 10.5, 13.5],
        ),
      StarParticleMode.stars => (
          const Color(0xFFFA5416),
          const Color(0xFFFFC837),
          const <double>[6.0, 10.5, 13.5],
        ),
      StarParticleMode.dollar => (
          const Color(0xFFF478EF),
          const Color(0xFF767EFE),
          const <double>[16.0, 10.0, 12.0],
        ),
    };

    const ratio = 2.0;
    const round = 0.8 * ratio;
    const pad = 4;
    final built = <List<_ParticleSprite>>[];

    for (var i = 0; i < 3; i++) {
      final side = math.max(1.0, (sizes[i] * ratio).roundToDouble());
      final full = (side + 2 * pad).round();
      final row = <_ParticleSprite>[];
      for (var j = 0; j < _kColorSteps; j++) {
        final t = j / (_kColorSteps - 1);
        final isDollar = mode == StarParticleMode.dollar && i == 0;
        final isFivePt = mode == StarParticleMode.stars && i == 0;
        final base = Color.lerp(c1, c2, t)!;
        final fill = base.withValues(alpha: isDollar ? 1.0 : (200.0 / 255.0));

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        if (isDollar) {
          final tp = TextPainter(
            text: TextSpan(
              text: r'$',
              style: TextStyle(
                color: fill,
                fontSize: side * 0.96,
                fontWeight: FontWeight.w800,
                height: 1.0,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(
            canvas,
            Offset((full - tp.width) * 0.5, (full - tp.height) * 0.5),
          );
          tp.dispose();
        } else {
          canvas.translate(pad.toDouble(), pad.toDouble());
          final path = isFivePt
              ? _fivePointStarPath(side)
              : _fourPointStarPath(side);
          final paint = Paint()
            ..color = fill
            ..isAntiAlias = true
            ..style = PaintingStyle.fill;
          canvas.drawPath(path, paint);
          if (!isFivePt) {
            canvas.drawPath(
              path,
              Paint()
                ..color = fill
                ..isAntiAlias = true
                ..style = PaintingStyle.stroke
                ..strokeWidth = round * 2.0
                ..strokeJoin = StrokeJoin.round
                ..strokeCap = StrokeCap.round,
            );
          }
        }
        final pic = recorder.endRecording();
        final image = await pic.toImage(full, full);
        pic.dispose();
        row.add(_ParticleSprite(image: image, logicalSize: full / ratio));
      }
      built.add(row);
    }

    if (!mounted || mode != widget.mode) {
      for (final group in built) {
        for (final sp in group) {
          sp.image.dispose();
        }
      }
      _spritesLoading = false;
      return;
    }

    _disposeSprites();
    _sprites = built;
    _spritesLoading = false;
    _frameTick.value++;
  }

  @override
  Widget build(BuildContext context) {
    Widget content = Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: <Widget>[
        if (widget.animationsEnabled)
          Positioned.fill(
            child: IgnorePointer(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : 140.0;
                  final h = constraints.maxHeight.isFinite
                      ? constraints.maxHeight
                      : 140.0;
                  _lastRadius = math.max(1.0, math.min(w * 0.44, h * 0.48));
                  return CustomPaint(
                    painter: _StarParticlesPainter(
                      particles: _particles,
                      sprites: _sprites,
                      mode: widget.mode,
                      fieldAngles: _fieldAngles,
                      nowMs: () => _nowMs,
                      repaint: _frameTick,
                    ),
                  );
                },
              ),
            ),
          ),
        widget.child,
      ],
    );

    return _StarParticlesScope(
      onFling: _fling,
      child: content,
    );
  }
}
