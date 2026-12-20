import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

Future<void> showCallWindowModal(BuildContext context, ChatStore store) {
  if (!store.callState.active) {
    return Future<void>.value();
  }
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => _CallWindowModal(store: store),
  );
}

class _CallWindowModal extends StatefulWidget {
  const _CallWindowModal({required this.store});

  final ChatStore store;

  @override
  State<_CallWindowModal> createState() => _CallWindowModalState();
}

class _CallWindowModalState extends State<_CallWindowModal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  Timer? _durationTimer;
  int _activeSeconds = 0;
  String _lastState = '';
  double _volume = 100.0;
  int _lastSentVolume = 100;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    final call = widget.store.callState;
    _volume = call.playbackVolume.clamp(0, 200).toDouble();
    _lastSentVolume = _volume.round();
    widget.store.addListener(_onStoreChanged);
    _syncCallState(call);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _durationTimer?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final call = widget.store.callState;
    if (!call.active) {
      _closeIfNeeded();
      return;
    }
    _syncCallState(call);
    if ((call.playbackVolume - _lastSentVolume).abs() > 1) {
      _volume = call.playbackVolume.clamp(0, 200).toDouble();
      _lastSentVolume = _volume.round();
    }
    setState(() {});
  }

  void _closeIfNeeded() {
    if (_closing || !mounted) {
      return;
    }
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        Navigator.of(context).removeRoute(route);
      }
    });
  }

  void _syncCallState(CallStateInfo call) {
    final shouldPulse = call.active &&
        (call.state == 'calling' ||
            call.state == 'ringing' ||
            call.state == 'incoming' ||
            call.state == 'exchanging_keys' ||
            call.state == 'connecting' ||
            call.state == 'active');
    if (shouldPulse) {
      if (!_pulseCtrl.isAnimating) {
        _pulseCtrl.repeat();
      }
    } else if (_pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
    }

    if (call.active && call.state == 'active') {
      final fromCore = call.durationMs > 0 ? call.durationMs ~/ 1000 : 0;
      if (_lastState != 'active') {
        _activeSeconds = fromCore;
        _durationTimer?.cancel();
        _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) {
            setState(() => _activeSeconds++);
          }
        });
      } else if (fromCore > _activeSeconds) {
        _activeSeconds = fromCore;
      }
    } else {
      _durationTimer?.cancel();
      _durationTimer = null;
      _activeSeconds = 0;
    }
    _lastState = call.active ? call.state : '';
  }

  String _formatDuration(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _statusLabel(CallStateInfo call) {
    switch (call.state) {
      case 'incoming':
        return 'Incoming call';
      case 'calling':
        return 'Calling...';
      case 'ringing':
        return 'Ringing...';
      case 'exchanging_keys':
        return 'Exchanging keys...';
      case 'active':
        return 'Connected · ${_formatDuration(_activeSeconds)}';
      case 'busy':
        return 'Busy';
      case 'ending':
        return 'Ending...';
      default:
        return 'Connecting...';
    }
  }

  String _videoPillLabel(CallStateInfo call) {
    if (call.cameraSharing && call.remoteVideoActive) {
      return 'Video Active · Camera On';
    }
    if (call.cameraSharing) {
      return 'Camera On';
    }
    return 'Video Active';
  }

  @override
  Widget build(BuildContext context) {
    final call = widget.store.callState;
    if (!call.active) {
      _closeIfNeeded();
      return const SizedBox.shrink();
    }

    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final isIncomingPending = call.isIncoming &&
        (call.state == 'incoming' || call.state == 'ringing');
    final showVideoPill =
        call.isVideo || call.remoteVideoActive || call.cameraSharing;
    final ringColor =
        call.state == 'active' ? const Color(0xFF2EA44F) : p.accent;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: GlassSurface(
          palette: p,
          baseColor: p.settingsCard,
          surfaceStyle: cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
              ? GlassSurfaceStyle.frosted
              : cfg.glassSurfaceStyle,
          outlineStyle: cfg.glassOutlineStyle,
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SolarIcon(
                          call.isVideo ? 'video' : 'calls',
                          size: 14,
                          color: p.accent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          call.isVideo ? 'Video Call' : 'Voice Call',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.0,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  _HeaderIconButton(
                    palette: p,
                    icon: 'minimize',
                    tooltip: 'Minimize',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: 146,
                height: 146,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    AnimatedBuilder(
                      animation: _pulseCtrl,
                      builder: (context, _) {
                        return CustomPaint(
                          size: const Size(146, 146),
                          painter: _CallPulsePainter(
                            progress: _pulseCtrl.value,
                            color: ringColor,
                            active: _pulseCtrl.isAnimating,
                          ),
                        );
                      },
                    ),
                    PeerAvatar(
                      size: 96,
                      colorIndex: call.colorIndex,
                      initials: call.initials,
                      store: widget.store,
                      peerId: call.peerId,
                      avatarCorners: cfg.avatarCorners,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                call.peerName.isNotEmpty ? call.peerName : 'Call',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 19.0,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _statusLabel(call),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: call.state == 'active'
                      ? const Color(0xFF2EA44F)
                      : p.accent,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (showVideoPill) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon('video', size: 14, color: p.accent),
                      const SizedBox(width: 6),
                      Text(
                        _videoPillLabel(call),
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                decoration: BoxDecoration(
                  color: p.isDark
                      ? Colors.white.withValues(alpha: 0.045)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        SolarIcon(
                          'settings_devices',
                          size: 16,
                          color: p.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Playback Volume',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.0,
                              fontWeight: FontWeight.w500,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        Text(
                          '${_volume.round()}%',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 12.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                    ExteraM3Slider(
                      palette: p,
                      value: _volume,
                      min: 0.0,
                      max: 200.0,
                      md3: cfg.md3Controls,
                      onChanged: (v) {
                        final rounded = v.round().clamp(0, 200);
                        setState(() => _volume = v.clamp(0.0, 200.0));
                        if (rounded != _lastSentVolume) {
                          _lastSentVolume = rounded;
                          widget.store.callSetVolume(rounded);
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  if (isIncomingPending) ...<Widget>[
                    _CallActionCircle(
                      palette: p,
                      fontFamily: fontFamily,
                      color: const Color(0xFF2EA44F),
                      iconColor: Colors.white,
                      icon: 'calls',
                      label: 'Answer',
                      onTap: () => widget.store.callAction('answer'),
                    ),
                    _CallActionCircle(
                      palette: p,
                      fontFamily: fontFamily,
                      color: p.searchBg,
                      iconColor: p.textPrimary,
                      icon: 'minimize',
                      label: 'Minimize',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    _CallActionCircle(
                      palette: p,
                      fontFamily: fontFamily,
                      color: const Color(0xFFE5484D),
                      iconColor: Colors.white,
                      icon: 'close',
                      label: 'Decline',
                      onTap: () => widget.store.callAction('hangup'),
                    ),
                  ] else ...<Widget>[
                    _CallActionCircle(
                      palette: p,
                      fontFamily: fontFamily,
                      color: call.muted ? p.accent : p.searchBg,
                      iconColor: call.muted ? p.onAccent : p.textPrimary,
                      icon: call.muted ? 'mute' : 'mic',
                      label: call.muted ? 'Unmute' : 'Mute',
                      onTap: () => widget.store.callAction('toggle_mute'),
                    ),
                    _CallActionCircle(
                      palette: p,
                      fontFamily: fontFamily,
                      color: call.cameraSharing ? p.accent : p.searchBg,
                      iconColor:
                          call.cameraSharing ? p.onAccent : p.textPrimary,
                      icon: 'video',
                      label: call.cameraSharing ? 'Camera On' : 'Camera',
                      onTap: () =>
                          widget.store.callToggleCamera(!call.cameraSharing),
                    ),
                    _CallActionCircle(
                      palette: p,
                      fontFamily: fontFamily,
                      color: p.searchBg,
                      iconColor: p.textPrimary,
                      icon: 'minimize',
                      label: 'Minimize',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    _CallActionCircle(
                      palette: p,
                      fontFamily: fontFamily,
                      color: const Color(0xFFE5484D),
                      iconColor: Colors.white,
                      icon: 'close',
                      label: 'Hang Up',
                      onTap: () => widget.store.callAction('hangup'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallPulsePainter extends CustomPainter {
  const _CallPulsePainter({
    required this.progress,
    required this.color,
    required this.active,
  });

  final double progress;
  final Color color;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    if (!active) {
      return;
    }
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final baseR = 48.0;
    final maxR = math.min(size.width, size.height) * 0.5;

    for (var i = 0; i < 2; i++) {
      final t = (progress + i * 0.5) % 1.0;
      final eased = Curves.easeOut.transform(t);
      final r = baseR + (maxR - baseR) * eased;
      final alpha = (1.0 - eased) * 0.34;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = color.withValues(alpha: alpha * 0.32)
          ..style = PaintingStyle.fill,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CallPulsePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.active != active;
  }
}

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _hovered
                  ? p.hoverRow
                  : (p.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.05)),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: 17, color: p.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _CallActionCircle extends StatefulWidget {
  const _CallActionCircle({
    required this.palette,
    required this.fontFamily,
    required this.color,
    required this.iconColor,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final Color color;
  final Color iconColor;
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_CallActionCircle> createState() => _CallActionCircleState();
}

class _CallActionCircleState extends State<_CallActionCircle> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered
        ? (Color.lerp(widget.color, Colors.white, 0.10) ?? widget.color)
        : widget.color;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: SizedBox(
          width: 72,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AnimatedScale(
                scale: _pressed ? 0.93 : 1.0,
                duration: const Duration(milliseconds: 90),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: bg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon(
                    widget.icon,
                    size: 21,
                    color: widget.iconColor,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: widget.palette.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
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
