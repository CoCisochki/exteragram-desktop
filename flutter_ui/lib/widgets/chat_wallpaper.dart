import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/extera_theme.dart';

class WallpaperPreset {
  const WallpaperPreset({
    required this.id,
    required this.name,
    required this.canvas,
    required this.colors,
  });

  final int id;
  final String name;
  final Color? canvas;
  final List<Color> colors;
}

abstract final class ExteraWallpaperPresets {
  static const List<WallpaperPreset> presets = <WallpaperPreset>[
    WallpaperPreset(
      id: 0,
      name: 'Theme Default',
      canvas: null,
      colors: <Color>[],
    ),
    WallpaperPreset(
      id: 1,
      name: 'Dark Blue Silk',
      canvas: Color(0xFF151E27),
      colors: <Color>[
        Color(0xFF2B5278),
        Color(0xFF1E3F5E),
        Color(0xFF33618F),
        Color(0xFF1A3148),
      ],
    ),
    WallpaperPreset(
      id: 2,
      name: 'Night Graphite',
      canvas: Color(0xFF0E0F12),
      colors: <Color>[
        Color(0xFF2A3B59),
        Color(0xFF1F2735),
        Color(0xFF3A4E73),
        Color(0xFF212B3D),
      ],
    ),
    WallpaperPreset(
      id: 3,
      name: 'Aurora Teal',
      canvas: Color(0xFF0C1819),
      colors: <Color>[
        Color(0xFF1D6E6B),
        Color(0xFF2D5F8A),
        Color(0xFF328268),
        Color(0xFF184B59),
      ],
    ),
    WallpaperPreset(
      id: 4,
      name: 'Deep Indigo',
      canvas: Color(0xFF111221),
      colors: <Color>[
        Color(0xFF474CA6),
        Color(0xFF2F407A),
        Color(0xFF6B4E9C),
        Color(0xFF2B3166),
      ],
    ),
    WallpaperPreset(
      id: 5,
      name: 'Forest Moss',
      canvas: Color(0xFF0E1712),
      colors: <Color>[
        Color(0xFF366948),
        Color(0xFF274D3C),
        Color(0xFF537A42),
        Color(0xFF224234),
      ],
    ),
    WallpaperPreset(
      id: 6,
      name: 'Warm Dusk',
      canvas: Color(0xFF191315),
      colors: <Color>[
        Color(0xFF8A4B4B),
        Color(0xFF59384F),
        Color(0xFF9C6644),
        Color(0xFF4B2D3E),
      ],
    ),
    WallpaperPreset(
      id: 7,
      name: 'Classic Telegram Green',
      canvas: Color(0xFFD7E4DA),
      colors: <Color>[
        Color(0xFFDBDDBB),
        Color(0xFF6BA587),
        Color(0xFFD5D88D),
        Color(0xFF88B884),
      ],
    ),
  ];

  static WallpaperPreset byId(int id) {
    for (final p in presets) {
      if (p.id == id) {
        return p;
      }
    }
    return presets.first;
  }
}

class ChatWallpaper extends StatefulWidget {
  const ChatWallpaper({
    super.key,
    required this.palette,
    this.showPattern = true,
    this.patternIntensity = 0.28,
    this.presetId = 0,
    this.customWallpaperPath = '',
  });

  final ExteraPalette palette;
  final bool showPattern;
  final double patternIntensity;
  final int presetId;
  final String customWallpaperPath;

  @override
  State<ChatWallpaper> createState() => _ChatWallpaperState();
}

class _ChatWallpaperState extends State<ChatWallpaper> {
  File? _customFile;
  bool _customFileExists = false;

  ShaderCallback? _cachedShaderCallback;
  Color? _cachedC0;
  Color? _cachedC1;
  Color? _cachedC2;
  Color? _cachedC3;
  double _cachedAlpha = -1.0;

  @override
  void initState() {
    super.initState();
    _syncCustomFile();
  }

  @override
  void didUpdateWidget(covariant ChatWallpaper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customWallpaperPath != widget.customWallpaperPath) {
      _syncCustomFile();
    }
  }

  void _syncCustomFile() {
    if (widget.customWallpaperPath.isEmpty) {
      _customFile = null;
      _customFileExists = false;
      return;
    }
    final file = File(widget.customWallpaperPath);
    _customFile = file;
    _customFileExists = file.existsSync();
  }

  ShaderCallback _shaderFor(
    Color c0,
    Color c1,
    Color c2,
    Color c3,
    double alpha,
  ) {
    if (_cachedShaderCallback != null &&
        _cachedC0 == c0 &&
        _cachedC1 == c1 &&
        _cachedC2 == c2 &&
        _cachedC3 == c3 &&
        _cachedAlpha == alpha) {
      return _cachedShaderCallback!;
    }
    _cachedC0 = c0;
    _cachedC1 = c1;
    _cachedC2 = c2;
    _cachedC3 = c3;
    _cachedAlpha = alpha;
    final grad = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[
        c0.withValues(alpha: alpha),
        c1.withValues(alpha: alpha),
        c2.withValues(alpha: alpha),
        c3.withValues(alpha: alpha),
      ],
      stops: const <double>[0.0, 0.34, 0.68, 1.0],
    );
    _cachedShaderCallback = (Rect bounds) => grad.createShader(bounds);
    return _cachedShaderCallback!;
  }

  Widget _buildFourColorMesh(Color c0, Color c1, Color c2, Color c3) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[c0, c1, c2, c3],
              stops: const <double>[0.0, 0.34, 0.68, 1.0],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: <Color>[
                c2.withValues(alpha: 0.48),
                Colors.transparent,
                c0.withValues(alpha: 0.42),
              ],
              stops: const <double>[0.0, 0.5, 1.0],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    if (_customFileExists && _customFile != null) {
      return RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Image.file(
              _customFile!,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => ColoredBox(color: palette.chatCanvas),
            ),
            if (palette.isDark)
              ColoredBox(color: Colors.black.withValues(alpha: 0.28)),
          ],
        ),
      );
    }

    final preset = ExteraWallpaperPresets.byId(widget.presetId);
    final presetCanvas = preset.canvas;
    final presetMatchesTheme = preset.id != 0 &&
        presetCanvas != null &&
        (palette.isDark
            ? presetCanvas.computeLuminance() <= 0.45
            : presetCanvas.computeLuminance() > 0.45);
    final colors =
        presetMatchesTheme ? preset.colors : palette.wallpaperColors;
    final canvasBg =
        (presetMatchesTheme ? presetCanvas : null) ?? palette.chatCanvas;

    final c0 = colors.isNotEmpty ? colors[0] : canvasBg;
    final c1 = colors.length > 1 ? colors[1] : c0;
    final c2 = colors.length > 2 ? colors[2] : c1;
    final c3 = colors.length > 3 ? colors[3] : c2;

    final double intensity = widget.patternIntensity.clamp(0.0, 0.65);

    if (palette.isDark) {
      // Negative-intensity dark wallpaper: deep dark canvas beneath, and the
      // doodle pattern carries gradient + alpha in one ShaderMask pass.
      final double patternAlpha = (intensity * 1.15).clamp(0.0, 0.72);
      return RepaintBoundary(
        child: SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ColoredBox(color: canvasBg),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.32, -0.35),
                    radius: 1.35,
                    colors: <Color>[
                      c0.withValues(alpha: 0.20),
                      c1.withValues(alpha: 0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              if (widget.showPattern && intensity > 0)
                IgnorePointer(
                  child: ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: _shaderFor(c0, c1, c2, c3, patternAlpha),
                    child: Image.asset(
                      'assets/wallpapers/default_pattern.png',
                      repeat: ImageRepeat.repeat,
                      scale: 1.45,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    // Light mode: soft 4-color gradient canvas + subtle darkened doodle pattern.
    final double lightPatternAlpha = (intensity * 0.42).clamp(0.0, 0.30);
    return RepaintBoundary(
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: canvasBg),
            _buildFourColorMesh(c0, c1, c2, c3),
            if (widget.showPattern && intensity > 0)
              IgnorePointer(
                child: Image.asset(
                  'assets/wallpapers/default_pattern.png',
                  repeat: ImageRepeat.repeat,
                  scale: 1.45,
                  filterQuality: FilterQuality.medium,
                  color: Colors.black.withValues(alpha: lightPatternAlpha),
                  colorBlendMode: BlendMode.srcIn,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
