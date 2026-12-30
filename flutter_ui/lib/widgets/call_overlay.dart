import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/controllers/texture_registry.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'apple_emoji_atlas.dart';
import 'call_window_modal.dart';
import 'glass_surface.dart';
import 'group_call_modal.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

class ActiveCallOverlay extends StatefulWidget {
  const ActiveCallOverlay({
    super.key,
    required this.store,
  });

  final ChatStore store;

  @override
  State<ActiveCallOverlay> createState() => _ActiveCallOverlayState();
}

class _ActiveCallOverlayState extends State<ActiveCallOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  Timer? _timer;
  int _activeSeconds = 0;
  String _lastState = '';
  bool _depsReady = false;
  Offset? _floatingPipOffset;

  @override
  void didUpdateWidget(covariant ActiveCallOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreOrModalChanged);
      widget.store.addListener(_onStoreOrModalChanged);
    }
    _syncTimer();
    _syncPulseFromState();
  }

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    widget.store.addListener(_onStoreOrModalChanged);
    CallWindowModal.isOpen.addListener(_onStoreOrModalChanged);
    _syncTimer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _depsReady = true;
    _syncPulseFromState();
  }

  void _onStoreOrModalChanged() {
    if (!mounted) {
      return;
    }
    _syncTimer();
    _syncPulseFromState();
  }

  void _syncPulseFromState() {
    if (!mounted || !_depsReady) {
      return;
    }
    final enabled = !CallWindowModal.isOpen.value &&
        ExteraMotion.animationsEnabled(context) &&
        TickerMode.of(context);
    _syncPulse(widget.store.callState, enabled);
  }

  void _syncPulse(CallStateInfo call, bool enabled) {
    final shouldPulse = enabled &&
        call.active &&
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
  }

  void _syncTimer() {
    final call = widget.store.callState;
    if (call.active && call.state == 'active') {
      final fromCore = call.durationMs > 0 ? call.durationMs ~/ 1000 : 0;
      if (_lastState != 'active') {
        _activeSeconds = fromCore;
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) {
            setState(() => _activeSeconds++);
          }
        });
      } else if (fromCore > _activeSeconds) {
        _activeSeconds = fromCore;
      }
    } else {
      _timer?.cancel();
      _timer = null;
      _activeSeconds = 0;
    }
    _lastState = call.active ? call.state : '';
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreOrModalChanged);
    CallWindowModal.isOpen.removeListener(_onStoreOrModalChanged);
    _timer?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  String _statusLabel(CallStateInfo call) {
    switch (call.state) {
      case 'incoming':
        return 'Incoming call...';
      case 'calling':
        return 'Requesting...';
      case 'ringing':
        return 'Ringing...';
      case 'exchanging_keys':
        return 'Exchanging keys...';
      case 'active':
        final m = _activeSeconds ~/ 60;
        final s = _activeSeconds % 60;
        return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
      case 'busy':
        return 'Busy';
      case 'ending':
        return 'Ending...';
      default:
        return 'Connecting...';
    }
  }

  String _groupStatusLabel(GroupCallStateInfo gc) {
    final count = gc.participantsCount > 0
        ? gc.participantsCount
        : gc.participants.length;
    switch (gc.state) {
      case 'creating':
        return 'Starting...';
      case 'waiting':
      case 'joining':
        return 'Joining...';
      case 'connecting':
        return 'Connecting...';
      case 'ending':
        return 'Leaving...';
      case 'joined':
      default:
        return count == 1 ? 'Voice Chat · 1' : 'Voice Chat · $count';
    }
  }

  Future<void> _toggleScreenShare(CallStateInfo call) async {
    if (call.screenSharing) {
      widget.store.callToggleScreenShare(false);
      return;
    }
    final picked = await showScreenSourcePickerModal(context, widget.store);
    if (picked == null || !mounted) {
      return;
    }
    widget.store.callToggleScreenShare(true, sourceId: picked.id);
  }

  Widget _buildDirectCallPill(
    BuildContext context,
    CallStateInfo call,
    ExteraPalette p,
    String? fontFamily,
  ) {
    final config = widget.store.config;
    final fingerprint = call.emojiFingerprint.take(4).toList(growable: false);
    final animationsEnabled =
        ExteraMotion.animationsEnabled(context) && TickerMode.of(context);
    final ringColor = call.state == 'active'
        ? const Color(0xFF2EA44F)
        : p.accent;
    return GlassSurface(
      palette: p,
      baseColor: p.elevatedBg,
      surfaceStyle: config.glassSurfaceStyle == GlassSurfaceStyle.solid
          ? GlassSurfaceStyle.frosted
          : config.glassSurfaceStyle,
      outlineStyle: GlassOutlineStyle.glare,
      borderRadius: BorderRadius.circular(24),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showCallWindowModal(context, widget.store),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(
                    width: 46,
                    height: 46,
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        if (animationsEnabled)
                          AnimatedBuilder(
                            animation: _pulseCtrl,
                            builder: (context, _) {
                              return CustomPaint(
                                size: const Size(46, 46),
                                painter: _MiniPulseRingsPainter(
                                  progress: _pulseCtrl.value,
                                  color: ringColor,
                                  active: _pulseCtrl.isAnimating,
                                ),
                              );
                            },
                          ),
                        PeerAvatar(
                          size: 36,
                          colorIndex: call.colorIndex,
                          initials: call.initials,
                          store: widget.store,
                          peerId: call.peerId,
                          avatarCorners: config.avatarCorners,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 190),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Flexible(
                              child: Text.rich(
                                TextSpan(
                                  children: buildAppleEmojiSpans(
                                    call.peerName.isNotEmpty
                                        ? call.peerName
                                        : 'Call',
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (call.screenSharing) ...<Widget>[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2EA44F)
                                      .withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const SolarIcon(
                                  'devices',
                                  size: 11,
                                  color: Color(0xFF2EA44F),
                                ),
                              ),
                            ],
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            CallSignalBars(
                              bars: call.signalBars,
                              palette: p,
                              height: 11,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _statusLabel(call),
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (fingerprint.isNotEmpty) ...<Widget>[
            const SizedBox(width: 10),
            GestureDetector(
              onTap: () => showCallWindowModal(context, widget.store),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: p.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (var i = 0; i < fingerprint.length; i++) ...<Widget>[
                      AppleEmojiGlyph(emoji: fingerprint[i], size: 13),
                      if (i < fingerprint.length - 1) const SizedBox(width: 2),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(width: 12),
          if (call.isIncoming &&
              (call.state == 'incoming' || call.state == 'ringing')) ...<Widget>[
            _CallRoundBtn(
              color: const Color(0xFF2EA44F),
              icon: 'calls',
              tooltip: 'Answer',
              onTap: () => widget.store.callAction('answer'),
            ),
            const SizedBox(width: 8),
          ] else ...<Widget>[
            _CallRoundBtn(
              color: call.muted ? p.accent : p.searchBg,
              icon: call.muted ? 'mute' : 'mic',
              tooltip: call.muted ? 'Unmute' : 'Mute',
              iconColor: call.muted ? p.onAccent : p.textPrimary,
              onTap: () => widget.store.callAction('toggle_mute'),
            ),
            const SizedBox(width: 8),
            _CallRoundBtn(
              color:
                  call.screenSharing ? const Color(0xFF2EA44F) : p.searchBg,
              icon: 'devices',
              tooltip: call.screenSharing ? 'Stop Screen Share' : 'Share Screen',
              iconColor: call.screenSharing ? Colors.white : p.textPrimary,
              onTap: () => _toggleScreenShare(call),
            ),
            const SizedBox(width: 8),
          ],
          _CallRoundBtn(
            color: const Color(0xFFE5484D),
            iconWidget: const CallHangUpIcon(size: 16, color: Colors.white),
            tooltip: 'Hang Up',
            onTap: () => widget.store.callAction('hangup'),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupCallPill(
    BuildContext context,
    GroupCallStateInfo gc,
    ExteraPalette p,
    String? fontFamily,
  ) {
    final config = widget.store.config;
    final title = gc.title.isNotEmpty
        ? gc.title
        : (gc.peerName.isNotEmpty ? gc.peerName : 'Voice Chat');

    final bool isSpeaking =
        gc.muteState == 'active' || gc.muteState == 'push_to_talk';
    final bool isForceMuted = gc.muteState == 'force_muted';
    final bool isHandRaised = gc.muteState == 'raised_hand';

    final String muteAction;
    final String muteIcon;
    final String muteTooltip;
    final Color muteBg;
    final Color muteFg;
    if (isSpeaking) {
      muteAction = 'mute';
      muteIcon = 'mic';
      muteTooltip = 'Mute';
      muteBg = const Color(0xFF2EA44F);
      muteFg = Colors.white;
    } else if (isForceMuted) {
      muteAction = 'raise_hand';
      muteIcon = 'stop_hand';
      muteTooltip = 'Raise Hand';
      muteBg = p.accent;
      muteFg = p.onAccent;
    } else if (isHandRaised) {
      muteAction = 'mute';
      muteIcon = 'stop_hand';
      muteTooltip = 'Lower Hand';
      muteBg = p.accent;
      muteFg = p.onAccent;
    } else {
      muteAction = 'unmute';
      muteIcon = 'mute';
      muteTooltip = 'Unmute';
      muteBg = p.searchBg;
      muteFg = p.textPrimary;
    }

    return GlassSurface(
      palette: p,
      baseColor: p.elevatedBg,
      surfaceStyle: config.glassSurfaceStyle == GlassSurfaceStyle.solid
          ? GlassSurfaceStyle.frosted
          : config.glassSurfaceStyle,
      outlineStyle: GlassOutlineStyle.glare,
      borderRadius: BorderRadius.circular(24),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showGroupCallModal(context, widget.store),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2EA44F).withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const SolarIcon(
                      'group',
                      size: 19,
                      color: Color(0xFF2EA44F),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 190),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Flexible(
                              child: Text.rich(
                                TextSpan(
                                  children: buildAppleEmojiSpans(
                                    title,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (gc.screenSharing) ...<Widget>[
                              const SizedBox(width: 6),
                              const SolarIcon(
                                'devices',
                                size: 12,
                                color: Color(0xFF2EA44F),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          _groupStatusLabel(gc),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: const Color(0xFF2EA44F),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          _CallRoundBtn(
            color: muteBg,
            icon: muteIcon,
            tooltip: muteTooltip,
            iconColor: muteFg,
            onTap: () => widget.store.groupCallAction(muteAction),
          ),
          const SizedBox(width: 8),
          _CallRoundBtn(
            color: const Color(0xFFE5484D),
            iconWidget: const CallHangUpIcon(size: 16, color: Colors.white),
            tooltip: 'Leave',
            onTap: () => widget.store.groupCallAction('hangup'),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingVideoPip(
    BuildContext context,
    CallStateInfo call,
    ExteraPalette p,
    BoxConstraints bounds,
  ) {
    const pipW = 204.0;
    const pipH = 132.0;
    const margin = 16.0;
    final maxX = math.max(margin, bounds.maxWidth - pipW - margin);
    final maxY = math.max(margin, bounds.maxHeight - pipH - margin);
    final pos = Offset(
      (_floatingPipOffset?.dx ?? maxX).clamp(margin, maxX),
      (_floatingPipOffset?.dy ?? (maxY - 24)).clamp(margin, maxY),
    );

    return Positioned(
      left: pos.dx,
      top: pos.dy,
      width: pipW,
      height: pipH,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            final cur = _floatingPipOffset ?? pos;
            _floatingPipOffset = Offset(
              (cur.dx + details.delta.dx).clamp(margin, maxX),
              (cur.dy + details.delta.dy).clamp(margin, maxY),
            );
          });
        },
        onTap: () => showCallWindowModal(context, widget.store),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0D1117),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.22),
                width: 1.2,
              ),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x88000000),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ValueListenableBuilder<TextureSlot?>(
                  valueListenable:
                      TextureRegistry.instance.slotFor('frame:call:in'),
                  builder: (context, slot, _) {
                    if (slot != null && slot.textureId > 0) {
                      return FittedBox(
                        fit: BoxFit.cover,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox(
                          width: slot.width.toDouble(),
                          height: slot.height.toDouble(),
                          child: Texture(
                            textureId: slot.textureId,
                            filterQuality:
                                PerformanceController.instance.policy.isPotato
                                    ? FilterQuality.low
                                    : FilterQuality.medium,
                          ),
                        ),
                      );
                    }
                    return ValueListenableBuilder<int>(
                      valueListenable:
                          widget.store.streamFrameNotifier('call:in'),
                      builder: (context, _, __) {
                        final remoteFrame =
                            widget.store.streamFrameFor('call:in');
                        if (remoteFrame != null) {
                          return RawImage(
                            image: remoteFrame,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.medium,
                          );
                        }
                        return Center(
                          child: PeerAvatar(
                            size: 52,
                            colorIndex: call.colorIndex,
                            initials: call.initials,
                            store: widget.store,
                            peerId: call.peerId,
                            avatarCorners: widget.store.config.avatarCorners,
                          ),
                        );
                      },
                    );
                  },
                ),
                if (call.cameraSharing || call.screenSharing)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    width: 60,
                    height: 40,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF161C24),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ValueListenableBuilder<TextureSlot?>(
                        valueListenable:
                            TextureRegistry.instance.slotFor('frame:call:out'),
                        builder: (context, slot, _) {
                          if (slot != null && slot.textureId > 0) {
                            return FittedBox(
                              fit: BoxFit.cover,
                              clipBehavior: Clip.hardEdge,
                              child: SizedBox(
                                width: slot.width.toDouble(),
                                height: slot.height.toDouble(),
                                child: Texture(
                                  textureId: slot.textureId,
                                  filterQuality: PerformanceController
                                          .instance.policy.isPotato
                                      ? FilterQuality.low
                                      : FilterQuality.medium,
                                ),
                              ),
                            );
                          }
                          return ValueListenableBuilder<int>(
                            valueListenable:
                                widget.store.streamFrameNotifier('call:out'),
                            builder: (context, _, __) {
                              final outFrame =
                                  widget.store.streamFrameFor('call:out');
                              if (outFrame != null) {
                                return RawImage(
                                  image: outFrame,
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.medium,
                                );
                              }
                              return Center(
                                child: SolarIcon(
                                  call.screenSharing ? 'devices' : 'video',
                                  size: 14,
                                  color: Colors.white70,
                                ),
                              );
                            },
                          );
                        },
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

  @override
  Widget build(BuildContext context) {
    final call = widget.store.callState;
    final gc = widget.store.groupCallState;
    if (!call.active && !gc.active) {
      return const SizedBox.shrink();
    }
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final hasVideoPip = call.active &&
        (call.remoteVideoActive || call.cameraSharing || call.screenSharing);

    return Positioned.fill(
      child: ValueListenableBuilder<bool>(
        valueListenable: CallWindowModal.isOpen,
        builder: (context, modalOpen, _) {
          final showFloatingPip = hasVideoPip && !modalOpen;
          return LayoutBuilder(
            builder: (context, bounds) {
              return Stack(
                children: <Widget>[
                  Positioned(
                    top: 14,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (call.active && !modalOpen)
                            _buildDirectCallPill(context, call, p, fontFamily),
                          if (call.active && !modalOpen && gc.active)
                            const SizedBox(height: 8),
                          if (gc.active)
                            _buildGroupCallPill(context, gc, p, fontFamily),
                        ],
                      ),
                    ),
                  ),
                  if (showFloatingPip)
                    _buildFloatingVideoPip(context, call, p, bounds),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _CallRoundBtn extends StatelessWidget {
  const _CallRoundBtn({
    required this.color,
    this.icon,
    this.iconWidget,
    required this.tooltip,
    required this.onTap,
    this.iconColor = Colors.white,
  });

  final Color color;
  final String? icon;
  final Widget? iconWidget;
  final String tooltip;
  final VoidCallback onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: ExteraSpringTap(
        pressScale: 0.93,
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: iconWidget ?? SolarIcon(icon ?? 'calls', size: 16, color: iconColor),
        ),
      ),
    );
  }
}

class _MiniPulseRingsPainter extends CustomPainter {
  const _MiniPulseRingsPainter({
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
    final baseR = size.width * 0.36;
    final maxR = math.min(size.width, size.height) * 0.5;
    for (var i = 0; i < 2; i++) {
      final t = (progress + i * 0.5) % 1.0;
      final eased = Curves.easeOut.transform(t);
      final r = baseR + (maxR - baseR) * eased;
      final alpha = (1.0 - eased) * 0.42;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MiniPulseRingsPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.active != active;
  }
}
