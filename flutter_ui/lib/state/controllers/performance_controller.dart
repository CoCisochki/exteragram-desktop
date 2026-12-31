import 'dart:io';
import 'dart:ui';

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart';

enum PerformanceTier {
  auto,
  ultra,
  balanced,
  potato,
}

class PerformancePolicy {
  const PerformancePolicy({
    required this.requestedTier,
    required this.effectiveTier,
    required this.cpuCores,
    required this.totalRamMb,
    required this.softwareGl,
    required this.glRenderer,
    required this.allowStaticBlur,
    required this.allowChromeBlur,
    required this.allowHeavyShadows,
    required this.allowSnowflakes,
    required this.allowHolographic,
    required this.allowCustomEmojiAnimation,
    required this.maxStickerFps,
    required this.imageCacheMaxBytes,
    required this.imageCacheMaxCount,
    required this.maxCustomEmojiCache,
    required this.transitionScale,
    required this.decodeScaleFactor,
    required this.historyMemoryWindow,
  });

  final PerformanceTier requestedTier;
  final PerformanceTier effectiveTier;
  final int cpuCores;
  final int totalRamMb;
  final bool softwareGl;
  final String glRenderer;
  final bool allowStaticBlur;
  final bool allowChromeBlur;
  final bool allowHeavyShadows;
  final bool allowSnowflakes;
  final bool allowHolographic;
  final bool allowCustomEmojiAnimation;
  final int maxStickerFps;
  final int imageCacheMaxBytes;
  final int imageCacheMaxCount;
  final int maxCustomEmojiCache;
  final double transitionScale;
  final double decodeScaleFactor;
  final int historyMemoryWindow;

  bool get isPotato => effectiveTier == PerformanceTier.potato;
  bool get isBalanced => effectiveTier == PerformanceTier.balanced;
  bool get isUltra => effectiveTier == PerformanceTier.ultra;

  Duration scaleDuration(Duration base) {
    if (transitionScale <= 0.0) {
      return Duration.zero;
    }
    final ms = (base.inMilliseconds * transitionScale).round().clamp(0, 600);
    return Duration(milliseconds: ms);
  }

  static String tierLabel(PerformanceTier tier) {
    switch (tier) {
      case PerformanceTier.auto:
        return 'Auto';
      case PerformanceTier.ultra:
        return 'Ultra';
      case PerformanceTier.balanced:
        return 'Balanced';
      case PerformanceTier.potato:
        return 'Potato Mode';
    }
  }

  String get hardwareSummary {
    final ramGb = totalRamMb > 0
        ? '${(totalRamMb / 1024.0).toStringAsFixed(1)} GB RAM'
        : 'RAM n/a';
    final glTag = softwareGl
        ? 'Software GL'
        : (glRenderer.isNotEmpty ? glRenderer : 'Hardware GL');
    return '$cpuCores cores, $ramGb, $glTag';
  }

  static PerformancePolicy forTier(
    PerformanceTier requested, {
    required int cpuCores,
    required int totalRamMb,
    required bool softwareGl,
    required String glRenderer,
  }) {
    final effective = requested == PerformanceTier.auto
        ? detectTier(
            cpuCores: cpuCores,
            totalRamMb: totalRamMb,
            softwareGl: softwareGl,
            glRenderer: glRenderer,
          )
        : requested;

    switch (effective) {
      case PerformanceTier.ultra:
        return PerformancePolicy(
          requestedTier: requested,
          effectiveTier: effective,
          cpuCores: cpuCores,
          totalRamMb: totalRamMb,
          softwareGl: softwareGl,
          glRenderer: glRenderer,
          allowStaticBlur: true,
          allowChromeBlur: true,
          allowHeavyShadows: true,
          allowSnowflakes: true,
          allowHolographic: true,
          allowCustomEmojiAnimation: true,
          maxStickerFps: 60,
          imageCacheMaxBytes: 32 * 1024 * 1024,
          imageCacheMaxCount: 160,
          maxCustomEmojiCache: 72,
          transitionScale: 1.0,
          decodeScaleFactor: 2.0,
          historyMemoryWindow: 200,
        );
      case PerformanceTier.auto:
      case PerformanceTier.balanced:
        return PerformancePolicy(
          requestedTier: requested,
          effectiveTier: PerformanceTier.balanced,
          cpuCores: cpuCores,
          totalRamMb: totalRamMb,
          softwareGl: softwareGl,
          glRenderer: glRenderer,
          allowStaticBlur: true,
          allowChromeBlur: false,
          allowHeavyShadows: true,
          allowSnowflakes: false,
          allowHolographic: true,
          allowCustomEmojiAnimation: true,
          maxStickerFps: 30,
          imageCacheMaxBytes: 24 * 1024 * 1024,
          imageCacheMaxCount: 120,
          maxCustomEmojiCache: 56,
          transitionScale: 0.85,
          decodeScaleFactor: 1.5,
          historyMemoryWindow: 150,
        );
      case PerformanceTier.potato:
        return PerformancePolicy(
          requestedTier: requested,
          effectiveTier: effective,
          cpuCores: cpuCores,
          totalRamMb: totalRamMb,
          softwareGl: softwareGl,
          glRenderer: glRenderer,
          allowStaticBlur: false,
          allowChromeBlur: false,
          allowHeavyShadows: false,
          allowSnowflakes: false,
          allowHolographic: false,
          allowCustomEmojiAnimation: false,
          maxStickerFps: 15,
          imageCacheMaxBytes: 16 * 1024 * 1024,
          imageCacheMaxCount: 90,
          maxCustomEmojiCache: 40,
          transitionScale: 0.35,
          decodeScaleFactor: 1.0,
          historyMemoryWindow: 100,
        );
    }
  }

  static PerformanceTier detectTier({
    required int cpuCores,
    required int totalRamMb,
    required bool softwareGl,
    required String glRenderer,
  }) {
    final gl = glRenderer.toLowerCase();
    final isSoftOrOldGpu = softwareGl ||
        gl.contains('llvmpipe') ||
        gl.contains('softpipe') ||
        gl.contains('swrast') ||
        gl.contains('swiftshader') ||
        gl.contains('intel(r) hd graphics 2') ||
        gl.contains('intel(r) hd graphics 3') ||
        gl.contains('intel(r) hd graphics 4') ||
        gl.contains('intel(r) gma');

    if (isSoftOrOldGpu ||
        cpuCores <= 2 ||
        (totalRamMb > 0 && totalRamMb < 4500)) {
      return PerformanceTier.potato;
    }

    final isStrongGpu = gl.contains('nvidia') ||
        gl.contains('geforce') ||
        gl.contains('radeon rx') ||
        gl.contains('amd radeon') ||
        gl.contains('apple') ||
        gl.contains('arc ');
    if (cpuCores >= 8 && (totalRamMb == 0 || totalRamMb >= 11000) && isStrongGpu) {
      return PerformanceTier.ultra;
    }
    if (cpuCores >= 8 && totalRamMb >= 14000 && gl.isEmpty) {
      return PerformanceTier.ultra;
    }
    return PerformanceTier.balanced;
  }
}

class PerformanceController extends ValueNotifier<PerformancePolicy> {
  PerformanceController._() : super(_initialPolicy());

  static final PerformanceController instance = PerformanceController._();

  static PerformancePolicy _initialPolicy() {
    final env = Platform.environment;
    final softwareEnv = Platform.isLinux &&
        (env['LIBGL_ALWAYS_SOFTWARE'] == '1' ||
            env['LIBGL_ALWAYS_SOFTWARE'] == 'true' ||
            env['GALLIUM_DRIVER'] == 'llvmpipe');
    return PerformancePolicy.forTier(
      PerformanceTier.auto,
      cpuCores: Platform.numberOfProcessors,
      totalRamMb: _detectTotalRamMb(),
      softwareGl: softwareEnv,
      glRenderer: '',
    );
  }

  static int _detectTotalRamMb() {
    if (!Platform.isLinux) {
      return 0;
    }
    try {
      final text = File('/proc/meminfo').readAsStringSync();
      for (final line in text.split('\n')) {
        if (line.startsWith('MemTotal:')) {
          final parts = line.split(RegExp(r'\s+'));
          if (parts.length >= 2) {
            final kb = int.tryParse(parts[1]) ?? 0;
            return kb ~/ 1024;
          }
        }
      }
    } catch (_) {}
    return 0;
  }

  PerformancePolicy get policy => value;

  void configure({
    PerformanceTier? tier,
    String? glRenderer,
    bool? softwareGl,
    int? totalRamMb,
  }) {
    final current = value;
    final next = PerformancePolicy.forTier(
      tier ?? current.requestedTier,
      cpuCores: current.cpuCores,
      totalRamMb: (totalRamMb != null && totalRamMb > 0)
          ? totalRamMb
          : current.totalRamMb,
      softwareGl: softwareGl ?? current.softwareGl,
      glRenderer: glRenderer ?? current.glRenderer,
    );
    if (next.requestedTier != current.requestedTier ||
        next.effectiveTier != current.effectiveTier ||
        next.totalRamMb != current.totalRamMb ||
        next.glRenderer != current.glRenderer ||
        next.softwareGl != current.softwareGl) {
      value = next;
    }
    applyToImageCache();
  }

  void applyToImageCache() {
    try {
      final cache = PaintingBinding.instance.imageCache;
      cache.maximumSizeBytes = value.imageCacheMaxBytes;
      cache.maximumSize = value.imageCacheMaxCount;
    } catch (_) {}
  }
}

/// Renders a BackdropFilter only when the active PerformanceTier allows it.
Widget exteraOptionalBlur({
  required bool enabled,
  required double sigmaX,
  required double sigmaY,
  required Widget child,
  TileMode tileMode = TileMode.clamp,
}) {
  if (!enabled || (sigmaX <= 0 && sigmaY <= 0)) {
    return child;
  }
  return BackdropFilter(
    filter: ImageFilter.blur(
      sigmaX: sigmaX,
      sigmaY: sigmaY,
      tileMode: tileMode,
    ),
    child: child,
  );
}
