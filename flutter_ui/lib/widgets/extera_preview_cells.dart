import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import 'chat_wallpaper.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

Color _contrastOn(Color background) {
  return ThemeData.estimateBrightnessForColor(background) == Brightness.dark
      ? Colors.white
      : const Color(0xFF101418);
}

BoxDecoration _previewCardDecoration(
  ExteraPalette palette,
  ExteraConfig config, {
  bool embedded = false,
}) {
  if (embedded) {
    return const BoxDecoration();
  }
  final radius = config.sectionRadius.clamp(0.0, 28.0);
  return BoxDecoration(
    color: palette.settingsCard,
    borderRadius: BorderRadius.circular(radius),
  );
}

BoxDecoration _embeddedInsetTileDecoration(ExteraPalette palette) {
  return BoxDecoration(
    color: palette.isDark
        ? Colors.white.withValues(alpha: 0.035)
        : Colors.black.withValues(alpha: 0.03),
    borderRadius: BorderRadius.circular(14),
  );
}

TextStyle _previewTextStyle({
  required String? fontFamily,
  required Color color,
  required double fontSize,
  FontWeight fontWeight = FontWeight.w400,
  double? height,
  double? letterSpacing,
}) {
  return TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: ExteraTypography.fallbackChain,
    color: color,
    fontSize: fontSize,
    fontWeight: fontWeight,
    height: height,
    letterSpacing: letterSpacing,
  );
}

/// Centered hero header for exteraGram Preferences (`HeaderSettingsCell`).
class HeaderSettingsCell extends StatelessWidget {
  const HeaderSettingsCell({
    super.key,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFFEF473D), Color(0xFFD62B24)],
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFFE53935).withValues(
                    alpha: palette.isDark ? 0.34 : 0.24,
                  ),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Center(
              child: SolarIcon(
                'extera_filled',
                size: 36,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'exteraGram',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _previewTextStyle(
              fontFamily: fontFamily,
              color: palette.textPrimary,
              fontSize: 21,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'v0.1.0 Desktop',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _previewTextStyle(
              fontFamily: fontFamily,
              color: palette.textSecondary,
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontal theme switcher carousel (`ThemesHorizontalListCell`).
class ThemesHorizontalListCell extends StatelessWidget {
  const ThemesHorizontalListCell({
    super.key,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onSelectTheme,
    this.embedded = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ValueChanged<ExteraThemeMode> onSelectTheme;
  final bool embedded;

  static String _themeLabel(ExteraThemeMode mode) {
    switch (mode) {
      case ExteraThemeMode.darkBlue:
        return 'Dark Blue';
      case ExteraThemeMode.night:
        return 'Night';
      case ExteraThemeMode.amoled:
        return 'AMOLED';
      case ExteraThemeMode.day:
        return 'Day';
      case ExteraThemeMode.arcticBlue:
        return 'Arctic Blue';
      case ExteraThemeMode.monetDark:
        return 'Monet Dark';
      case ExteraThemeMode.monetBlack:
        return 'Monet Black';
      case ExteraThemeMode.monetLight:
        return 'Monet Light';
    }
  }

  @override
  Widget build(BuildContext context) {
    const modes = ExteraThemeMode.values;
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 220,
      standardMs: 140,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: _previewCardDecoration(palette, config, embedded: embedded),
      child: SizedBox(
        height: 118,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: modes.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final mode = modes[index];
            final themePalette = ExteraPalette.of(
              mode,
              monetSeedIndex: config.monetSeedIndex,
            );
            final isSelected = config.themeMode == mode;

            return _ThemePreviewCard(
              hostPalette: palette,
              themePalette: themePalette,
              label: _themeLabel(mode),
              fontFamily: fontFamily,
              isSelected: isSelected,
              duration: duration,
              curve: curve,
              onTap: () => onSelectTheme(mode),
            );
          },
        ),
      ),
    );
  }
}

class _ThemePreviewCard extends StatefulWidget {
  const _ThemePreviewCard({
    required this.hostPalette,
    required this.themePalette,
    required this.label,
    required this.fontFamily,
    required this.isSelected,
    required this.duration,
    required this.curve,
    required this.onTap,
  });

  final ExteraPalette hostPalette;
  final ExteraPalette themePalette;
  final String label;
  final String? fontFamily;
  final bool isSelected;
  final Duration duration;
  final Curve curve;
  final VoidCallback onTap;

  @override
  State<_ThemePreviewCard> createState() => _ThemePreviewCardState();
}

class _ThemePreviewCardState extends State<_ThemePreviewCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final host = widget.hostPalette;
    final tp = widget.themePalette;
    final isSelected = widget.isSelected;
    final wpColors = tp.wallpaperColors.isNotEmpty
        ? tp.wallpaperColors
        : <Color>[tp.chatCanvas, tp.windowBg];

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          width: 82,
          child: Column(
            children: <Widget>[
              Expanded(
                child: AnimatedContainer(
                  duration: widget.duration,
                  curve: widget.curve,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? host.accent
                          : (_hovered
                              ? host.textSecondary.withValues(alpha: 0.55)
                              : tp.divider.withValues(alpha: 0.55)),
                      width: isSelected ? 2.0 : 1.0,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12.5),
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: tp.chatCanvas,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: tp.isDark
                                  ? <Color>[
                                      Color.lerp(tp.chatCanvas, wpColors.first, 0.35)!,
                                      tp.chatCanvas,
                                      Color.lerp(tp.chatCanvas, wpColors.last, 0.28)!,
                                    ]
                                  : wpColors,
                            ),
                          ),
                        ),
                        Column(
                          children: <Widget>[
                            Container(
                              height: 14,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              color: tp.headerBg.withValues(alpha: 0.92),
                              child: Row(
                                children: <Widget>[
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: tp.accent,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Container(
                                      height: 3.5,
                                      decoration: BoxDecoration(
                                        color: tp.textPrimary
                                            .withValues(alpha: 0.45),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: <Widget>[
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Container(
                                        width: 46,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tp.inBubble,
                                          borderRadius:
                                              BorderRadius.circular(7),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: <Widget>[
                                            Container(
                                              width: 28,
                                              height: 3,
                                              decoration: BoxDecoration(
                                                color: tp.textPrimary
                                                    .withValues(alpha: 0.55),
                                                borderRadius:
                                                    BorderRadius.circular(2),
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Container(
                                              width: 18,
                                              height: 3,
                                              decoration: BoxDecoration(
                                                color: tp.textSecondary
                                                    .withValues(alpha: 0.45),
                                                borderRadius:
                                                    BorderRadius.circular(2),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: Container(
                                        width: 48,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tp.outBubble,
                                          gradient: tp.outBubbleGradientTop !=
                                                  null
                                              ? LinearGradient(
                                                  begin: Alignment.topCenter,
                                                  end: Alignment.bottomCenter,
                                                  colors: <Color>[
                                                    tp.outBubbleGradientTop!,
                                                    tp.outBubble,
                                                  ],
                                                )
                                              : null,
                                          borderRadius:
                                              BorderRadius.circular(7),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: <Widget>[
                                            Container(
                                              width: 30,
                                              height: 3,
                                              decoration: BoxDecoration(
                                                color: tp.outText
                                                    .withValues(alpha: 0.72),
                                                borderRadius:
                                                    BorderRadius.circular(2),
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Container(
                                              width: 18,
                                              height: 3,
                                              decoration: BoxDecoration(
                                                color: tp.outTime
                                                    .withValues(alpha: 0.78),
                                                borderRadius:
                                                    BorderRadius.circular(2),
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
                            Padding(
                              padding: const EdgeInsets.fromLTRB(5, 0, 5, 5),
                              child: Container(
                                height: 11,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 5),
                                decoration: BoxDecoration(
                                  color: tp.composerBg.withValues(alpha: 0.94),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Container(
                                        height: 3,
                                        decoration: BoxDecoration(
                                          color: tp.textMuted
                                              .withValues(alpha: 0.45),
                                          borderRadius:
                                              BorderRadius.circular(2),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: tp.accent,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        Positioned(
                          top: 5,
                          right: 5,
                          child: AnimatedScale(
                            scale: isSelected ? 1.0 : 0.0,
                            duration: widget.duration,
                            curve: widget.curve,
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: host.accent,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: tp.windowBg,
                                  width: 1.5,
                                ),
                              ),
                              child: Center(
                                child: SolarIcon(
                                  'check',
                                  size: 10,
                                  color: _contrastOn(host.accent),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: _previewTextStyle(
                  fontFamily: widget.fontFamily,
                  color: isSelected ? host.accent : host.textSecondary,
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Live mini chat preview card (`MessagesPreviewCell`).
class MessagesPreviewCell extends StatelessWidget {
  const MessagesPreviewCell({
    super.key,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.embedded = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final sectionRadius = config.sectionRadius.clamp(0.0, 28.0);
    final bubbleRadius = config.bubbleRadius.clamp(0.0, 17.0);
    final tailRadius = config.removeMessageTail
        ? bubbleRadius
        : math.min(bubbleRadius, ExteraTokens.bubbleJoinedRadius);
    final previewFontSize = (config.messageFontSize * 0.88).clamp(11.0, 15.5);
    final replyAccent =
        config.replyColors ? palette.inReplyLine : palette.textSecondary;
    final replyBg = config.replyBackground
        ? replyAccent.withValues(alpha: 0.14)
        : Colors.transparent;
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 200,
      standardMs: 130,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    final inBorderRadius = BorderRadius.only(
      topLeft: Radius.circular(bubbleRadius),
      topRight: Radius.circular(bubbleRadius),
      bottomRight: Radius.circular(bubbleRadius),
      bottomLeft: Radius.circular(tailRadius),
    );

    final outAlign = config.desktopLeftAlign
        ? Alignment.centerLeft
        : Alignment.centerRight;
    final outBorderRadius = BorderRadius.only(
      topLeft: Radius.circular(bubbleRadius),
      topRight: Radius.circular(bubbleRadius),
      bottomLeft: Radius.circular(
        config.desktopLeftAlign ? tailRadius : bubbleRadius,
      ),
      bottomRight: Radius.circular(
        config.desktopLeftAlign ? bubbleRadius : tailRadius,
      ),
    );

    final photoRadius = bubbleRadius.clamp(4.0, 16.0);
    final photoPillSurface =
        config.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : config.glassSurfaceStyle;

    final content = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ChatWallpaper(
          palette: palette,
          showPattern: config.showWallpaperPattern,
          patternIntensity: config.wallpaperPatternIntensity,
          presetId: config.wallpaperPresetId,
          customWallpaperPath: config.customWallpaperPath,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.serviceBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '19 Dec',
                    style: _previewTextStyle(
                      fontFamily: fontFamily,
                      color: palette.serviceText,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: AnimatedContainer(
                  duration: duration,
                  curve: curve,
                  constraints: const BoxConstraints(maxWidth: 270),
                  padding: const EdgeInsets.fromLTRB(9, 7, 9, 6),
                  decoration: BoxDecoration(
                    color: palette.inBubble,
                    borderRadius: inBorderRadius,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      AnimatedContainer(
                        duration: duration,
                        curve: curve,
                        padding: const EdgeInsets.fromLTRB(0, 3, 7, 3),
                        decoration: BoxDecoration(
                          color: replyBg,
                          borderRadius: BorderRadius.circular(
                            ExteraTokens.replyRadius,
                          ),
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Container(
                                width: 2.5,
                                decoration: BoxDecoration(
                                  color: replyAccent,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      'Alex',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _previewTextStyle(
                                        fontFamily: fontFamily,
                                        color: replyAccent,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.15,
                                      ),
                                    ),
                                    Text(
                                      'Check the new glass presets',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _previewTextStyle(
                                        fontFamily: fontFamily,
                                        color: palette.textSecondary,
                                        fontSize: 10.5,
                                        height: 1.15,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              'Looks crisp with adaptive blur.',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _previewTextStyle(
                                fontFamily: fontFamily,
                                color: palette.textPrimary,
                                fontSize: previewFontSize,
                                height: 1.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            '19:41',
                            style: _previewTextStyle(
                              fontFamily: fontFamily,
                              color: palette.inTime,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: config.desktopLeftAlign
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Align(
                    alignment: outAlign,
                    child: AnimatedContainer(
                      duration: duration,
                      curve: curve,
                      padding: const EdgeInsets.fromLTRB(10, 6, 8, 5),
                      decoration: BoxDecoration(
                        color: palette.outBubble,
                        gradient: palette.outBubbleGradientTop != null
                            ? LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  palette.outBubbleGradientTop!,
                                  palette.outBubble,
                                ],
                              )
                            : null,
                        borderRadius: outBorderRadius,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              'Spring physics tuned to 120Hz',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _previewTextStyle(
                                fontFamily: fontFamily,
                                color: palette.outText,
                                fontSize: previewFontSize,
                                height: 1.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '19:42',
                            style: _previewTextStyle(
                              fontFamily: fontFamily,
                              color: palette.outTime,
                              fontSize: 10,
                            ),
                          ),
                          const SizedBox(width: 3),
                          SolarIcon(
                            'check_double',
                            size: 12,
                            color: palette.outCheck,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Align(
                    alignment: outAlign,
                    child: AnimatedContainer(
                      duration: duration,
                      curve: curve,
                      width: 158,
                      height: 48,
                      padding: EdgeInsets.all(
                        config.photoBorder ? 2.0 : 0.0,
                      ),
                      decoration: BoxDecoration(
                        color: config.photoBorder
                            ? palette.outBubble
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(photoRadius),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          (photoRadius - (config.photoBorder ? 2.0 : 0.0))
                              .clamp(2.0, 16.0),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            CustomPaint(
                              painter: _ScenicPhotoPainter(
                                accent: palette.accent,
                                outBubble: palette.outBubble,
                              ),
                            ),
                            Positioned(
                              right: 5,
                              bottom: 4,
                              child: GlassSurface(
                                palette: palette,
                                surfaceStyle: photoPillSurface,
                                outlineStyle: config.glassOutlineStyle,
                                borderRadius: BorderRadius.circular(9),
                                baseColor: const Color(0x8810141A),
                                shadows: const <BoxShadow>[],
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      '19:42',
                                      style: _previewTextStyle(
                                        fontFamily: fontFamily,
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(width: 3),
                                    const SolarIcon(
                                      'check_double',
                                      size: 11,
                                      color: Colors.white,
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
                ],
              ),
            ],
          ),
        ),
      ],
    );

    if (embedded) {
      return SizedBox(height: 210, child: content);
    }
    return SizedBox(
      height: 210,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(sectionRadius),
        child: content,
      ),
    );
  }
}

class _ScenicPhotoPainter extends CustomPainter {
  const _ScenicPhotoPainter({
    required this.accent,
    required this.outBubble,
  });

  final Color accent;
  final Color outBubble;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Color.lerp(outBubble, const Color(0xFF1A2840), 0.35)!,
          Color.lerp(accent, const Color(0xFF3E6C8E), 0.45)!,
          Color.lerp(accent, const Color(0xFFE3A978), 0.32)!,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, skyPaint);

    canvas.drawCircle(
      Offset(size.width * 0.24, size.height * 0.34),
      size.height * 0.17,
      Paint()..color = const Color(0x66FFF4DC),
    );

    final farHill = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.68)
      ..quadraticBezierTo(
        size.width * 0.30,
        size.height * 0.38,
        size.width * 0.62,
        size.height * 0.66,
      )
      ..quadraticBezierTo(
        size.width * 0.84,
        size.height * 0.84,
        size.width,
        size.height * 0.54,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(farHill, Paint()..color = const Color(0x55121B28));

    final nearHill = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.82)
      ..quadraticBezierTo(
        size.width * 0.42,
        size.height * 0.56,
        size.width,
        size.height * 0.78,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(nearHill, Paint()..color = const Color(0x7A0B121B));
  }

  @override
  bool shouldRepaint(covariant _ScenicPhotoPainter oldDelegate) {
    return oldDelegate.accent != accent || oldDelegate.outBubble != outBubble;
  }
}

/// Live avatar squareness preview card (`AvatarCornersPreviewCell`).
class AvatarCornersPreviewCell extends StatelessWidget {
  const AvatarCornersPreviewCell({
    super.key,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.embedded = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final bool embedded;

  static const double _avatarSize = 50.0;

  @override
  Widget build(BuildContext context) {
    final radiusValue =
        (config.avatarCorners * (_avatarSize / 56)).clamp(0.0, _avatarSize * 0.5);
    final borderRadius = BorderRadius.circular(radiusValue);
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 180,
      standardMs: 110,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: _previewCardDecoration(palette, config, embedded: embedded),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          _SampleCornerAvatar(
            size: _avatarSize,
            colorIndex: 5,
            initials: 'AK',
            borderRadius: borderRadius,
            duration: duration,
            curve: curve,
            fontFamily: fontFamily,
            palette: palette,
            showOnlineDot: true,
          ),
          _SampleCornerAvatar(
            size: _avatarSize,
            colorIndex: 2,
            initials: 'ML',
            borderRadius: borderRadius,
            duration: duration,
            curve: curve,
            fontFamily: fontFamily,
            palette: palette,
            unreadCount: '12',
          ),
          _SampleCornerAvatar(
            size: _avatarSize,
            colorIndex: 0,
            initials: 'DR',
            borderRadius: borderRadius,
            duration: duration,
            curve: curve,
            fontFamily: fontFamily,
            palette: palette,
            unreadCount: '3',
            muted: true,
          ),
          _SampleCornerAvatar(
            size: _avatarSize,
            colorIndex: 3,
            initials: 'EX',
            borderRadius: borderRadius,
            duration: duration,
            curve: curve,
            fontFamily: fontFamily,
            palette: palette,
          ),
        ],
      ),
    );
  }
}

class _SampleCornerAvatar extends StatelessWidget {
  const _SampleCornerAvatar({
    required this.size,
    required this.colorIndex,
    required this.initials,
    required this.borderRadius,
    required this.duration,
    required this.curve,
    required this.fontFamily,
    required this.palette,
    this.showOnlineDot = false,
    this.unreadCount,
    this.muted = false,
  });

  final double size;
  final int colorIndex;
  final String initials;
  final BorderRadius borderRadius;
  final Duration duration;
  final Curve curve;
  final String? fontFamily;
  final ExteraPalette palette;
  final bool showOnlineDot;
  final String? unreadCount;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final base = ExteraTokens.peerColor(colorIndex);
    final top = Color.lerp(base, Colors.white, 0.16) ?? base;
    final bottom = Color.lerp(base, Colors.black, 0.14) ?? base;

    return SizedBox(
      width: size + 8,
      height: size + 4,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: <Widget>[
          AnimatedContainer(
            duration: duration,
            curve: curve,
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[top, bottom],
              ),
            ),
            child: Center(
              child: Text(
                initials,
                style: _previewTextStyle(
                  fontFamily: fontFamily,
                  color: Colors.white,
                  fontSize: size * 0.36,
                  fontWeight: FontWeight.w700,
                  height: 1.0,
                ),
              ),
            ),
          ),
          if (showOnlineDot)
            Positioned(
              right: 2,
              bottom: 0,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: palette.onlineDot,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: palette.settingsCard,
                    width: 2.2,
                  ),
                ),
              ),
            ),
          if (unreadCount != null)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: muted ? palette.mutedBadge : palette.unreadBadge,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: palette.settingsCard,
                    width: 2.0,
                  ),
                ),
                child: Center(
                  child: Text(
                    unreadCount!,
                    style: _previewTextStyle(
                      fontFamily: fontFamily,
                      color: muted
                          ? Colors.white
                          : _contrastOn(palette.unreadBadge),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PreviewFolderTab {
  const _PreviewFolderTab({
    required this.id,
    required this.title,
    required this.icon,
    required this.activeIcon,
    required this.allCount,
    required this.unmutedCount,
    this.isAll = false,
  });

  final String id;
  final String title;
  final String icon;
  final String activeIcon;
  final int allCount;
  final int unmutedCount;
  final bool isAll;
}

/// Interactive horizontal folder tabs preview (`FilterTabsPreviewCell`).
class FilterTabsPreviewCell extends StatefulWidget {
  const FilterTabsPreviewCell({
    super.key,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.embedded = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final bool embedded;

  @override
  State<FilterTabsPreviewCell> createState() => _FilterTabsPreviewCellState();
}

class _FilterTabsPreviewCellState extends State<FilterTabsPreviewCell> {
  static const List<_PreviewFolderTab> _allTabs = <_PreviewFolderTab>[
    _PreviewFolderTab(
      id: 'all',
      title: 'All',
      icon: 'all_chats',
      activeIcon: 'all_chats_active',
      allCount: 14,
      unmutedCount: 5,
      isAll: true,
    ),
    _PreviewFolderTab(
      id: 'personal',
      title: 'Personal',
      icon: 'contacts',
      activeIcon: 'contacts',
      allCount: 4,
      unmutedCount: 4,
    ),
    _PreviewFolderTab(
      id: 'work',
      title: 'Work',
      icon: 'folder',
      activeIcon: 'folder',
      allCount: 9,
      unmutedCount: 1,
    ),
    _PreviewFolderTab(
      id: 'bots',
      title: 'Bots',
      icon: 'bot',
      activeIcon: 'bot',
      allCount: 2,
      unmutedCount: 0,
    ),
  ];

  String _selectedId = 'all';

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final tabs = config.hideAllChats
        ? _allTabs.where((t) => !t.isAll).toList(growable: false)
        : _allTabs;

    final effectiveSelectedId = tabs.any((t) => t.id == _selectedId)
        ? _selectedId
        : tabs.first.id;

    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 220,
      standardMs: 140,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    final showIcon = config.tabIcons != TabIconsMode.titlesOnly;
    final showTitle = config.tabIcons != TabIconsMode.iconsOnly;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: _previewCardDecoration(p, config, embedded: widget.embedded),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              _buildTab(
                tab: tabs[i],
                isSelected: tabs[i].id == effectiveSelectedId,
                showIcon: showIcon,
                showTitle: showTitle,
                duration: duration,
                curve: curve,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTab({
    required _PreviewFolderTab tab,
    required bool isSelected,
    required bool showIcon,
    required bool showTitle,
    required Duration duration,
    required Curve curve,
  }) {
    final p = widget.palette;
    final config = widget.config;
    final int? badgeCount = switch (config.tabCounterMode) {
      TabCounterMode.all => tab.allCount > 0 ? tab.allCount : null,
      TabCounterMode.unmuted => tab.unmutedCount > 0 ? tab.unmutedCount : null,
      TabCounterMode.hidden => null,
    };
    final bool isMutedOnly =
        config.tabCounterMode == TabCounterMode.all && tab.unmutedCount == 0;
    final fgColor = isSelected ? p.accent : p.textSecondary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selectedId = tab.id),
        child: AnimatedContainer(
          duration: duration,
          curve: curve,
          padding: EdgeInsets.symmetric(
            horizontal: showTitle ? 11 : 12,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: isSelected ? p.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (showIcon)
                SolarIcon(
                  isSelected ? tab.activeIcon : tab.icon,
                  size: 17,
                  color: fgColor,
                ),
              if (showIcon && showTitle) const SizedBox(width: 6),
              if (showTitle)
                Text(
                  tab.title,
                  maxLines: 1,
                  style: _previewTextStyle(
                    fontFamily: widget.fontFamily,
                    color: fgColor,
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              if (badgeCount != null) ...[
                const SizedBox(width: 6),
                AnimatedContainer(
                  duration: duration,
                  curve: curve,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isMutedOnly
                        ? p.mutedBadge
                        : (isSelected ? p.accent : p.unreadBadge),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: _previewTextStyle(
                      fontFamily: widget.fontFamily,
                      color: isMutedOnly
                          ? Colors.white
                          : _contrastOn(isSelected ? p.accent : p.unreadBadge),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Side-by-side sticker shape/size/timestamp & FAB shape preview (`StickerAndFabPreviewCell`).
class StickerAndFabPreviewCell extends StatelessWidget {
  const StickerAndFabPreviewCell({
    super.key,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.embedded = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: StickerShapeCell(
            palette: palette,
            config: config,
            fontFamily: fontFamily,
            embedded: embedded,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FabShapeCell(
            palette: palette,
            config: config,
            fontFamily: fontFamily,
            embedded: embedded,
          ),
        ),
      ],
    );
    return SizedBox(
      height: embedded ? 174 : 158,
      child: embedded
          ? Padding(padding: const EdgeInsets.all(12), child: row)
          : row,
    );
  }
}

/// Left card inside [StickerAndFabPreviewCell] previewing sticker shape, size & timestamp.
class StickerShapeCell extends StatelessWidget {
  const StickerShapeCell({
    super.key,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.embedded = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 220,
      standardMs: 140,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    final sizeRatio = ((config.stickerSize - 4.0) / 16.0).clamp(0.0, 1.0);
    final stickerDim = 44.0 + (sizeRatio * 28.0);
    final stickerRadius = switch (config.stickerShape) {
      StickerShape.sharp => 4.0,
      StickerShape.rounded => 14.0,
      StickerShape.bubble => (config.bubbleRadius - 4.0).clamp(4.0, 13.0),
    };
    final inBubble = config.stickerShape == StickerShape.bubble;

    final timePill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: palette.serviceBg,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        '19:42',
        style: _previewTextStyle(
          fontFamily: fontFamily,
          color: palette.serviceText,
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    final stickerGraphic = AnimatedContainer(
      duration: duration,
      curve: curve,
      width: stickerDim,
      height: stickerDim,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(stickerRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            palette.accent.withValues(alpha: 0.28),
            palette.outBubble.withValues(alpha: 0.42),
          ],
        ),
        border: Border.all(
          color: palette.accent.withValues(alpha: 0.45),
          width: 1.0,
        ),
      ),
      child: Center(
        child: SolarIcon(
          'sticker',
          size: (stickerDim * 0.52).clamp(22.0, 38.0),
          color: palette.accent,
        ),
      ),
    );

    final stickerWithTime = Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        AnimatedContainer(
          duration: duration,
          curve: curve,
          padding: EdgeInsets.all(inBubble ? 6.0 : 0.0),
          decoration: BoxDecoration(
            color: inBubble ? palette.inBubble : Colors.transparent,
            borderRadius: BorderRadius.circular(
              inBubble ? config.bubbleRadius.clamp(4.0, 17.0) : stickerRadius,
            ),
          ),
          child: stickerGraphic,
        ),
        if (config.stickerTimeMode == StickerTimeMode.standard)
          Positioned(
            right: inBubble ? 6 : 4,
            bottom: inBubble ? 6 : 4,
            child: timePill,
          ),
      ],
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: embedded
          ? _embeddedInsetTileDecoration(palette)
          : _previewCardDecoration(palette, config),
      child: Column(
        children: <Widget>[
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  ChatWallpaper(
                    palette: palette,
                    showPattern: config.showWallpaperPattern,
                    patternIntensity: config.wallpaperPatternIntensity,
                    presetId: config.wallpaperPresetId,
                    customWallpaperPath: config.customWallpaperPath,
                  ),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        stickerWithTime,
                        if (config.stickerTimeMode == StickerTimeMode.side) ...[
                          const SizedBox(width: 6),
                          timePill,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Sticker Shape',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _previewTextStyle(
              fontFamily: fontFamily,
              color: palette.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Right card inside [StickerAndFabPreviewCell] previewing FAB corner morph.
class FabShapeCell extends StatefulWidget {
  const FabShapeCell({
    super.key,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.embedded = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final bool embedded;

  @override
  State<FabShapeCell> createState() => _FabShapeCellState();
}

class _FabShapeCellState extends State<FabShapeCell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _radiusController;

  double _targetRadius(bool squareFab) => squareFab ? 16.0 : 28.0;

  @override
  void initState() {
    super.initState();
    _radiusController = AnimationController.unbounded(
      vsync: this,
      value: _targetRadius(widget.config.squareFab),
    );
  }

  @override
  void didUpdateWidget(covariant FabShapeCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config.squareFab != widget.config.squareFab) {
      final target = _targetRadius(widget.config.squareFab);
      if (widget.config.transitionMode == TransitionMode.spring) {
        final simulation = SpringSimulation(
          Material3Tokens.defaultSpatial.toDescription(),
          _radiusController.value,
          target,
          0.0,
        );
        _radiusController.animateWith(simulation);
      } else {
        _radiusController.animateTo(
          target,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
        );
      }
    }
  }

  @override
  void dispose() {
    _radiusController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: widget.embedded
          ? _embeddedInsetTileDecoration(p)
          : _previewCardDecoration(p, config),
      child: Column(
        children: <Widget>[
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.chatCanvas.withValues(alpha: 0.65),
                  border: Border.all(
                    color: p.divider.withValues(alpha: 0.25),
                    width: 0.75,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Stack(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _SkeletonListItem(palette: p, widthFactor: 0.62),
                          const SizedBox(height: 8),
                          _SkeletonListItem(palette: p, widthFactor: 0.45),
                        ],
                      ),
                    ),
                    Center(
                      child: AnimatedBuilder(
                        animation: _radiusController,
                        builder: (context, child) {
                          final corner =
                              _radiusController.value.clamp(8.0, 28.0);
                          return Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: p.accent,
                              borderRadius: BorderRadius.circular(corner),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: p.accent.withValues(
                                    alpha: p.isDark ? 0.30 : 0.26,
                                  ),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: child,
                          );
                        },
                        child: Center(
                          child: SolarIcon(
                            'edit',
                            size: 22,
                            color: _contrastOn(p.accent),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            config.squareFab ? 'Squircle FAB' : 'Round FAB',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _previewTextStyle(
              fontFamily: widget.fontFamily,
              color: p.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonListItem extends StatelessWidget {
  const _SkeletonListItem({
    required this.palette,
    required this.widthFactor,
  });

  final ExteraPalette palette;
  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: palette.textMuted.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: widthFactor,
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: palette.textMuted.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
