import 'dart:math' as math;

import 'package:flutter/material.dart';

class QrMatrixView extends StatelessWidget {
  const QrMatrixView({
    super.key,
    required this.qrSize,
    required this.qrBits,
    this.dimension = 220.0,
    this.moduleColor = const Color(0xFF11161F),
    this.foregroundGradient,
    this.backgroundColor = Colors.white,
    this.quietZone = 3,
    this.borderRadius = 20.0,
    this.showShadow = false,
    this.centerEmblem,
    this.centerEmblemSize = 46.0,
  });

  final int qrSize;
  final String qrBits;
  final double dimension;
  final Color moduleColor;
  final Gradient? foregroundGradient;
  final Color backgroundColor;
  final int quietZone;
  final double borderRadius;
  final bool showShadow;
  final Widget? centerEmblem;
  final double centerEmblemSize;

  bool get _hasValidMatrix =>
      qrSize > 0 && qrBits.isNotEmpty && qrBits.length >= qrSize * qrSize;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW =
            constraints.maxWidth.isFinite ? constraints.maxWidth : dimension;
        final maxH =
            constraints.maxHeight.isFinite ? constraints.maxHeight : dimension;
        final side = math.max(0.0, math.min(dimension, math.min(maxW, maxH)));
        final hasEmblem =
            centerEmblem != null && _hasValidMatrix && side >= 48.0;
        final effectiveEmblemSize =
            hasEmblem ? math.min(centerEmblemSize, side * 0.24) : 0.0;
        final emblemFraction = hasEmblem
            ? ((effectiveEmblemSize + 10.0) / math.max(1.0, side))
                .clamp(0.0, 0.28)
            : 0.0;

        return Center(
          widthFactor: constraints.hasTightWidth ? null : 1.0,
          heightFactor: constraints.hasTightHeight ? null : 1.0,
          child: Container(
            width: side,
            height: side,
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(borderRadius),
              boxShadow: showShadow
                  ? const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x24000000),
                        blurRadius: 18,
                        offset: Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            clipBehavior: Clip.antiAlias,
            child: _hasValidMatrix && side > 0
                ? Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      CustomPaint(
                        size: Size.square(side),
                        painter: QrMatrixPainter(
                          qrSize: qrSize,
                          qrBits: qrBits,
                          moduleColor: moduleColor,
                          foregroundGradient: foregroundGradient,
                          backgroundColor: backgroundColor,
                          quietZone: quietZone,
                          clearCenterFraction: emblemFraction,
                        ),
                      ),
                      if (hasEmblem)
                        Container(
                          width: effectiveEmblemSize + 6.0,
                          height: effectiveEmblemSize + 6.0,
                          decoration: BoxDecoration(
                            color: backgroundColor,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: SizedBox(
                            width: effectiveEmblemSize,
                            height: effectiveEmblemSize,
                            child: centerEmblem,
                          ),
                        ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}

class QrMatrixPainter extends CustomPainter {
  const QrMatrixPainter({
    required this.qrSize,
    required this.qrBits,
    this.moduleColor = const Color(0xFF11161F),
    this.foregroundGradient,
    this.backgroundColor = Colors.white,
    this.quietZone = 3,
    this.clearCenterFraction = 0.0,
  });

  final int qrSize;
  final String qrBits;
  final Color moduleColor;
  final Gradient? foregroundGradient;
  final Color backgroundColor;
  final int quietZone;
  final double clearCenterFraction;

  bool _bitAt(int row, int col) {
    if (row < 0 || col < 0 || row >= qrSize || col >= qrSize) {
      return false;
    }
    final idx = row * qrSize + col;
    return idx < qrBits.length && qrBits.codeUnitAt(idx) == 49;
  }

  bool _isInFinderZone(int row, int col) {
    final inTopLeft = row < 7 && col < 7;
    final inTopRight = row < 7 && col >= qrSize - 7;
    final inBottomLeft = row >= qrSize - 7 && col < 7;
    return inTopLeft || inTopRight || inBottomLeft;
  }

  bool _isInCenterCutout(int row, int col) {
    if (clearCenterFraction <= 0.0) {
      return false;
    }
    final center = (qrSize - 1) * 0.5;
    final radiusModules = ((qrSize + quietZone * 2) * clearCenterFraction * 0.5);
    final dx = col - center;
    final dy = row - center;
    return (dx * dx + dy * dy) <= (radiusModules * radiusModules);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawRect(Offset.zero & size, bgPaint);

    if (qrSize <= 0 || qrBits.isEmpty) {
      return;
    }

    final totalModules = qrSize + quietZone * 2;
    final side = math.min(size.width, size.height);
    if (totalModules <= 0 || side <= 0) {
      return;
    }

    final cell = side / totalModules;
    final matrixSpan = cell * totalModules;
    final originX = (size.width - matrixSpan) * 0.5;
    final originY = (size.height - matrixSpan) * 0.5;

    final matrixRect = Rect.fromLTWH(
      originX + quietZone * cell,
      originY + quietZone * cell,
      qrSize * cell,
      qrSize * cell,
    );

    final modulePaint = Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    if (foregroundGradient != null) {
      modulePaint.shader = foregroundGradient!.createShader(matrixRect);
    } else {
      modulePaint.color = moduleColor;
    }

    // Draw smooth rounded Telegram-style merged pill runs for data modules.
    final inset = cell * 0.07;
    final dotRadius = Radius.circular(cell * 0.44);
    for (var row = 0; row < qrSize; row++) {
      var col = 0;
      while (col < qrSize) {
        if (_isInFinderZone(row, col) ||
            _isInCenterCutout(row, col) ||
            !_bitAt(row, col)) {
          col++;
          continue;
        }
        final runStart = col;
        while (col + 1 < qrSize &&
            !_isInFinderZone(row, col + 1) &&
            !_isInCenterCutout(row, col + 1) &&
            _bitAt(row, col + 1)) {
          col++;
        }
        final runEnd = col;
        final x0 = originX + (runStart + quietZone) * cell + inset;
        final x1 = originX + (runEnd + 1 + quietZone) * cell - inset;
        final y0 = originY + (row + quietZone) * cell + inset;
        final y1 = originY + (row + 1 + quietZone) * cell - inset;
        if (x1 > x0 && y1 > y0) {
          if (runStart == runEnd) {
            final cx = (x0 + x1) * 0.5;
            final cy = (y0 + y1) * 0.5;
            final r = math.min(x1 - x0, y1 - y0) * 0.5;
            canvas.drawCircle(Offset(cx, cy), r, modulePaint);
          } else {
            canvas.drawRRect(
              RRect.fromRectAndRadius(Rect.fromLTRB(x0, y0, x1, y1), dotRadius),
              modulePaint,
            );
          }
        }
        col++;
      }
    }

    // Draw rounded 3-ring finder eyes at the 3 standard corner anchors.
    _drawFinderEye(canvas, originX, originY, 0, 0, cell, modulePaint, bgPaint);
    _drawFinderEye(
      canvas,
      originX,
      originY,
      qrSize - 7,
      0,
      cell,
      modulePaint,
      bgPaint,
    );
    _drawFinderEye(
      canvas,
      originX,
      originY,
      0,
      qrSize - 7,
      cell,
      modulePaint,
      bgPaint,
    );
  }

  void _drawFinderEye(
    Canvas canvas,
    double originX,
    double originY,
    int startCol,
    int startRow,
    double cell,
    Paint fgPaint,
    Paint bgPaint,
  ) {
    final x = originX + (startCol + quietZone) * cell;
    final y = originY + (startRow + quietZone) * cell;

    final outerRect = Rect.fromLTWH(x, y, 7 * cell, 7 * cell);
    final midRect = Rect.fromLTWH(x + cell, y + cell, 5 * cell, 5 * cell);
    final innerRect =
        Rect.fromLTWH(x + 2 * cell, y + 2 * cell, 3 * cell, 3 * cell);

    canvas.drawRRect(
      RRect.fromRectAndRadius(outerRect, Radius.circular(cell * 1.9)),
      fgPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(midRect, Radius.circular(cell * 1.35)),
      bgPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(innerRect, Radius.circular(cell * 0.92)),
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(covariant QrMatrixPainter oldDelegate) {
    return oldDelegate.qrSize != qrSize ||
        oldDelegate.qrBits != qrBits ||
        oldDelegate.moduleColor != moduleColor ||
        oldDelegate.foregroundGradient != foregroundGradient ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.quietZone != quietZone ||
        oldDelegate.clearCenterFraction != clearCenterFraction;
  }
}
