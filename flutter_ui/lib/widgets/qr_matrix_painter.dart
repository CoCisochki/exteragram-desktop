import 'dart:math' as math;

import 'package:flutter/material.dart';

class QrMatrixView extends StatelessWidget {
  const QrMatrixView({
    super.key,
    required this.qrSize,
    required this.qrBits,
    this.dimension = 220.0,
    this.moduleColor = const Color(0xFF11161F),
    this.backgroundColor = Colors.white,
  });

  final int qrSize;
  final String qrBits;
  final double dimension;
  final Color moduleColor;
  final Color backgroundColor;

  bool get _hasValidMatrix =>
      qrSize > 0 && qrBits.isNotEmpty && qrBits.length >= qrSize * qrSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: dimension,
      height: dimension,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x24000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: _hasValidMatrix
          ? RepaintBoundary(
              child: CustomPaint(
                size: Size.square(dimension),
                painter: QrMatrixPainter(
                  qrSize: qrSize,
                  qrBits: qrBits,
                  moduleColor: moduleColor,
                  backgroundColor: backgroundColor,
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

class QrMatrixPainter extends CustomPainter {
  const QrMatrixPainter({
    required this.qrSize,
    required this.qrBits,
    this.moduleColor = const Color(0xFF11161F),
    this.backgroundColor = Colors.white,
    this.quietZone = 4,
  });

  final int qrSize;
  final String qrBits;
  final Color moduleColor;
  final Color backgroundColor;
  final int quietZone;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;
    canvas.drawRect(Offset.zero & size, bgPaint);

    if (qrSize <= 0 || qrBits.isEmpty) {
      return;
    }

    final totalModules = qrSize + quietZone * 2;
    final side = math.min(size.width, size.height);
    if (totalModules <= 0 || side <= 0) {
      return;
    }

    final modulePaint = Paint()
      ..color = moduleColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;

    final exactStep = side / totalModules;
    // Snap to uniform integer module size when possible so adjacent dark
    // modules have zero subpixel seams or uneven edge widths.
    final useUniformInt = exactStep >= 2.0;
    final cell = useUniformInt ? exactStep.floorToDouble() : exactStep;
    final matrixSpan = cell * totalModules;
    final originX = ((size.width - matrixSpan) * 0.5).floorToDouble();
    final originY = ((size.height - matrixSpan) * 0.5).floorToDouble();

    final maxBits = qrBits.length;
    for (var row = 0; row < qrSize; row++) {
      final rowOffset = row * qrSize;
      if (rowOffset >= maxBits) {
        break;
      }
      final double y0;
      final double y1;
      if (useUniformInt) {
        y0 = originY + (row + quietZone) * cell;
        y1 = y0 + cell;
      } else {
        y0 = (originY + (row + quietZone) * cell).roundToDouble();
        y1 = (originY + (row + quietZone + 1) * cell).roundToDouble();
      }

      for (var col = 0; col < qrSize; col++) {
        final idx = rowOffset + col;
        if (idx >= maxBits) {
          break;
        }
        if (qrBits.codeUnitAt(idx) != 49) {
          continue;
        }
        final double x0;
        final double x1;
        if (useUniformInt) {
          x0 = originX + (col + quietZone) * cell;
          x1 = x0 + cell;
        } else {
          x0 = (originX + (col + quietZone) * cell).roundToDouble();
          x1 = (originX + (col + quietZone + 1) * cell).roundToDouble();
        }
        canvas.drawRect(Rect.fromLTRB(x0, y0, x1, y1), modulePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant QrMatrixPainter oldDelegate) {
    return oldDelegate.qrSize != qrSize ||
        oldDelegate.qrBits != qrBits ||
        oldDelegate.moduleColor != moduleColor ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.quietZone != quietZone;
  }
}
