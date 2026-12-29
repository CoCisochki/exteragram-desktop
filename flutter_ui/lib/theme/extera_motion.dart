import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'extera_theme.dart';

/// Physics-based spring curve backed by [SpringSimulation] and normalized to `[0, 1]`.
class ExteraSpringCurve extends Curve {
  ExteraSpringCurve({
    required this.stiffness,
    required this.dampingRatio,
    this.mass = 1.0,
    this.timeScale = 0.55,
  }) : _simulation = SpringSimulation(
          SpringDescription(
            mass: mass,
            stiffness: stiffness,
            damping: 2.0 * dampingRatio * math.sqrt(stiffness * mass),
          ),
          0.0,
          1.0,
          0.0,
        );

  final double stiffness;
  final double dampingRatio;
  final double mass;
  final double timeScale;
  final SpringSimulation _simulation;

  @override
  double transformInternal(double t) {
    if (t <= 0.0) {
      return 0.0;
    }
    if (t >= 1.0) {
      return 1.0;
    }
    final x = _simulation.x(t * timeScale);
    final result = t <= 0.92
        ? x
        : x + (1.0 - x) * ((t - 0.92) / 0.08).clamp(0.0, 1.0);
    return dampingRatio >= 1.0 ? result.clamp(0.0, 1.0) : result;
  }
}

abstract final class ExteraSprings {
  static final Curve snappy = ExteraSpringCurve(
    stiffness: 520.0,
    dampingRatio: 0.72,
  );
  static final Curve bouncy = ExteraSpringCurve(
    stiffness: 460.0,
    dampingRatio: 0.60,
  );
  static final Curve smooth = ExteraSpringCurve(
    stiffness: 460.0,
    dampingRatio: 1.0,
  );

  static const Duration snappyDuration = Duration(milliseconds: 240);
  static const Duration bouncyDuration = Duration(milliseconds: 280);
  static const Duration smoothDuration = Duration(milliseconds: 230);
  static const Duration dismissDuration = Duration(milliseconds: 150);
}

class ExteraMotionScope extends InheritedWidget {
  const ExteraMotionScope({
    super.key,
    required this.animationsEnabled,
    this.transitionMode = TransitionMode.spring,
    required super.child,
  });

  final bool animationsEnabled;
  final TransitionMode transitionMode;

  static ExteraMotionScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ExteraMotionScope>();
  }

  @override
  bool updateShouldNotify(ExteraMotionScope oldWidget) {
    return animationsEnabled != oldWidget.animationsEnabled ||
        transitionMode != oldWidget.transitionMode;
  }
}

abstract final class ExteraMotion {
  static bool animationsEnabled(BuildContext context) {
    return ExteraMotionScope.maybeOf(context)?.animationsEnabled ?? true;
  }

  static Curve curve(
    BuildContext context, {
    bool bouncy = false,
    bool smooth = false,
  }) {
    final scope = ExteraMotionScope.maybeOf(context);
    if (scope != null && scope.transitionMode == TransitionMode.standard) {
      return Curves.easeOut;
    }
    if (bouncy) {
      return ExteraSprings.bouncy;
    }
    if (smooth) {
      return ExteraSprings.smooth;
    }
    return ExteraSprings.snappy;
  }

  static Duration duration(BuildContext context, Duration normal) {
    return animationsEnabled(context) ? normal : Duration.zero;
  }
}

class _ExteraDialogRoute<T> extends RawDialogRoute<T> {
  _ExteraDialogRoute({
    required super.pageBuilder,
    required Duration transitionDuration,
    required Duration reverseTransitionDuration,
    super.barrierDismissible,
    super.barrierColor,
    super.barrierLabel,
    super.transitionBuilder,
  })  : _transitionDuration = transitionDuration,
        _reverseTransitionDuration = reverseTransitionDuration;

  final Duration _transitionDuration;
  final Duration _reverseTransitionDuration;

  @override
  Duration get transitionDuration => _transitionDuration;

  @override
  Duration get reverseTransitionDuration => _reverseTransitionDuration;
}

Future<T?> showExteraDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useRootNavigator = true,
  Duration? transitionDuration,
  Duration? reverseTransitionDuration,
  RouteTransitionsBuilder? transitionBuilder,
}) {
  final enabled = ExteraMotion.animationsEnabled(context);
  final curve = ExteraMotion.curve(context);
  final enterDuration = enabled
      ? (transitionDuration ?? ExteraSprings.snappyDuration)
      : Duration.zero;
  final reverseDuration = enabled
      ? (reverseTransitionDuration ?? ExteraSprings.dismissDuration)
      : Duration.zero;

  return Navigator.of(context, rootNavigator: useRootNavigator).push<T>(
    _ExteraDialogRoute<T>(
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor ?? Colors.black54,
      barrierLabel: barrierLabel ??
          Localizations.of<MaterialLocalizations>(
            context,
            MaterialLocalizations,
          )?.modalBarrierDismissLabel ??
          'Dismiss',
      transitionDuration: enterDuration,
      reverseTransitionDuration: reverseDuration,
      pageBuilder: (dialogCtx, _, __) => builder(dialogCtx),
      transitionBuilder: transitionBuilder ??
          (_, animation, __, child) {
            if (!enabled) {
              return child;
            }
            if (animation.status == AnimationStatus.reverse) {
              final fadeAnim = CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              );
              final scaleAnim = Tween<double>(begin: 0.96, end: 1.0).animate(
                fadeAnim,
              );
              return IgnorePointer(
                ignoring: animation.status == AnimationStatus.reverse,
                child: FadeTransition(
                  opacity: fadeAnim,
                  child: ScaleTransition(
                    scale: scaleAnim,
                    child: child,
                  ),
                ),
              );
            }

            final fadeAnim = CurvedAnimation(
              parent: animation,
              curve: const Interval(0.0, 0.70, curve: Curves.easeOutCubic),
            );
            final scaleAnim = Tween<double>(begin: 0.93, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: curve),
            );
            final slideAnim = Tween<Offset>(
              begin: const Offset(0.0, 0.025),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(parent: animation, curve: curve),
            );

            return FadeTransition(
              opacity: fadeAnim,
              child: SlideTransition(
                position: slideAnim,
                child: ScaleTransition(
                  scale: scaleAnim,
                  child: child,
                ),
              ),
            );
          },
    ),
  );
}

class ExteraSpringTap extends StatefulWidget {
  const ExteraSpringTap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTapUp,
    this.enabled = true,
    this.pressScale = 0.965,
    this.behavior = HitTestBehavior.opaque,
    this.cursor,
    this.onHoverChanged,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final GestureTapUpCallback? onSecondaryTapUp;
  final bool enabled;
  final double pressScale;
  final HitTestBehavior behavior;
  final MouseCursor? cursor;
  final ValueChanged<bool>? onHoverChanged;

  @override
  State<ExteraSpringTap> createState() => _ExteraSpringTapState();
}

class _ExteraSpringTapState extends State<ExteraSpringTap> {
  bool _pressed = false;

  bool get _isInteractive =>
      widget.enabled &&
      (widget.onTap != null ||
          widget.onLongPress != null ||
          widget.onSecondaryTapUp != null);

  void _setPressed(bool next) {
    if (_pressed == next) {
      return;
    }
    setState(() => _pressed = next);
  }

  @override
  void didUpdateWidget(ExteraSpringTap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isInteractive && _pressed) {
      _pressed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final interactive = _isInteractive;
    final enabledMotion = ExteraMotion.animationsEnabled(context);
    final duration = !enabledMotion
        ? Duration.zero
        : (_pressed
            ? const Duration(milliseconds: 120)
            : const Duration(milliseconds: 220));
    final curve = _pressed
        ? Curves.easeOutCubic
        : ExteraMotion.curve(context);

    final cursor = widget.cursor ??
        (interactive ? SystemMouseCursors.click : SystemMouseCursors.basic);

    return MouseRegion(
      cursor: cursor,
      onEnter: (_) => widget.onHoverChanged?.call(true),
      onExit: (_) {
        widget.onHoverChanged?.call(false);
        if (_pressed) {
          _setPressed(false);
        }
      },
      child: GestureDetector(
        behavior: widget.behavior,
        onTapDown: interactive ? (_) => _setPressed(true) : null,
        onTapUp: interactive ? (_) => _setPressed(false) : null,
        onTapCancel: interactive ? () => _setPressed(false) : null,
        onTap: interactive ? widget.onTap : null,
        onLongPress: interactive ? widget.onLongPress : null,
        onSecondaryTapUp: interactive ? widget.onSecondaryTapUp : null,
        child: AnimatedScale(
          scale: interactive && _pressed ? widget.pressScale : 1.0,
          duration: duration,
          curve: curve,
          child: widget.child,
        ),
      ),
    );
  }
}

class ExteraPillTabItem<T> {
  const ExteraPillTabItem({
    required this.value,
    required this.label,
    this.badgeCount = 0,
  });

  final T value;
  final String label;
  final int badgeCount;
}

class ExteraSlidingPillBar<T> extends StatelessWidget {
  const ExteraSlidingPillBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    required this.pillColor,
    required this.backgroundColor,
    required this.activeTextColor,
    required this.inactiveTextColor,
    this.height = 38,
    this.padding = const EdgeInsets.all(3),
    this.borderRadius,
    this.fontFamily,
    this.badgeColor,
    this.badgeTextColor,
  });

  final List<ExteraPillTabItem<T>> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final Color pillColor;
  final Color backgroundColor;
  final Color activeTextColor;
  final Color inactiveTextColor;
  final double height;
  final EdgeInsetsGeometry padding;
  final double? borderRadius;
  final String? fontFamily;
  final Color? badgeColor;
  final Color? badgeTextColor;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }
    final outerRadius = borderRadius ?? (height / 2);
    final innerRadius = math.max(0.0, outerRadius - 3.0);
    final selectedIndex = math.max(
      0,
      items.indexWhere((item) => item.value == selected),
    );
    final duration = ExteraMotion.duration(
      context,
      ExteraSprings.snappyDuration,
    );
    final curve = ExteraMotion.curve(context);

    return Container(
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(outerRadius),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pillWidth = constraints.maxWidth / items.length;
          return Stack(
            children: <Widget>[
              AnimatedPositioned(
                duration: duration,
                curve: curve,
                left: selectedIndex * pillWidth,
                top: 0,
                bottom: 0,
                width: pillWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: pillColor,
                    borderRadius: BorderRadius.circular(innerRadius),
                  ),
                ),
              ),
              Row(
                children: items.map((item) {
                  final isSelected = item.value == selected;
                  return Expanded(
                    child: ExteraSpringTap(
                      pressScale: 0.96,
                      onTap: () => onSelected(item.value),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Flexible(
                                child: AnimatedDefaultTextStyle(
                                  duration: ExteraMotion.duration(
                                    context,
                                    const Duration(milliseconds: 160),
                                  ),
                                  style: TextStyle(
                                    color: isSelected
                                        ? activeTextColor
                                        : inactiveTextColor,
                                    fontSize: 12.8,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                  child: Text(
                                    item.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              if (item.badgeCount > 0) ...<Widget>[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badgeColor ??
                                        (isSelected
                                            ? activeTextColor.withValues(
                                                alpha: 0.22,
                                              )
                                            : pillColor),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${item.badgeCount}',
                                    style: TextStyle(
                                      color: badgeTextColor ?? activeTextColor,
                                      fontSize: 10.0,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(growable: false),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ExteraBouncePop extends StatefulWidget {
  const ExteraBouncePop({
    super.key,
    required this.triggerKey,
    required this.child,
    this.peakScale = 1.16,
  });

  final Object? triggerKey;
  final Widget child;
  final double peakScale;

  @override
  State<ExteraBouncePop> createState() => _ExteraBouncePopState();
}

class _ExteraBouncePopState extends State<ExteraBouncePop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: ExteraSprings.bouncyDuration,
    );
    _rebuildAnimation();
  }

  void _rebuildAnimation() {
    _scaleAnim = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1.0, end: widget.peakScale)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 35,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: widget.peakScale, end: 1.0)
            .chain(CurveTween(curve: ExteraSprings.bouncy)),
        weight: 65,
      ),
    ]).animate(_controller);
  }

  @override
  void didUpdateWidget(ExteraBouncePop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peakScale != widget.peakScale) {
      _rebuildAnimation();
    }
    if (widget.triggerKey != oldWidget.triggerKey &&
        ExteraMotion.animationsEnabled(context)) {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, child) => Transform.scale(
        scale: _controller.isAnimating ? _scaleAnim.value : 1.0,
        child: child,
      ),
      child: widget.child,
    );
  }
}

class ExteraTypingDots extends StatefulWidget {
  const ExteraTypingDots({
    super.key,
    required this.color,
    this.size = 4.0,
    this.spacing = 2.5,
  });

  final Color color;
  final double size;
  final double spacing;

  @override
  State<ExteraTypingDots> createState() => _ExteraTypingDotsState();
}

class _ExteraTypingDotsState extends State<ExteraTypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 960),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ExteraMotion.animationsEnabled(context)) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) {
        final t = _controller.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < 3; i++) ...<Widget>[
              if (i > 0) SizedBox(width: widget.spacing),
              _buildDot(t, i),
            ],
          ],
        );
      },
    );
  }

  Widget _buildDot(double t, int index) {
    final phase = (t - index * 0.16) % 1.0;
    final wave = math.max(0.0, math.sin(phase * math.pi * 2.0));
    final dy = -widget.size * 0.55 * wave;
    final scale = 0.85 + 0.28 * wave;
    final opacity = 0.45 + 0.55 * wave;

    return Transform.translate(
      offset: Offset(0.0, dy),
      child: Transform.scale(
        scale: scale,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: opacity),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
