import 'dart:async';

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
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

class _ActiveCallOverlayState extends State<ActiveCallOverlay> {
  Timer? _timer;
  int _activeSeconds = 0;
  String _lastState = '';

  @override
  void didUpdateWidget(covariant ActiveCallOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTimer();
  }

  @override
  void initState() {
    super.initState();
    _syncTimer();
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
    _timer?.cancel();
    super.dispose();
  }

  String _statusLabel(CallStateInfo call) {
    switch (call.state) {
      case 'incoming':
        return 'Incoming call…';
      case 'calling':
        return 'Requesting…';
      case 'ringing':
        return 'Ringing…';
      case 'exchanging_keys':
        return 'Exchanging keys…';
      case 'active':
        final m = _activeSeconds ~/ 60;
        final s = _activeSeconds % 60;
        return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
      case 'busy':
        return 'Busy';
      case 'ending':
        return 'Ending…';
      default:
        return 'Connecting…';
    }
  }

  String _groupStatusLabel(GroupCallStateInfo gc) {
    final count = gc.participantsCount > 0
        ? gc.participantsCount
        : gc.participants.length;
    switch (gc.state) {
      case 'creating':
        return 'Starting…';
      case 'waiting':
      case 'joining':
        return 'Joining…';
      case 'connecting':
        return 'Connecting…';
      case 'ending':
        return 'Leaving…';
      case 'joined':
      default:
        return count == 1 ? 'Voice Chat · 1' : 'Voice Chat · $count';
    }
  }

  Widget _buildDirectCallPill(
    BuildContext context,
    CallStateInfo call,
    ExteraPalette p,
    String? fontFamily,
  ) {
    final config = widget.store.config;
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
                  PeerAvatar(
                    size: 36,
                    colorIndex: call.colorIndex,
                    initials: call.initials,
                    store: widget.store,
                    peerId: call.peerId,
                    avatarCorners: config.avatarCorners,
                  ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 190),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          call.peerName.isNotEmpty ? call.peerName : 'Call',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        Text(
                          _statusLabel(call),
                          style: TextStyle(
                            color: p.accent,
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
          ],
          _CallRoundBtn(
            color: const Color(0xFFE5484D),
            icon: 'close',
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
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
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
            icon: 'close',
            tooltip: 'Leave',
            onTap: () => widget.store.groupCallAction('hangup'),
          ),
        ],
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

    return Positioned(
      top: 14,
      left: 0,
      right: 0,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (call.active)
              _buildDirectCallPill(context, call, p, fontFamily),
            if (call.active && gc.active) const SizedBox(height: 8),
            if (gc.active) _buildGroupCallPill(context, gc, p, fontFamily),
          ],
        ),
      ),
    );
  }
}

class _CallRoundBtn extends StatelessWidget {
  const _CallRoundBtn({
    required this.color,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconColor = Colors.white,
  });

  final Color color;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(icon, size: 16, color: iconColor),
          ),
        ),
      ),
    );
  }
}
