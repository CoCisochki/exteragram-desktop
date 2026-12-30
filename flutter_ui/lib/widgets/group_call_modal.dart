import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/native_bridge.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/controllers/texture_registry.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'apple_emoji_atlas.dart';
import 'call_window_modal.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

part 'group_call_parts/group_call_grid.dart';
part 'group_call_parts/group_call_controls.dart';
part 'group_call_parts/group_call_sheets.dart';

Future<void> showGroupCallModal(BuildContext context, ChatStore store) {
  if (!store.groupCallState.active) {
    return Future<void>.value();
  }
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => _GroupCallModal(store: store),
  );
}

class _GroupCallModal extends StatefulWidget {
  const _GroupCallModal({required this.store});

  final ChatStore store;

  @override
  State<_GroupCallModal> createState() => _GroupCallModalState();
}

class _GroupCallModalState extends State<_GroupCallModal>
    with TickerProviderStateMixin {
  late final AnimationController _recordPulseCtrl;
  late final AnimationController _speakingPulseCtrl;
  StreamSubscription<BridgeJsonEvent>? _bridgeEventSub;
  Timer? _recordTicker;
  bool _closing = false;
  bool _showFingerprintInfo = false;
  bool _showOptions = false;
  bool _awaitingInviteCopy = false;
  bool _muteNewParticipants = false;
  bool _previousJoinMuted = false;
  bool _pendingJoinMuted = false;
  bool _canChangeJoinMuted = true;
  int _lastGroupPeerId = 0;
  int _selectedJoinAsPeerId = 0;
  int _expandedPeerId = 0;
  bool _depsReady = false;

  void _setState(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _recordPulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _speakingPulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _lastGroupPeerId = widget.store.groupCallState.peerId;
    _selectedJoinAsPeerId = widget.store.session.selfId;
    _bridgeEventSub = widget.store.bridge.jsonStream.listen(_onBridgeEvent);
    widget.store.loadMediaDevices();
    widget.store.addListener(_onStoreChanged);
    widget.store.groupCallInviteNotifier.addListener(_onInviteLinkReady);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _depsReady = true;
    _syncRecordingTicker(widget.store.groupCallState.isRecording);
    _syncSpeakingPulse(widget.store.groupCallState);
  }

  @override
  void dispose() {
    _bridgeEventSub?.cancel();
    _bridgeEventSub = null;
    _recordTicker?.cancel();
    _recordTicker = null;
    widget.store.groupCallInviteNotifier.removeListener(_onInviteLinkReady);
    widget.store.removeListener(_onStoreChanged);
    _speakingPulseCtrl.dispose();
    _recordPulseCtrl.dispose();
    super.dispose();
  }

  void _onBridgeEvent(BridgeJsonEvent event) {
    if (!mounted) {
      return;
    }
    if (event.kind == 'group_call_state') {
      final active = event.payload['active'] as bool? ?? false;
      final peerId = parseUint64Id(event.payload['peerId']);
      final nextJoinMuted = event.payload['joinMuted'];
      final nextCanChange = event.payload['canChangeJoinMuted'];
      var changed = false;
      if (!active) {
        if (_pendingJoinMuted) {
          _pendingJoinMuted = false;
          changed = true;
        }
      } else if (peerId != 0 &&
          _lastGroupPeerId != 0 &&
          peerId != _lastGroupPeerId) {
        _lastGroupPeerId = peerId;
        _muteNewParticipants = nextJoinMuted is bool ? nextJoinMuted : false;
        _previousJoinMuted = _muteNewParticipants;
        _pendingJoinMuted = false;
        _canChangeJoinMuted = nextCanChange is bool ? nextCanChange : true;
        changed = true;
      } else {
        if (peerId != 0) {
          _lastGroupPeerId = peerId;
        }
        if (!_pendingJoinMuted &&
            nextJoinMuted is bool &&
            nextJoinMuted != _muteNewParticipants) {
          _muteNewParticipants = nextJoinMuted;
          changed = true;
        }
        if (nextCanChange is bool && nextCanChange != _canChangeJoinMuted) {
          _canChangeJoinMuted = nextCanChange;
          changed = true;
        }
      }
      if (changed) {
        setState(() {});
      }
      return;
    }
    if (event.kind == 'wave4_action_result' &&
        event.payload['action'] == 'set_join_muted') {
      final ok = event.payload['ok'] as bool? ?? false;
      final err = event.payload['error'] as String? ?? '';
      final serverVal = event.payload['joinMuted'];
      setState(() {
        _pendingJoinMuted = false;
        if (ok) {
          if (serverVal is bool) {
            _muteNewParticipants = serverVal;
          }
        } else {
          _muteNewParticipants =
              serverVal is bool ? serverVal : _previousJoinMuted;
        }
      });
      if (!ok && err.isEmpty) {
        widget.store.showToast('Failed to update mute-new setting');
      }
    }
  }

  void _syncRecordingTicker(bool recording) {
    final animationsEnabled = mounted && _depsReady
        ? (ExteraMotion.animationsEnabled(context) && TickerMode.of(context))
        : false;
    if (recording) {
      if (animationsEnabled) {
        if (!_recordPulseCtrl.isAnimating) {
          _recordPulseCtrl.repeat(reverse: true);
        }
      } else if (_recordPulseCtrl.isAnimating) {
        _recordPulseCtrl.stop();
        _recordPulseCtrl.value = 0.0;
      }
      _recordTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() {});
        }
      });
    } else {
      if (_recordPulseCtrl.isAnimating) {
        _recordPulseCtrl.stop();
        _recordPulseCtrl.value = 0.0;
      }
      _recordTicker?.cancel();
      _recordTicker = null;
    }
  }

  void _syncSpeakingPulse(GroupCallStateInfo gc) {
    final animationsEnabled = mounted && _depsReady
        ? (ExteraMotion.animationsEnabled(context) && TickerMode.of(context))
        : false;
    final anySpeaking =
        gc.participants.any((part) => part.speaking && !part.mutedByMe);
    if (animationsEnabled && anySpeaking) {
      if (!_speakingPulseCtrl.isAnimating) {
        _speakingPulseCtrl.repeat();
      }
    } else if (_speakingPulseCtrl.isAnimating) {
      _speakingPulseCtrl.stop();
      _speakingPulseCtrl.value = 0.0;
    }
  }

  void _onInviteLinkReady() {
    if (!mounted || !_awaitingInviteCopy) {
      return;
    }
    final link = widget.store.groupCallInviteNotifier.value.trim();
    if (link.isEmpty) {
      return;
    }
    _awaitingInviteCopy = false;
    Clipboard.setData(ClipboardData(text: link));
    widget.store.showToast('Invite link copied');
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    if (!widget.store.groupCallState.active) {
      _closeIfNeeded();
      return;
    }
    _syncRecordingTicker(widget.store.groupCallState.isRecording);
    _syncSpeakingPulse(widget.store.groupCallState);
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

  String _stateSubtitle(GroupCallStateInfo gc) {
    final count = gc.participantsCount > 0
        ? gc.participantsCount
        : gc.participants.length;
    final countText =
        count == 1 ? '1 participant' : '${formatGroupedInt(count)} participants';
    switch (gc.state) {
      case 'creating':
        return 'Starting voice chat...';
      case 'waiting':
      case 'joining':
        return 'Joining · $countText';
      case 'connecting':
        return 'Connecting · $countText';
      case 'ending':
        return 'Leaving...';
      case 'joined':
      default:
        return 'Live · $countText';
    }
  }

  String _effectiveRole(GroupCallParticipantItem p) {
    switch (p.role) {
      case 'speaking':
      case 'speaker':
      case 'raised_hand':
      case 'listener':
        return p.role;
      default:
        if (p.speaking) {
          return 'speaking';
        }
        if (p.raisedHand) {
          return 'raised_hand';
        }
        if (!p.muted) {
          return 'speaker';
        }
        return 'listener';
    }
  }

  List<Widget> _buildGroupedParticipantItems(
    GroupCallStateInfo gc,
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
  ) {
    final speaking = <GroupCallParticipantItem>[];
    final speakers = <GroupCallParticipantItem>[];
    final raisedHand = <GroupCallParticipantItem>[];
    final listeners = <GroupCallParticipantItem>[];

    for (final part in gc.participants) {
      switch (_effectiveRole(part)) {
        case 'speaking':
          speaking.add(part);
        case 'speaker':
          speakers.add(part);
        case 'raised_hand':
          raisedHand.add(part);
        case 'listener':
        default:
          listeners.add(part);
      }
    }

    final sections = <({String label, List<GroupCallParticipantItem> items})>[
      if (speaking.isNotEmpty) (label: 'Speaking', items: speaking),
      if (speakers.isNotEmpty) (label: 'Speakers', items: speakers),
      if (raisedHand.isNotEmpty) (label: 'Raised Hand', items: raisedHand),
      if (listeners.isNotEmpty) (label: 'Listeners', items: listeners),
    ];

    final widgets = <Widget>[];
    for (final section in sections) {
      widgets.add(
        _ParticipantSectionHeader(
          label: section.label,
          count: section.items.length,
          palette: p,
          fontFamily: fontFamily,
        ),
      );
      widgets.add(
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 66,
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          children: section.items.map((part) {
            final role = _effectiveRole(part);
            final isSpeaker = role == 'speaking' || role == 'speaker';
            return _ParticipantRow(
              participant: part,
              role: role,
              isSpeaker: isSpeaker,
              expanded: _expandedPeerId != 0 && _expandedPeerId == part.peerId,
              store: widget.store,
              palette: p,
              md3Controls: cfg.md3Controls,
              avatarCorners: cfg.avatarCorners,
              fontFamily: fontFamily,
              canManage: gc.canManage,
              pulseAnimation: _speakingPulseCtrl,
              onToggleExpand: () {
                setState(() {
                  _expandedPeerId =
                      _expandedPeerId == part.peerId ? 0 : part.peerId;
                });
              },
              onAllowSpeak: () {
                widget.store.groupCallAction(
                  'allow_speak',
                  extra: <String, dynamic>{'peerId': '${part.peerId}'},
                );
              },
              onToggleMute: () {
                widget.store.groupCallAction(
                  'mute_participant',
                  extra: <String, dynamic>{
                    'peerId': '${part.peerId}',
                    'mute': !part.muted,
                  },
                );
              },
              onToggleLocalMute: () {
                widget.store.groupCallAction(
                  'mute_local',
                  extra: <String, dynamic>{
                    'peerId': '${part.peerId}',
                    'mute': !part.mutedByMe,
                  },
                );
              },
              onVolumeChanged: (vol) {
                widget.store.groupCallAction(
                  'set_participant_volume',
                  extra: <String, dynamic>{
                    'peerId': '${part.peerId}',
                    'volume': vol,
                  },
                );
              },
              onKick: () => _confirmKick(part),
            );
          }).toList(growable: false),
        ),
      );
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final gc = widget.store.groupCallState;
    if (!gc.active) {
      _closeIfNeeded();
      return const SizedBox.shrink();
    }

    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final title = gc.title.isNotEmpty
        ? gc.title
        : (gc.peerName.isNotEmpty ? gc.peerName : 'Voice Chat');
    final micSpec = _groupCallMicSpec(gc, p);
    final dividerColor = p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72);
    final hasVideoGrid = gc.activeVideoEndpoints.isNotEmpty;

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: title,
      width: hasVideoGrid ? 660 : 470,
      maxHeight: 690,
      fontFamily: fontFamily,
      headerActions: <Widget>[
        if (gc.emojiFingerprint.isNotEmpty)
          CallFingerprintPill(
            emojis: gc.emojiFingerprint,
            palette: p,
            expanded: _showFingerprintInfo,
            onTap: () =>
                setState(() => _showFingerprintInfo = !_showFingerprintInfo),
          ),
        _HeaderGlassPillBtn(
          palette: p,
          config: cfg,
          icon: 'settings_sounds',
          tooltip: 'Audio & Call Options',
          onTap: () {
            if (!_showOptions) {
              widget.store.loadMediaDevices();
            }
            setState(() => _showOptions = !_showOptions);
          },
        ),
        _HeaderGlassPillBtn(
          palette: p,
          config: cfg,
          icon: 'link',
          tooltip: 'Copy Invite Link',
          onTap: () => _copyInviteLink(gc),
        ),
        if (gc.canManage)
          _HeaderGlassPillBtn(
            palette: p,
            config: cfg,
            icon: 'edit',
            tooltip: 'Edit Title',
            onTap: () => _editTitle(gc),
          ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Row(
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: gc.state == 'joined'
                        ? const Color(0xFF2EA44F)
                        : p.accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _stateSubtitle(gc),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.8,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                if (gc.isRecording) ...<Widget>[
                  _RecordingBadgePill(
                    pulse: _recordPulseCtrl,
                    startDateSec: gc.recordStartDate,
                    fontFamily: fontFamily,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  fit: FlexFit.loose,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (gc.screenSharing) ...<Widget>[
                          _StatusBadgePill(
                            icon: 'devices',
                            label: 'Sharing Screen',
                            color: const Color(0xFF2EA44F),
                            fontFamily: fontFamily,
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (gc.cameraSharing) ...<Widget>[
                          _StatusBadgePill(
                            icon: 'video',
                            label: 'Camera On',
                            color: p.accent,
                            fontFamily: fontFamily,
                          ),
                          const SizedBox(width: 6),
                        ],
                        _NoiseSuppressionChip(
                          enabled: gc.noiseSuppression,
                          palette: p,
                          fontFamily: fontFamily,
                          onTap: () {
                            widget.store.groupCallAction(
                              'set_noise_suppression',
                              extra: <String, dynamic>{
                                'enabled': !gc.noiseSuppression,
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_showOptions)
            _GroupCallOptionsCard(
              store: widget.store,
              groupCall: gc,
              palette: p,
              config: cfg,
              fontFamily: fontFamily,
              joinAsLabel: _joinAsLabel(),
              muteNewParticipants: _muteNewParticipants,
              canChangeJoinMuted: _canChangeJoinMuted,
              deviceLabel: _deviceLabel,
              onPickDevice: (anchorCtx,
                      {required kind,
                      required devices,
                      required selectedId}) =>
                  _pickMediaDevice(
                anchorCtx,
                kind: kind,
                devices: devices,
                selectedId: selectedId,
                p: p,
                cfg: cfg,
                fontFamily: fontFamily,
              ),
              onPickJoinAs: (anchorCtx) => _pickJoinAs(
                anchorCtx,
                p: p,
                cfg: cfg,
                fontFamily: fontFamily,
              ),
              onJoinMutedChanged: _setJoinMuted,
            ),
          if (_showFingerprintInfo && gc.emojiFingerprint.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: CallFingerprintBanner(
                emojis: gc.emojiFingerprint,
                palette: p,
                fontFamily: fontFamily,
                description:
                    'Conference encryption key fingerprint. Verify these four emoji with other participants.',
              ),
            ),
          if (hasVideoGrid)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: _VideoEndpointsGrid(
                store: widget.store,
                groupPeerId: gc.peerId,
                endpoints: gc.activeVideoEndpoints,
                participants: gc.participants,
                fontFamily: fontFamily,
              ),
            ),
          Flexible(
            child: gc.participants.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SolarIcon('group', size: 34, color: p.textMuted),
                          const SizedBox(height: 10),
                          Text(
                            'No participants loaded yet',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.5,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 6),
                    children: _buildGroupedParticipantItems(
                      gc,
                      p,
                      cfg,
                      fontFamily,
                    ),
                  ),
          ),
          ColoredBox(
            color: dividerColor,
            child: const SizedBox(width: double.infinity, height: 0.75),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    _GroupControlButton(
                      palette: p,
                      fontFamily: fontFamily,
                      size: 46,
                      iconSize: 19,
                      color: gc.cameraSharing ? p.accent : p.searchBg,
                      iconColor: gc.cameraSharing ? p.onAccent : p.textPrimary,
                      icon: 'video',
                      label: gc.cameraSharing ? 'Camera On' : 'Camera',
                      onTap: () => widget.store.groupCallAction('toggle_camera'),
                    ),
                    _GroupControlButton(
                      palette: p,
                      fontFamily: fontFamily,
                      size: 46,
                      iconSize: 19,
                      color: gc.screenSharing
                          ? const Color(0xFF2EA44F)
                          : p.searchBg,
                      iconColor:
                          gc.screenSharing ? Colors.white : p.textPrimary,
                      icon: 'devices',
                      label: gc.screenSharing ? 'Stop Share' : 'Share',
                      onTap: () => _toggleScreenShare(gc),
                    ),
                    _GroupControlButton(
                      palette: p,
                      fontFamily: fontFamily,
                      size: 60,
                      iconSize: 24,
                      color: micSpec.bg,
                      iconColor: micSpec.fg,
                      icon: micSpec.icon,
                      label: micSpec.label,
                      onTap: () => widget.store.groupCallAction(micSpec.action),
                    ),
                    _GroupControlButton(
                      palette: p,
                      fontFamily: fontFamily,
                      size: 46,
                      iconSize: 19,
                      color: const Color(0xFFE5484D),
                      iconColor: Colors.white,
                      iconWidget: const CallHangUpIcon(
                        size: 20,
                        color: Colors.white,
                      ),
                      label: 'Leave',
                      onTap: () => widget.store.groupCallAction('hangup'),
                    ),
                  ],
                ),
                if (gc.canManage) ...<Widget>[
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: gc.isRecording
                            ? ExteraDangerButton(
                                palette: p,
                                fontFamily: fontFamily,
                                label: 'Stop Recording',
                                icon: 'stop_hand',
                                height: 38,
                                onTap: () => _handleRecordingPressed(gc),
                              )
                            : ExteraTonalButton(
                                palette: p,
                                fontFamily: fontFamily,
                                label: 'Start Recording',
                                icon: 'video',
                                height: 38,
                                onTap: () => _handleRecordingPressed(gc),
                              ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ExteraDangerButton(
                          palette: p,
                          fontFamily: fontFamily,
                          label: 'End for All',
                          icon: 'delete',
                          height: 38,
                          onTap: _confirmEndForAll,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
