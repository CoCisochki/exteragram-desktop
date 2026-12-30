part of '../media_viewer_dialog.dart';

class _SaveAllPillButton extends StatefulWidget {
  const _SaveAllPillButton({
    required this.palette,
    required this.fontFamily,
    required this.count,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final int count;
  final VoidCallback onTap;

  @override
  State<_SaveAllPillButton> createState() => _SaveAllPillButtonState();
}

class _SaveAllPillButtonState extends State<_SaveAllPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: widget.count == 1
          ? 'Save 1 item to folder'
          : 'Save all ${widget.count} items to folder',
      child: ExteraSpringTap(
        pressScale: 0.94,
        onTap: widget.onTap,
        onHoverChanged: (h) => setState(() => _hovered = h),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: _hovered ? p.accent.withValues(alpha: 0.22) : p.accentSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('save', size: 14, color: p.accent),
              const SizedBox(width: 5),
              Text(
                'Save All',
                style: TextStyle(
                  color: p.accent,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ViewerIconButton extends StatefulWidget {
  const _ViewerIconButton({
    required this.palette,
    this.icon,
    this.customIcon,
    this.hoverCustomIcon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? icon;
  final Widget? customIcon;
  final Widget? hoverCustomIcon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_ViewerIconButton> createState() => _ViewerIconButtonState();
}

class _ViewerIconButtonState extends State<_ViewerIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final iconWidget = widget.customIcon != null
        ? (_hovered ? (widget.hoverCustomIcon ?? widget.customIcon!) : widget.customIcon!)
        : SolarIcon(
            widget.icon ?? 'more',
            size: 18,
            color: _hovered ? p.textPrimary : p.textSecondary,
          );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: iconWidget,
          ),
        ),
      ),
    );
  }
}

class _RotateIcon extends StatelessWidget {
  const _RotateIcon({
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _RotateIconPainter(color),
    );
  }
}

class _RotateIconPainter extends CustomPainter {
  const _RotateIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final rect = Rect.fromLTWH(
      size.width * 0.16,
      size.height * 0.18,
      size.width * 0.68,
      size.height * 0.68,
    );
    canvas.drawArc(rect, -math.pi * 0.18, math.pi * 1.48, false, paint);

    final tipX = size.width * 0.78;
    final tipY = size.height * 0.34;
    final arrow = Path()
      ..moveTo(tipX - size.width * 0.16, tipY + size.height * 0.02)
      ..lineTo(tipX, tipY)
      ..lineTo(tipX + size.width * 0.02, tipY - size.height * 0.16);
    canvas.drawPath(arrow, paint);
  }

  @override
  bool shouldRepaint(covariant _RotateIconPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _GalleryArrowPill extends StatefulWidget {
  const _GalleryArrowPill({
    required this.palette,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_GalleryArrowPill> createState() => _GalleryArrowPillState();
}

class _GalleryArrowPillState extends State<_GalleryArrowPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _hovered ? 1.06 : 1.0,
            duration: const Duration(milliseconds: 130),
            curve: Curves.easeOutCubic,
            child: GlassSurface(
              palette: p,
              surfaceStyle: widget.surfaceStyle,
              outlineStyle: widget.outlineStyle,
              borderRadius: BorderRadius.circular(22),
              width: 44,
              height: 44,
              child: Center(
                child: SolarIcon(
                  widget.icon,
                  size: 20,
                  color: _hovered ? p.textPrimary : p.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VideoControlsBar extends StatelessWidget {
  const _VideoControlsBar({
    required this.palette,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.fontFamily,
    required this.state,
    required this.fallbackDurationMs,
    required this.onTogglePlay,
    required this.onSeekMs,
    required this.onToggleMute,
    required this.onVolumeChanged,
    required this.onCycleSpeed,
  });

  final ExteraPalette palette;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final String? fontFamily;
  final VideoViewerState state;
  final int fallbackDurationMs;
  final VoidCallback onTogglePlay;
  final ValueChanged<int> onSeekMs;
  final VoidCallback onToggleMute;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onCycleSpeed;

  String _speedLabel(double speed) {
    if ((speed - 1.5).abs() < 0.1) return '1.5x';
    if ((speed - 2.0).abs() < 0.1) return '2x';
    return '1x';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final durMs =
        state.durationMs > 0 ? state.durationMs : fallbackDurationMs;
    final posMs = durMs > 0
        ? state.positionMs.clamp(0, durMs)
        : math.max(0, state.positionMs);
    final progress01 = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;
    final isPlaying = state.playing && !state.paused && !state.stopped;
    final isMuted = state.muted || state.volume <= 0.01;

    return GlassSurface(
      palette: p,
      surfaceStyle: surfaceStyle,
      outlineStyle: outlineStyle,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        children: <Widget>[
          _ViewerIconButton(
            palette: p,
            icon: isPlaying ? 'pause' : 'play',
            tooltip: isPlaying ? 'Pause (Space)' : 'Play (Space)',
            onTap: onTogglePlay,
          ),
          const SizedBox(width: 8),
          Text(
            '${formatMediaDurationMs(posMs)} / ${formatMediaDurationMs(durMs)}',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 11.8,
              fontWeight: FontWeight.w500,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                void seekAt(double dx) {
                  if (durMs <= 0 || w <= 0) return;
                  final ratio = (dx / w).clamp(0.0, 1.0);
                  onSeekMs((durMs * ratio).round());
                }

                return MouseRegion(
                  cursor: durMs > 0
                      ? SystemMouseCursors.click
                      : MouseCursor.defer,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => seekAt(d.localPosition.dx),
                    onHorizontalDragUpdate: (d) => seekAt(d.localPosition.dx),
                    child: SizedBox(
                      height: 22,
                      child: Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            height: 4,
                            color: p.textSecondary.withValues(alpha: 0.28),
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: progress01,
                              heightFactor: 1.0,
                              child: ColoredBox(color: p.accent),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          _ViewerIconButton(
            palette: p,
            icon: isMuted ? 'mute' : 'unmute',
            tooltip: isMuted ? 'Unmute' : 'Mute',
            onTap: onToggleMute,
          ),
          SizedBox(
            width: 68,
            child: ExteraM3Slider(
              palette: p,
              value: isMuted ? 0.0 : state.volume.clamp(0.0, 1.0),
              min: 0.0,
              max: 1.0,
              onChanged: onVolumeChanged,
            ),
          ),
          const SizedBox(width: 6),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Tooltip(
              message: 'Playback speed',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onCycleSpeed,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _speedLabel(state.speed),
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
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

class _ViewerThumbStrip extends StatefulWidget {
  const _ViewerThumbStrip({
    required this.store,
    required this.palette,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.items,
    required this.activeIndex,
    required this.onSelect,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final List<ChatMessage> items;
  final int activeIndex;
  final ValueChanged<int> onSelect;

  @override
  State<_ViewerThumbStrip> createState() => _ViewerThumbStripState();
}

class _ViewerThumbStripState extends State<_ViewerThumbStrip> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollActiveIntoView(animate: false));
  }

  @override
  void didUpdateWidget(covariant _ViewerThumbStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndex != widget.activeIndex ||
        oldWidget.items.length != widget.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollActiveIntoView(animate: true));
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollActiveIntoView({required bool animate}) {
    if (!mounted || !_scrollCtrl.hasClients) {
      return;
    }
    const stride = 50.0; // 44px thumb + 6px gap
    final viewport = _scrollCtrl.position.viewportDimension;
    final desired = (widget.activeIndex * stride + 22.0) - viewport * 0.5;
    final clamped = desired.clamp(0.0, _scrollCtrl.position.maxScrollExtent);
    if (animate) {
      _scrollCtrl.animateTo(
        clamped,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollCtrl.jumpTo(clamped);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final maxStripW = math.min(640.0, widget.items.length * 52.0 + 16.0);
    return GlassSurface(
      palette: p,
      surfaceStyle: widget.surfaceStyle,
      outlineStyle: widget.outlineStyle,
      borderRadius: BorderRadius.circular(14),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: SizedBox(
        width: maxStripW,
        height: 44,
        child: ListView.separated(
          controller: _scrollCtrl,
          scrollDirection: Axis.horizontal,
          itemCount: widget.items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (context, i) {
            final item = widget.items[i];
            final selected = i == widget.activeIndex;
            final isPhoto = item.mediaType == 'photo';
            final listenable = isPhoto
                ? widget.store.photoNotifier(item.peerId, item.msgId)
                : widget.store.docThumbNotifier(item.peerId, item.msgId);
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onSelect(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: selected ? p.accent : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: ValueListenableBuilder<int>(
                      valueListenable: listenable,
                      builder: (context, _, __) {
                        final bytes = isPhoto
                            ? widget.store.photoFor(item.peerId, item.msgId)
                            : widget.store.docThumbFor(item.peerId, item.msgId);
                        if (bytes != null) {
                          return Image.memory(
                            bytes,
                            fit: BoxFit.cover,
                            cacheWidth: 96,
                            gaplessPlayback: true,
                          );
                        }
                        return ColoredBox(
                          color: p.hoverRow,
                          child: Center(
                            child: SolarIcon(
                              item.mediaType == 'video' ? 'video' : 'photo',
                              size: 16,
                              color: p.textSecondary,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
