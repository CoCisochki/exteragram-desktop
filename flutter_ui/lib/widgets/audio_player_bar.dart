import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import 'bubbles/bubble_media.dart';
import 'bubbles/bubble_meta.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

class AudioPlayerBar extends StatefulWidget {
  const AudioPlayerBar({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;

  @override
  State<AudioPlayerBar> createState() => _AudioPlayerBarState();
}

class _AudioPlayerBarState extends State<AudioPlayerBar> {
  String _dismissedTrackKey = '';
  bool _wasPlayingOnTrack = false;

  String _trackKey(AudioPlayerState st) =>
      '${st.peerId}:${st.msgId}:${st.docId}';

  double _nextSpeed(double current) {
    if (current < 1.25) return 1.5;
    if (current < 1.75) return 2.0;
    return 1.0;
  }

  String _speedLabel(double speed) {
    if ((speed - 1.5).abs() < 0.1) return '1.5x';
    if ((speed - 2.0).abs() < 0.1) return '2x';
    return '1x';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AudioPlayerState>(
      valueListenable: widget.store.audioPlayerStateNotifier,
      builder: (context, st, _) {
        final key = _trackKey(st);
        if (!st.active || st.stopped) {
          if (_dismissedTrackKey.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _dismissedTrackKey.isNotEmpty) {
                setState(() {
                  _dismissedTrackKey = '';
                  _wasPlayingOnTrack = false;
                });
              }
            });
          }
          return const SizedBox.shrink();
        }

        if (key == _dismissedTrackKey) {
          if (st.playing && !_wasPlayingOnTrack) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() {
                  _dismissedTrackKey = '';
                  _wasPlayingOnTrack = true;
                });
              }
            });
          } else {
            return const SizedBox.shrink();
          }
        }
        _wasPlayingOnTrack = st.playing;

        final p = widget.palette;
        final config = widget.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : config.glassSurfaceStyle;
        final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
            ? GlassOutlineStyle.glare
            : config.glassOutlineStyle;

        final title = st.title.trim().isNotEmpty
            ? st.title.trim()
            : (st.isVoice ? 'Voice message' : 'Audio track');
        final performer = st.performer.trim();
        final durMs = st.durationMs;
        final posMs = durMs > 0 ? st.positionMs.clamp(0, durMs) : st.positionMs;
        final progress01 =
            durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;
        final timeText = durMs > 0
            ? '${formatMediaDurationMs(posMs)} / ${formatMediaDurationMs(durMs)}'
            : formatMediaDurationMs(posMs);
        final subtitle = performer.isNotEmpty
            ? '$performer · $timeText'
            : timeText;

        final canSeek = st.peerId != 0 && st.msgId != 0 && durMs > 0;
        final canJump = st.peerId != 0 && st.msgId != 0;

        return SelectionContainer.disabled(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: GlassSurface(
                  palette: p,
                  baseColor: p.elevatedBg,
                  surfaceStyle: surfaceStyle,
                  outlineStyle: outlineStyle,
                  borderRadius: BorderRadius.circular(18),
                  padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
                  shadows: <BoxShadow>[
                    BoxShadow(
                      color: p.isDark
                          ? const Color(0x36000000)
                          : const Color(0x1A000000),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          _BarIconButton(
                            palette: p,
                            icon: 'back',
                            tooltip: 'Previous',
                            enabled: st.canPrev,
                            size: 28,
                            iconSize: 15,
                            onTap: st.canPrev
                                ? () => widget.store.playerNextPrev(-1)
                                : null,
                          ),
                          const SizedBox(width: 2),
                          _PlayCircleButton(
                            palette: p,
                            playing: st.playing && !st.paused,
                            onTap: canJump
                                ? () => widget.store.bridge.voicePlayPause(
                                      st.peerId,
                                      st.msgId,
                                    )
                                : null,
                          ),
                          const SizedBox(width: 2),
                          _BarIconButton(
                            palette: p,
                            icon: 'chevron_right',
                            tooltip: 'Next',
                            enabled: st.canNext,
                            size: 28,
                            iconSize: 15,
                            onTap: st.canNext
                                ? () => widget.store.playerNextPrev(1)
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: MouseRegion(
                              cursor: canJump
                                  ? SystemMouseCursors.click
                                  : MouseCursor.defer,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: canJump
                                    ? () => widget.store.jumpToMessage(
                                          st.peerId,
                                          st.msgId,
                                        )
                                    : null,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 12.8,
                                        fontWeight: FontWeight.w600,
                                        height: 1.15,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 11.2,
                                        height: 1.15,
                                        fontFeatures: const <FontFeature>[
                                          FontFeature.tabularFigures(),
                                        ],
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _SpeedChip(
                            palette: p,
                            label: _speedLabel(st.speed),
                            fontFamily: fontFamily,
                            onTap: () => widget.store.playerSetSpeed(
                              _nextSpeed(st.speed),
                            ),
                          ),
                          const SizedBox(width: 4),
                          _BarIconButton(
                            palette: p,
                            icon: 'close',
                            tooltip: 'Close player',
                            enabled: true,
                            size: 28,
                            iconSize: 14,
                            onTap: () {
                              if (st.playing &&
                                  !st.paused &&
                                  st.peerId != 0 &&
                                  st.msgId != 0) {
                                widget.store.bridge.voicePlayPause(
                                  st.peerId,
                                  st.msgId,
                                );
                              }
                              setState(() {
                                _dismissedTrackKey = key;
                                _wasPlayingOnTrack = false;
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      _SeekScrubber(
                        palette: p,
                        progress01: progress01,
                        enabled: canSeek,
                        onSeek: (ratio) {
                          if (canSeek) {
                            widget.store.bridge.voiceSeek(
                              st.peerId,
                              st.msgId,
                              ratio.clamp(0.0, 1.0),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PlayCircleButton extends StatefulWidget {
  const _PlayCircleButton({
    required this.palette,
    required this.playing,
    this.onTap,
  });

  final ExteraPalette palette;
  final bool playing;
  final VoidCallback? onTap;

  @override
  State<_PlayCircleButton> createState() => _PlayCircleButtonState();
}

class _PlayCircleButtonState extends State<_PlayCircleButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: _hovered ? p.accent.withValues(alpha: 0.86) : p.accent,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: SolarIcon(
            widget.playing ? 'pause' : 'play',
            size: 14,
            color: p.onAccent,
          ),
        ),
      ),
    );
  }
}

class _BarIconButton extends StatefulWidget {
  const _BarIconButton({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.size,
    required this.iconSize,
    this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final bool enabled;
  final double size;
  final double iconSize;
  final VoidCallback? onTap;

  @override
  State<_BarIconButton> createState() => _BarIconButtonState();
}

class _BarIconButtonState extends State<_BarIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = widget.enabled
        ? (_hovered ? p.textPrimary : p.textSecondary)
        : p.textMuted.withValues(alpha: 0.4);
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: widget.enabled && _hovered
                  ? p.hoverRow
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(widget.size / 2),
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: widget.iconSize, color: fg),
          ),
        ),
      ),
    );
  }
}

class _SpeedChip extends StatefulWidget {
  const _SpeedChip({
    required this.palette,
    required this.label,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String label;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_SpeedChip> createState() => _SpeedChipState();
}

class _SpeedChipState extends State<_SpeedChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: 'Playback speed',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _hovered ? p.accent.withValues(alpha: 0.22) : p.accentSoft,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              widget.label,
              style: TextStyle(
                color: p.accent,
                fontSize: 11.2,
                fontWeight: FontWeight.w700,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SeekScrubber extends StatelessWidget {
  const _SeekScrubber({
    required this.palette,
    required this.progress01,
    required this.enabled,
    required this.onSeek,
  });

  final ExteraPalette palette;
  final double progress01;
  final bool enabled;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        void seekAt(double dx) {
          if (!enabled || w <= 0) return;
          onSeek((dx / w).clamp(0.0, 1.0));
        }

        return MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => seekAt(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => seekAt(d.localPosition.dx),
            child: SizedBox(
              height: 12,
              child: Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    height: 3.5,
                    color: p.textSecondary.withValues(alpha: 0.22),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: progress01.clamp(0.0, 1.0),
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
    );
  }
}
