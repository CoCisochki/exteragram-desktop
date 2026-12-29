part of '../gift_visual_helpers.dart';

class _RatingBarLabels extends StatelessWidget {
  const _RatingBarLabels({
    required this.leftText,
    required this.rightText,
    required this.leftColor,
    required this.rightColor,
    required this.fontFamily,
  });

  final String leftText;
  final String rightText;
  final Color leftColor;
  final Color rightColor;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: <Widget>[
          Text(
            leftText,
            style: TextStyle(
              color: leftColor,
              fontSize: 12.6,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const Spacer(),
          Text(
            rightText,
            style: TextStyle(
              color: rightColor,
              fontSize: 12.6,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingRuleRow extends StatelessWidget {
  const _RatingRuleRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.title,
    required this.pillLabel,
    required this.pillColor,
    required this.description,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String icon;
  final String title;
  final String pillLabel;
  final Color pillColor;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: SolarIcon(
            icon,
            size: 21,
            color: _kRatingBlue,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 3),
              Text.rich(
                TextSpan(
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12.4,
                    height: 1.35,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                  children: <InlineSpan>[
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5.5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: pillColor,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          pillLabel,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.6,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            height: 1.1,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                    ),
                    const TextSpan(text: ' '),
                    TextSpan(text: description),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WidthClipper extends CustomClipper<Rect> {
  const _WidthClipper({required this.width});

  final double width;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, width.clamp(0.0, size.width), size.height);

  @override
  bool shouldReclip(covariant _WidthClipper oldClipper) =>
      oldClipper.width != width;
}

class _TriangleDownPainter extends CustomPainter {
  const _TriangleDownPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width * 0.5, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _TriangleDownPainter oldDelegate) =>
      oldDelegate.color != color;
}
