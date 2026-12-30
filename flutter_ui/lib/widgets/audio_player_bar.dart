import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'bubbles/bubble_media.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

enum _AudioRepeatMode { off, all, one }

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
  final math.Random _rng = math.Random();
  String _dismissedTrackKey = '';
  bool _wasPlayingOnTrack = false;
  String _lastAutoAdvanceKey = '';
  _AudioRepeatMode _repeatMode = _AudioRepeatMode.off;
  bool _shuffle = false;
  double _volume = 1.0;
  double _lastNonZeroVolume = 1.0;
  bool _muted = false;
  bool _volumeTouched = false;
  StreamSubscription<dynamic>? _playerStateSub;
  Timer? _volumeThrottleTimer;
  int _lastVolumeSendMs = 0;

  @override
  void initState() {
    super.initState();
    final initialVol = widget.store.latestSongVolume;
    if (initialVol != null) {
      _volume = initialVol;
      _muted = initialVol <= 0.01;
      if (!_muted) {
        _lastNonZeroVolume = initialVol;
      }
    }
    _bindPlayerStateStream();
  }

  @override
  void didUpdateWidget(covariant AudioPlayerBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      if (!_volumeTouched) {
        final initialVol = widget.store.latestSongVolume;
        if (initialVol != null) {
          _applySyncedVolume(initialVol);
        }
      }
      _bindPlayerStateStream();
    }
  }

  void _applySyncedVolume(double rawVol) {
    final vol = rawVol.clamp(0.0, 1.0);
    final muted = vol <= 0.01;
    if ((_volume - vol).abs() > 0.001 || _muted != muted) {
      _volume = vol;
      _muted = muted;
      if (!muted) {
        _lastNonZeroVolume = vol;
      }
    }
  }

  void _bindPlayerStateStream() {
    _playerStateSub?.cancel();
    _playerStateSub = null;
    if (_volumeTouched) {
      return;
    }
    _playerStateSub = widget.store.bridge.jsonStream.listen((event) {
      if (!mounted || _volumeTouched || event.kind != 'player_state') {
        return;
      }
      final rawVol = event.payload['songVolume'];
      if (rawVol is! num || !rawVol.isFinite) {
        return;
      }
      final vol = rawVol.toDouble().clamp(0.0, 1.0);
      final muted = vol <= 0.01;
      if ((_volume - vol).abs() > 0.001 || _muted != muted) {
        setState(() => _applySyncedVolume(vol));
      }
    });
  }

  void _markVolumeTouched() {
    if (!_volumeTouched) {
      _volumeTouched = true;
      _playerStateSub?.cancel();
      _playerStateSub = null;
    }
  }

  @override
  void dispose() {
    _playerStateSub?.cancel();
    _volumeThrottleTimer?.cancel();
    super.dispose();
  }

  void _sendAudioVolume({bool immediate = false}) {
    final vol = _volume.clamp(0.0, 1.0);
    final muted = _muted || vol <= 0.01;
    void dispatch() {
      _lastVolumeSendMs = DateTime.now().millisecondsSinceEpoch;
      widget.store.bridge.messageExtraAction(<String, dynamic>{
        'action': 'audio_player_volume',
        'volume': vol,
        'muted': muted,
      });
    }

    _volumeThrottleTimer?.cancel();
    if (immediate) {
      dispatch();
      return;
    }
    final elapsed = DateTime.now().millisecondsSinceEpoch - _lastVolumeSendMs;
    if (elapsed >= 40) {
      dispatch();
    } else {
      _volumeThrottleTimer = Timer(Duration(milliseconds: 40 - elapsed), () {
        if (mounted) {
          dispatch();
        }
      });
    }
  }

  String _trackKey(AudioPlayerState st) =>
      '${st.peerId}:${st.msgId}:${st.docId}';

  double _nextSpeed(double current) {
    if (current < 0.75) return 1.0;
    if (current < 1.25) return 1.5;
    if (current < 1.75) return 2.0;
    return 0.5;
  }

  String _speedLabel(double speed) {
    if ((speed - 0.5).abs() < 0.1) return '0.5x';
    if ((speed - 1.5).abs() < 0.1) return '1.5x';
    if ((speed - 2.0).abs() < 0.1) return '2x';
    return '1x';
  }

  void _cycleRepeatMode() {
    setState(() {
      _repeatMode = switch (_repeatMode) {
        _AudioRepeatMode.off => _AudioRepeatMode.all,
        _AudioRepeatMode.all => _AudioRepeatMode.one,
        _AudioRepeatMode.one => _AudioRepeatMode.off,
      };
    });
  }

  String _repeatTooltip() => switch (_repeatMode) {
        _AudioRepeatMode.off => 'Repeat off',
        _AudioRepeatMode.all => 'Repeat all',
        _AudioRepeatMode.one => 'Repeat one',
      };

  void _stepTrack(int delta, AudioPlayerState st) {
    final playlist = widget.store.audioPlaylistMessages;
    if (_shuffle && playlist.length > 1) {
      final activeIdx = widget.store.activeAudioPlaylistIndex;
      var pick = _rng.nextInt(playlist.length - 1);
      if (pick >= activeIdx && activeIdx >= 0) pick += 1;
      widget.store.playAudioFromPlaylist(playlist[pick]);
      return;
    }
    if ((delta > 0 && st.canNext) || (delta < 0 && st.canPrev)) {
      widget.store.playerNextPrev(delta);
      return;
    }
    if (_repeatMode == _AudioRepeatMode.all && playlist.isNotEmpty) {
      widget.store.playAudioFromPlaylist(
        delta > 0 ? playlist.first : playlist.last,
      );
    }
  }

  Future<void> _openQueuePopover(BuildContext anchorContext) async {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    final box = anchorContext.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(anchorContext).context.findRenderObject() as RenderBox?;
    if (box == null || overlayBox == null) {
      return;
    }

    const popoverWidth = 316.0;
    const popoverMaxHeight = 320.0;
    final bottomRight = box.localToGlobal(
      Offset(box.size.width, box.size.height + 8),
      ancestor: overlayBox,
    );
    final maxLeft =
        (overlayBox.size.width - popoverWidth - 12.0).clamp(12.0, double.infinity);
    final left = (bottomRight.dx - popoverWidth).clamp(12.0, maxLeft);
    final maxTop =
        (overlayBox.size.height - popoverMaxHeight - 12.0).clamp(12.0, double.infinity);
    final top = bottomRight.dy.clamp(12.0, maxTop);
    final enabledMotion = ExteraMotion.animationsEnabled(anchorContext);

    await showExteraDialog<void>(
      context: anchorContext,
      barrierDismissible: true,
      barrierLabel: 'Close audio playlist queue',
      barrierColor: Colors.transparent,
      transitionDuration: enabledMotion
          ? ExteraSprings.snappyDuration
          : Duration.zero,
      reverseTransitionDuration: enabledMotion
          ? ExteraSprings.dismissDuration
          : Duration.zero,
      transitionBuilder: (_, animation, __, child) {
        final Widget card;
        if (!enabledMotion) {
          card = child;
        } else {
          final isClosing = animation.status == AnimationStatus.reverse;
          final curved = CurvedAnimation(
            parent: animation,
            curve: isClosing ? Curves.easeIn : ExteraSprings.snappy,
          );
          card = FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: isClosing ? Curves.easeIn : Curves.easeOutCubic,
            ),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
              alignment: Alignment.topRight,
              child: child,
            ),
          );
        }
        return Stack(
          children: <Widget>[
            Positioned(
              left: left,
              top: top,
              width: popoverWidth,
              child: card,
            ),
          ],
        );
      },
      builder: (dialogCtx) {
        return Material(
          type: MaterialType.transparency,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: popoverMaxHeight),
            child: GlassSurface(
                    palette: p,
                    baseColor: p.elevatedBg,
                    surfaceStyle: surfaceStyle,
                    outlineStyle: outlineStyle,
                    borderRadius: BorderRadius.circular(18),
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                    shadows: <BoxShadow>[
                      BoxShadow(
                        color: p.isDark
                            ? const Color(0x48000000)
                            : const Color(0x20000000),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                    child: ListenableBuilder(
                      listenable: Listenable.merge(<Listenable>[
                        widget.store,
                        widget.store.audioPlayerStateNotifier,
                      ]),
                      builder: (context, _) {
                        final playlist = widget.store.audioPlaylistMessages;
                        final activeIdx = widget.store.activeAudioPlaylistIndex;
                        final curState =
                            widget.store.audioPlayerStateNotifier.value;
                        final isPlaying = curState.playing && !curState.paused;

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Row(
                                children: <Widget>[
                                  SolarIcon(
                                    'voice',
                                    size: 15,
                                    color: p.accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Playlist Queue (${playlist.length})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 13.0,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                  _BarIconButton(
                                    palette: p,
                                    icon: 'close',
                                    tooltip: 'Close',
                                    enabled: true,
                                    size: 24,
                                    iconSize: 13,
                                    onTap: () => Navigator.of(dialogCtx).pop(),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (playlist.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 20,
                                ),
                                child: Text(
                                  'No audio tracks in this chat',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12.2,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              )
                            else
                              Flexible(
                                child: ListView.builder(
                                  shrinkWrap: true,
                                  padding: EdgeInsets.zero,
                                  itemCount: playlist.length,
                                  itemBuilder: (context, index) {
                                    final item = playlist[index];
                                    final selected = index == activeIdx;
                                    return _AudioQueueRow(
                                      palette: p,
                                      fontFamily: fontFamily,
                                      message: item,
                                      selected: selected,
                                      isPlaying: selected && isPlaying,
                                      onTap: () => widget.store
                                          .playAudioFromPlaylist(item),
                                    );
                                  },
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.store,
        widget.store.audioPlayerStateNotifier,
      ]),
      builder: (context, _) {
        final st = widget.store.audioPlayerStateNotifier.value;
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

        if (_repeatMode == _AudioRepeatMode.one &&
            st.durationMs > 0 &&
            st.positionMs >= st.durationMs - 250 &&
            _lastAutoAdvanceKey != '$key:${st.durationMs}') {
          _lastAutoAdvanceKey = '$key:${st.durationMs}';
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && st.peerId != 0 && st.msgId != 0) {
              widget.store.bridge.voiceSeek(st.peerId, st.msgId, 0.0);
              if (st.paused || !st.playing) {
                widget.store.bridge.voicePlayPause(st.peerId, st.msgId);
              }
            }
          });
        } else if (st.durationMs > 0 && st.positionMs < st.durationMs - 1500) {
          _lastAutoAdvanceKey = '';
        }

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

        final playlist = widget.store.audioPlaylistMessages;
        final canSeek = st.peerId != 0 && st.msgId != 0 && durMs > 0;
        final canJump = st.peerId != 0 && st.msgId != 0;
        final canPrevEffective =
            st.canPrev || (_repeatMode == _AudioRepeatMode.all && playlist.isNotEmpty) || (_shuffle && playlist.length > 1);
        final canNextEffective =
            st.canNext || (_repeatMode == _AudioRepeatMode.all && playlist.isNotEmpty) || (_shuffle && playlist.length > 1);

        return SelectionContainer.disabled(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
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
                            enabled: canPrevEffective,
                            size: 28,
                            iconSize: 15,
                            onTap: canPrevEffective
                                ? () => _stepTrack(-1, st)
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
                            enabled: canNextEffective,
                            size: 28,
                            iconSize: 15,
                            onTap: canNextEffective
                                ? () => _stepTrack(1, st)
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
                          const SizedBox(width: 6),
                          _ToggleChipIcon(
                            palette: p,
                            icon: 'filter_party',
                            tooltip: _shuffle ? 'Shuffle on' : 'Shuffle off',
                            active: _shuffle,
                            onTap: () => setState(() => _shuffle = !_shuffle),
                          ),
                          const SizedBox(width: 2),
                          _RepeatButton(
                            palette: p,
                            fontFamily: fontFamily,
                            mode: _repeatMode,
                            tooltip: _repeatTooltip(),
                            onTap: _cycleRepeatMode,
                          ),
                          const SizedBox(width: 2),
                          _BarIconButton(
                            palette: p,
                            icon: _muted || _volume <= 0.01 ? 'mute' : 'unmute',
                            tooltip: _muted || _volume <= 0.01
                                ? 'Unmute'
                                : 'Mute',
                            enabled: true,
                            size: 26,
                            iconSize: 14,
                            onTap: () {
                              _markVolumeTouched();
                              setState(() {
                                if (_muted || _volume <= 0.01) {
                                  _muted = false;
                                  _volume = _lastNonZeroVolume > 0.05
                                      ? _lastNonZeroVolume
                                      : 0.7;
                                } else {
                                  _lastNonZeroVolume = _volume;
                                  _muted = true;
                                }
                              });
                              _sendAudioVolume(immediate: true);
                            },
                          ),
                          SizedBox(
                            width: 56,
                            child: ExteraM3Slider(
                              palette: p,
                              value: _muted ? 0.0 : _volume,
                              min: 0.0,
                              max: 1.0,
                              onChanged: (v) {
                                _markVolumeTouched();
                                setState(() {
                                  _volume = v.clamp(0.0, 1.0);
                                  if (_volume > 0.01) {
                                    _muted = false;
                                    _lastNonZeroVolume = _volume;
                                  } else {
                                    _muted = true;
                                  }
                                });
                                _sendAudioVolume();
                              },
                            ),
                          ),
                          const SizedBox(width: 4),
                          Builder(
                            builder: (btnCtx) => _BarIconButton(
                              palette: p,
                              icon: 'menu',
                              tooltip: 'Playlist queue',
                              enabled: playlist.isNotEmpty,
                              size: 28,
                              iconSize: 15,
                              onTap: () => _openQueuePopover(btnCtx),
                            ),
                          ),
                          const SizedBox(width: 4),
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

class _AudioQueueRow extends StatefulWidget {
  const _AudioQueueRow({
    required this.palette,
    required this.fontFamily,
    required this.message,
    required this.selected,
    required this.isPlaying,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final ChatMessage message;
  final bool selected;
  final bool isPlaying;
  final VoidCallback onTap;

  @override
  State<_AudioQueueRow> createState() => _AudioQueueRowState();
}

class _AudioQueueRowState extends State<_AudioQueueRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final msg = widget.message;
    final trackTitle = msg.audioTitle.trim().isNotEmpty
        ? msg.audioTitle.trim()
        : (msg.mediaType == 'voice'
            ? 'Voice message'
            : (msg.fileName.trim().isNotEmpty
                ? msg.fileName.trim()
                : 'Audio track'));
    final senderOrPerformer = msg.audioPerformer.trim().isNotEmpty
        ? msg.audioPerformer.trim()
        : (msg.fromName.trim().isNotEmpty ? msg.fromName.trim() : '');
    final durationLabel =
        msg.durationMs > 0 ? formatMediaDurationMs(msg.durationMs) : '';

    return ExteraSpringTap(
      pressScale: 0.985,
      onTap: widget.onTap,
      onHoverChanged: (h) => setState(() => _hovered = h),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        margin: const EdgeInsets.symmetric(vertical: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: widget.selected
              ? p.accentSoft
              : (_hovered ? p.hoverRow : Colors.transparent),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: widget.selected ? p.accent : p.searchBg,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: SolarIcon(
                widget.isPlaying ? 'pause' : 'play',
                size: 12,
                color: widget.selected ? p.onAccent : p.textSecondary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    trackTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: widget.selected ? p.accent : p.textPrimary,
                      fontSize: 12.4,
                      fontWeight:
                          widget.selected ? FontWeight.w600 : FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  if (senderOrPerformer.isNotEmpty)
                    Text(
                      senderOrPerformer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.0,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                ],
              ),
            ),
            if (durationLabel.isNotEmpty) ...<Widget>[
              const SizedBox(width: 6),
              Text(
                durationLabel,
                style: TextStyle(
                  color: widget.selected ? p.accent : p.textMuted,
                  fontSize: 11.0,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ],
        ),
      ),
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

class _ToggleChipIcon extends StatefulWidget {
  const _ToggleChipIcon({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_ToggleChipIcon> createState() => _ToggleChipIconState();
}

class _ToggleChipIconState extends State<_ToggleChipIcon> {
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
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: widget.active
                  ? p.accentSoft
                  : (_hovered ? p.hoverRow : Colors.transparent),
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 13.5,
              color: widget.active
                  ? p.accent
                  : (_hovered ? p.textPrimary : p.textSecondary),
            ),
          ),
        ),
      ),
    );
  }
}

class _RepeatButton extends StatefulWidget {
  const _RepeatButton({
    required this.palette,
    required this.fontFamily,
    required this.mode,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final _AudioRepeatMode mode;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_RepeatButton> createState() => _RepeatButtonState();
}

class _RepeatButtonState extends State<_RepeatButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final active = widget.mode != _AudioRepeatMode.off;
    final fg = active
        ? p.accent
        : (_hovered ? p.textPrimary : p.textSecondary);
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
            duration: const Duration(milliseconds: 110),
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: active
                  ? p.accentSoft
                  : (_hovered ? p.hoverRow : Colors.transparent),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                SolarIcon('history', size: 13.5, color: fg),
                if (widget.mode == _AudioRepeatMode.one)
                  Positioned(
                    right: 3,
                    bottom: 2,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: p.accent,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '1',
                        style: TextStyle(
                          color: p.onAccent,
                          fontSize: 7.5,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                          fontFamily: widget.fontFamily,
                        ),
                      ),
                    ),
                  ),
              ],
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
