import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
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
  Timer? _recordTicker;
  bool _closing = false;
  bool _showFingerprintInfo = false;
  bool _showOptions = false;
  bool _awaitingInviteCopy = false;
  bool _muteNewParticipants = false;
  int _selectedJoinAsPeerId = 0;
  int _expandedPeerId = 0;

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
    _selectedJoinAsPeerId = widget.store.session.selfId;
    widget.store.loadMediaDevices();
    widget.store.addListener(_onStoreChanged);
    widget.store.groupCallInviteNotifier.addListener(_onInviteLinkReady);
    _syncRecordingTicker(widget.store.groupCallState.isRecording);
    _syncSpeakingPulse(widget.store.groupCallState);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSpeakingPulse(widget.store.groupCallState);
  }

  @override
  void dispose() {
    _recordTicker?.cancel();
    _recordTicker = null;
    widget.store.groupCallInviteNotifier.removeListener(_onInviteLinkReady);
    widget.store.removeListener(_onStoreChanged);
    _speakingPulseCtrl.dispose();
    _recordPulseCtrl.dispose();
    super.dispose();
  }

  void _syncRecordingTicker(bool recording) {
    if (recording) {
      if (!_recordPulseCtrl.isAnimating) {
        _recordPulseCtrl.repeat(reverse: true);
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
    final animationsEnabled =
        mounted ? ExteraMotion.animationsEnabled(context) : true;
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

  String _deviceLabel(List<MediaDeviceItem> devices, String selectedId) {
    if (selectedId.isNotEmpty) {
      for (final d in devices) {
        if (d.id == selectedId && d.name.isNotEmpty) {
          return d.name;
        }
      }
    }
    return 'Default';
  }

  Future<void> _pickMediaDevice(
    BuildContext anchorCtx, {
    required String kind,
    required List<MediaDeviceItem> devices,
    required String selectedId,
    required ExteraPalette p,
    required ExteraConfig cfg,
    required String fontFamily,
  }) async {
    if (devices.isEmpty) {
      widget.store.loadMediaDevices();
      widget.store.showToast('No devices detected');
      return;
    }
    final box = anchorCtx.findRenderObject() as RenderBox?;
    final anchor = box != null
        ? box.localToGlobal(Offset(box.size.width, box.size.height))
        : const Offset(420, 320);
    final iconName =
        kind == 'camera' ? 'video' : (kind == 'capture' ? 'mic' : 'unmute');
    final options = <({String value, String label, bool selected, String? icon})>[
      (
        value: '',
        label: 'System Default',
        selected: selectedId.isEmpty,
        icon: iconName,
      ),
      for (final d in devices)
        (
          value: d.id,
          label: d.name.isNotEmpty ? d.name : d.id,
          selected: d.id == selectedId,
          icon: iconName,
        ),
    ];
    final choice = await showExteraGlassMenu<String>(
      context: anchorCtx,
      anchorGlobal: anchor,
      palette: p,
      surfaceStyle: cfg.glassSurfaceStyle,
      outlineStyle: cfg.glassOutlineStyle,
      menuStyle: cfg.messageMenuStyle,
      fontFamily: fontFamily,
      width: 260,
      options: options,
    );
    if (!mounted || choice == null) {
      return;
    }
    widget.store.setMediaDevice(kind, choice);
  }

  List<({int peerId, String name})> _joinAsCandidates() {
    final selfId = widget.store.session.selfId;
    final selfName = widget.store.session.selfName.trim().isNotEmpty
        ? widget.store.session.selfName.trim()
        : 'You';
    final out = <({int peerId, String name})>[
      (peerId: selfId, name: selfName),
    ];
    for (final d in widget.store.dialogs) {
      if (d.peerId == selfId || d.peerId == 0) {
        continue;
      }
      if (d.peerKind == 'channel' && d.title.trim().isNotEmpty) {
        out.add((peerId: d.peerId, name: d.title.trim()));
      }
      if (out.length >= 12) {
        break;
      }
    }
    return out;
  }

  String _joinAsLabel() {
    for (final c in _joinAsCandidates()) {
      if (c.peerId == _selectedJoinAsPeerId) {
        return c.name;
      }
    }
    final selfName = widget.store.session.selfName.trim();
    return selfName.isNotEmpty ? selfName : 'You';
  }

  Future<void> _pickJoinAs(
    BuildContext anchorCtx, {
    required ExteraPalette p,
    required ExteraConfig cfg,
    required String fontFamily,
  }) async {
    final candidates = _joinAsCandidates();
    if (candidates.length <= 1) {
      widget.store.showToast('No channels available to join as');
      return;
    }
    final box = anchorCtx.findRenderObject() as RenderBox?;
    final anchor = box != null
        ? box.localToGlobal(Offset(box.size.width, box.size.height))
        : const Offset(420, 320);
    final choice = await showExteraGlassMenu<int>(
      context: anchorCtx,
      anchorGlobal: anchor,
      palette: p,
      surfaceStyle: cfg.glassSurfaceStyle,
      outlineStyle: cfg.glassOutlineStyle,
      menuStyle: cfg.messageMenuStyle,
      fontFamily: fontFamily,
      width: 240,
      options: candidates
          .map(
            (c) => (
              value: c.peerId,
              label: c.name,
              selected: c.peerId == _selectedJoinAsPeerId,
              icon: c.peerId == widget.store.session.selfId
                  ? 'profile'
                  : 'channel',
            ),
          )
          .toList(growable: false),
    );
    if (!mounted || choice == null || choice == _selectedJoinAsPeerId) {
      return;
    }
    setState(() => _selectedJoinAsPeerId = choice);
    // Core bridge does not yet implement rejoin_as; surface that honestly.
    widget.store.showToast('Display identity switch requires core bridge support');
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
        count == 1 ? '1 participant' : '$count participants';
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

  Future<void> _editTitle(GroupCallStateInfo gc) async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final result = await showExteraTextInputDialog(
      context,
      palette: p,
      config: cfg,
      title: 'Voice Chat Title',
      initialValue: gc.title.isNotEmpty ? gc.title : gc.peerName,
      hintText: 'Enter voice chat title',
      confirmLabel: 'Save',
      fontFamily: fontFamily,
    );
    if (result == null || !mounted) {
      return;
    }
    widget.store.groupCallAction(
      'set_title',
      extra: <String, dynamic>{'title': result.trim()},
    );
  }

  Future<void> _copyInviteLink(GroupCallStateInfo gc) async {
    final existing = gc.inviteLink.trim().isNotEmpty
        ? gc.inviteLink.trim()
        : widget.store.groupCallInviteLink.trim();
    if (existing.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: existing));
      if (mounted) {
        widget.store.showToast('Invite link copied');
      }
      widget.store.exportGroupCallInvite();
      return;
    }
    _awaitingInviteCopy = true;
    widget.store.exportGroupCallInvite();
  }

  Future<void> _handleRecordingPressed(GroupCallStateInfo gc) async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    if (gc.isRecording) {
      final stop = await showExteraConfirmDialog(
        context,
        palette: p,
        config: cfg,
        title: 'Stop Recording',
        message: 'Stop recording this voice chat and save it to Saved Messages?',
        confirmLabel: 'Stop',
        destructive: true,
        fontFamily: fontFamily,
      );
      if (!stop || !mounted) {
        return;
      }
      widget.store.groupCallAction(
        'toggle_recording',
        extra: const <String, dynamic>{'enabled': false},
      );
      return;
    }

    final result =
        await showExteraDialog<({String title, bool video, bool videoPortrait})>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _GroupCallRecordDialog(
        palette: p,
        config: cfg,
        fontFamily: fontFamily,
      ),
    );
    if (result == null || !mounted) {
      return;
    }
    widget.store.groupCallAction(
      'toggle_recording',
      extra: <String, dynamic>{
        'enabled': true,
        if (result.title.isNotEmpty) 'title': result.title,
        'video': result.video,
        'videoPortrait': result.video ? result.videoPortrait : false,
      },
    );
  }

  Future<void> _confirmEndForAll() async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      title: 'End Voice Chat',
      message: 'End this voice chat for all participants?',
      confirmLabel: 'End for All',
      destructive: true,
      fontFamily: fontFamily,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.groupCallAction('discard');
  }

  Future<void> _confirmKick(GroupCallParticipantItem part) async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final name = part.name.isNotEmpty ? part.name : 'this participant';
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      title: 'Remove Participant',
      message: 'Remove $name from the voice chat?',
      confirmLabel: 'Kick',
      destructive: true,
      fontFamily: fontFamily,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.groupCallAction(
      'kick_participant',
      extra: <String, dynamic>{'peerId': '${part.peerId}'},
    );
  }

  Future<void> _toggleScreenShare(GroupCallStateInfo gc) async {
    if (gc.screenSharing) {
      widget.store.groupCallAction(
        'toggle_screen_share',
        extra: <String, dynamic>{'enabled': false},
      );
      return;
    }
    final picked = await showScreenSourcePickerModal(context, widget.store);
    if (picked == null || !mounted) {
      return;
    }
    widget.store.groupCallAction(
      'toggle_screen_share',
      extra: <String, dynamic>{
        'enabled': true,
        'deviceId': picked.id,
      },
    );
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

  ({String action, String icon, String label, Color bg, Color fg})
      _centerMicSpec(GroupCallStateInfo gc, ExteraPalette p) {
    switch (gc.muteState) {
      case 'active':
      case 'push_to_talk':
        return (
          action: 'mute',
          icon: 'mic',
          label: 'Mute',
          bg: const Color(0xFF2EA44F),
          fg: Colors.white,
        );
      case 'force_muted':
        return (
          action: 'raise_hand',
          icon: 'stop_hand',
          label: 'Raise Hand',
          bg: p.accent,
          fg: p.onAccent,
        );
      case 'raised_hand':
        return (
          action: 'mute',
          icon: 'stop_hand',
          label: 'Hand Raised',
          bg: p.accent.withValues(alpha: 0.22),
          fg: p.accent,
        );
      case 'muted':
      default:
        return (
          action: 'unmute',
          icon: 'mute',
          label: 'Unmute',
          bg: p.accent,
          fg: p.onAccent,
        );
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
    final micSpec = _centerMicSpec(gc, p);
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
          if (_showOptions) ...<Widget>[
            Builder(
              builder: (context) {
                final devices = widget.store.mediaDevices;
                final activePlaybackId = devices.callPlaybackId.isNotEmpty
                    ? devices.callPlaybackId
                    : devices.playbackId;
                final activeCaptureId = devices.callCaptureId.isNotEmpty
                    ? devices.callCaptureId
                    : devices.captureId;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: cfg.sectionRadius,
                    dividerIndent: 54,
                    children: <Widget>[
                      Builder(
                        builder: (rowCtx) => ExteraSettingsRow(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: 'unmute',
                          title: 'Output Device',
                          trailingText: _deviceLabel(
                            devices.playback,
                            activePlaybackId,
                          ),
                          onTap: () => _pickMediaDevice(
                            rowCtx,
                            kind: 'playback',
                            devices: devices.playback,
                            selectedId: activePlaybackId,
                            p: p,
                            cfg: cfg,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                      Builder(
                        builder: (rowCtx) => ExteraSettingsRow(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: 'mic',
                          title: 'Microphone',
                          trailingText: _deviceLabel(
                            devices.capture,
                            activeCaptureId,
                          ),
                          onTap: () => _pickMediaDevice(
                            rowCtx,
                            kind: 'capture',
                            devices: devices.capture,
                            selectedId: activeCaptureId,
                            p: p,
                            cfg: cfg,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                      Builder(
                        builder: (rowCtx) => ExteraSettingsRow(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: 'video',
                          title: 'Camera',
                          trailingText: _deviceLabel(
                            devices.camera,
                            devices.cameraId,
                          ),
                          onTap: () => _pickMediaDevice(
                            rowCtx,
                            kind: 'camera',
                            devices: devices.camera,
                            selectedId: devices.cameraId,
                            p: p,
                            cfg: cfg,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                      Builder(
                        builder: (rowCtx) => ExteraSettingsRow(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: 'profile',
                          title: 'Display As',
                          trailingText: _joinAsLabel(),
                          onTap: () => _pickJoinAs(
                            rowCtx,
                            p: p,
                            cfg: cfg,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                      if (gc.canManage)
                        ExteraSettingsRow(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: 'mute',
                          title: 'Mute New Participants',
                          subtitle: 'Requires core bridge support to sync remotely',
                          switchValue: _muteNewParticipants,
                          md3Controls: cfg.md3Controls,
                          transitionMode: cfg.transitionMode,
                          onSwitchChanged: (v) {
                            setState(() => _muteNewParticipants = v);
                            widget.store.showToast(
                              'Mute-new preference saved locally',
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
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
          Expanded(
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

class _RecordingBadgePill extends StatelessWidget {
  const _RecordingBadgePill({
    required this.pulse,
    required this.startDateSec,
    required this.fontFamily,
  });

  final Animation<double> pulse;
  final int startDateSec;
  final String? fontFamily;

  String _formatElapsed() {
    if (startDateSec <= 0) {
      return '00:00';
    }
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final elapsed = math.max(0, nowSec - startDateSec);
    final h = elapsed ~/ 3600;
    final m = (elapsed % 3600) ~/ 60;
    final s = elapsed % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    const recColor = Color(0xFFE5484D);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: recColor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: recColor.withValues(alpha: 0.34),
          width: 0.75,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AnimatedBuilder(
            animation: pulse,
            builder: (_, __) {
              final opacity = 0.40 + 0.60 * pulse.value;
              return Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: recColor.withValues(alpha: opacity),
                  shape: BoxShape.circle,
                ),
              );
            },
          ),
          const SizedBox(width: 5),
          Text(
            'REC ${_formatElapsed()}',
            style: TextStyle(
              color: recColor,
              fontSize: 11.2,
              fontWeight: FontWeight.w700,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupCallRecordDialog extends StatefulWidget {
  const _GroupCallRecordDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<_GroupCallRecordDialog> createState() => _GroupCallRecordDialogState();
}

class _GroupCallRecordDialogState extends State<_GroupCallRecordDialog> {
  final TextEditingController _titleCtrl = TextEditingController();
  bool _recordVideo = false;
  bool _videoPortrait = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Start Recording',
      width: 390,
      fontFamily: ff,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _titleCtrl,
              palette: p,
              fontFamily: ff,
              hintText: 'Recording title (optional)',
              autofocus: true,
              onSubmitted: (_) => Navigator.of(context).pop((
                title: _titleCtrl.text.trim(),
                video: _recordVideo,
                videoPortrait: _videoPortrait,
              )),
            ),
            const SizedBox(height: 12),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: cfg.sectionRadius,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'video',
                  title: 'Record Video',
                  subtitle: 'Include shared video & screenshare streams',
                  switchValue: _recordVideo,
                  md3Controls: cfg.md3Controls,
                  transitionMode: cfg.transitionMode,
                  onSwitchChanged: (v) => setState(() => _recordVideo = v),
                ),
              ],
            ),
            if (_recordVideo) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                'Video Orientation',
                style: TextStyle(
                  color: p.accent,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: ff,
                ),
              ),
              const SizedBox(height: 6),
              ExteraPillSelector<bool>(
                palette: p,
                fontFamily: ff,
                value: _videoPortrait,
                onChanged: (v) => setState(() => _videoPortrait = v),
                options: const <({bool value, String label})>[
                  (value: false, label: 'Landscape'),
                  (value: true, label: 'Portrait'),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Cancel',
                    height: 38,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'video',
                    label: 'Start',
                    height: 38,
                    onTap: () => Navigator.of(context).pop((
                      title: _titleCtrl.text.trim(),
                      video: _recordVideo,
                      videoPortrait: _videoPortrait,
                    )),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadgePill extends StatelessWidget {
  const _StatusBadgePill({
    required this.icon,
    required this.label,
    required this.color,
    required this.fontFamily,
  });

  final String icon;
  final String label;
  final Color color;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.2,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoiseSuppressionChip extends StatelessWidget {
  const _NoiseSuppressionChip({
    required this.enabled,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final bool enabled;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: enabled
          ? 'Noise suppression enabled'
          : 'Noise suppression disabled',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: enabled
                  ? palette.accent.withValues(alpha: 0.16)
                  : (palette.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.05)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SolarIcon(
                  'settings_sounds',
                  size: 12,
                  color: enabled ? palette.accent : palette.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  'NS',
                  style: TextStyle(
                    color: enabled ? palette.accent : palette.textSecondary,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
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

class _VideoEndpointsGrid extends StatelessWidget {
  const _VideoEndpointsGrid({
    required this.store,
    required this.groupPeerId,
    required this.endpoints,
    required this.participants,
    required this.fontFamily,
  });

  final ChatStore store;
  final int groupPeerId;
  final List<GroupCallVideoEndpoint> endpoints;
  final List<GroupCallParticipantItem> participants;
  final String? fontFamily;

  String _labelForEndpoint(GroupCallVideoEndpoint ep) {
    String name = '';
    for (final p in participants) {
      if ((ep.peerId != 0 && p.peerId == ep.peerId) ||
          (ep.endpoint.isNotEmpty && p.videoEndpoint == ep.endpoint)) {
        if (p.name.isNotEmpty) {
          name = p.name;
          break;
        }
      }
    }
    if (name.isEmpty) {
      name = ep.endpoint.isNotEmpty ? ep.endpoint : 'Video';
    }
    return ep.type == 'screen' ? '$name (Screen)' : name;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = endpoints.length;
        final cols = count <= 1
            ? 1
            : (count <= 4 || constraints.maxWidth < 520 ? 2 : 3);
        const spacing = 8.0;
        final tileW =
            (constraints.maxWidth - spacing * (cols - 1)) / math.max(1, cols);
        final tileH = count == 1 ? 210.0 : 142.0;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: endpoints.map((ep) {
            final peerKey = ep.peerId != 0 ? ep.peerId : groupPeerId;
            final streamKey = 'gcall:$peerKey:${ep.endpoint}';
            final label = _labelForEndpoint(ep);
            return SizedBox(
              width: tileW,
              height: tileH,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF0B0F15),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    ValueListenableBuilder<int>(
                      valueListenable: store.streamFrameNotifier(streamKey),
                      builder: (context, _, __) {
                        final frame = store.streamFrameFor(streamKey);
                        if (frame != null) {
                          return RawImage(
                            image: frame,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.medium,
                          );
                        }
                        return const Center(
                          child: SolarIcon(
                            'video',
                            size: 26,
                            color: Colors.white54,
                          ),
                        );
                      },
                    ),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      right: 8,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xA6070A0F),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                label,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.4,
                                  fontWeight: FontWeight.w500,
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
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(growable: false),
        );
      },
    );
  }
}

class _ParticipantSectionHeader extends StatelessWidget {
  const _ParticipantSectionHeader({
    required this.label,
    required this.count,
    required this.palette,
    required this.fontFamily,
  });

  final String label;
  final int count;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 4),
      child: Text(
        '$label · $count',
        style: TextStyle(
          color: palette.accent,
          fontSize: 12.2,
          fontWeight: FontWeight.w600,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      ),
    );
  }
}

class _HeaderGlassPillBtn extends StatelessWidget {
  const _HeaderGlassPillBtn({
    required this.palette,
    required this.config,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: ExteraSpringTap(
        pressScale: 0.93,
        onTap: onTap,
        child: GlassSurface(
          palette: palette,
          surfaceStyle: config.glassSurfaceStyle,
          outlineStyle: config.glassOutlineStyle,
          baseColor: palette.isDark
              ? (Color.lerp(palette.settingsCard, Colors.white, 0.09) ??
                  palette.settingsCard)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          width: 36,
          height: 36,
          child: Center(
            child: SolarIcon(icon, size: 17, color: palette.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _ParticipantRow extends StatefulWidget {
  const _ParticipantRow({
    required this.participant,
    required this.role,
    required this.isSpeaker,
    required this.expanded,
    required this.store,
    required this.palette,
    required this.md3Controls,
    required this.avatarCorners,
    required this.fontFamily,
    required this.canManage,
    required this.pulseAnimation,
    required this.onToggleExpand,
    required this.onAllowSpeak,
    required this.onToggleMute,
    required this.onToggleLocalMute,
    required this.onVolumeChanged,
    required this.onKick,
  });

  final GroupCallParticipantItem participant;
  final String role;
  final bool isSpeaker;
  final bool expanded;
  final ChatStore store;
  final ExteraPalette palette;
  final bool md3Controls;
  final double avatarCorners;
  final String fontFamily;
  final bool canManage;
  final Animation<double> pulseAnimation;
  final VoidCallback onToggleExpand;
  final VoidCallback onAllowSpeak;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleLocalMute;
  final ValueChanged<int> onVolumeChanged;
  final VoidCallback onKick;

  @override
  State<_ParticipantRow> createState() => _ParticipantRowState();
}

class _ParticipantRowState extends State<_ParticipantRow> {
  bool _hovered = false;
  late double _volumePct;
  int _lastSentVol = 10000;

  @override
  void initState() {
    super.initState();
    _lastSentVol = widget.participant.volume.clamp(0, 20000);
    _volumePct = (_lastSentVol / 100.0).clamp(0.0, 200.0);
  }

  @override
  void didUpdateWidget(covariant _ParticipantRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.participant.volume != widget.participant.volume &&
        (widget.participant.volume - _lastSentVol).abs() > 100) {
      _lastSentVol = widget.participant.volume.clamp(0, 20000);
      _volumePct = (_lastSentVol / 100.0).clamp(0.0, 200.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final part = widget.participant;
    const speakingColor = Color(0xFF2EA44F);

    final String statusText;
    final Color statusColor;
    if (part.mutedByMe) {
      statusText = 'Muted for you';
      statusColor = p.danger;
    } else if (widget.role == 'speaking' || part.speaking) {
      statusText = 'Speaking';
      statusColor = speakingColor;
    } else if (widget.role == 'raised_hand' || part.raisedHand) {
      statusText = 'Hand raised';
      statusColor = p.accent;
    } else if (widget.role == 'speaker' || !part.muted) {
      statusText = part.muted ? 'Speaker · Muted' : 'Speaker';
      statusColor = p.textSecondary;
    } else {
      statusText = 'Listening';
      statusColor = p.textSecondary;
    }

    final outerRadius = widget.avatarCorners >= 28.0
        ? 24.0
        : (widget.avatarCorners.clamp(0.0, 28.0) * 44.0 / 56.0 + 3.0);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        color: _hovered ? p.hoverRow : Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onToggleExpand,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          if (part.speaking && !part.mutedByMe)
                            AnimatedBuilder(
                              animation: widget.pulseAnimation,
                              builder: (context, _) {
                                return CustomPaint(
                                  size: const Size(48, 48),
                                  painter: _GroupSpeakingRingsPainter(
                                    progress: widget.pulseAnimation.value,
                                    color: speakingColor,
                                    active: ExteraMotion.animationsEnabled(
                                      context,
                                    ),
                                    cornerRadius: outerRadius,
                                  ),
                                );
                              },
                            ),
                          AnimatedContainer(
                            duration: ExteraMotion.duration(
                              context,
                              const Duration(milliseconds: 160),
                            ),
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(outerRadius),
                              border: Border.all(
                                color: part.speaking && !part.mutedByMe
                                    ? speakingColor
                                    : Colors.transparent,
                                width: 2.0,
                              ),
                            ),
                            child: PeerAvatar(
                              size: 38,
                              colorIndex: part.colorIndex,
                              initials: part.initials,
                              store: widget.store,
                              peerId: part.peerId,
                              hasAvatar: part.hasAvatar,
                              avatarCorners: widget.avatarCorners,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text.rich(
                                  TextSpan(
                                    children: buildAppleEmojiSpans(
                                      part.name.isNotEmpty
                                          ? part.name
                                          : 'Participant',
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 14.0,
                                        fontWeight: FontWeight.w500,
                                        fontFamily: widget.fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (part.videoJoined) ...<Widget>[
                                const SizedBox(width: 6),
                                SolarIcon('video', size: 13, color: p.accent),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            statusText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 12.2,
                              fontWeight: part.speaking
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.canManage &&
                        (widget.role == 'raised_hand' ||
                            part.raisedHand)) ...<Widget>[
                      _SmallActionChip(
                        icon: 'mic',
                        label: 'Allow',
                        color: p.accent,
                        fontFamily: widget.fontFamily,
                        onTap: widget.onAllowSpeak,
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (widget.canManage)
                      _SmallRoundIconBtn(
                        icon: part.muted ? 'mute' : 'mic',
                        tooltip: part.muted
                            ? 'Allow / Unmute'
                            : 'Mute participant',
                        bg: part.muted
                            ? p.searchBg
                            : speakingColor.withValues(alpha: 0.16),
                        fg: part.muted ? p.textSecondary : speakingColor,
                        onTap: widget.onToggleMute,
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: SolarIcon(
                          part.muted || part.mutedByMe ? 'mute' : 'mic',
                          size: 17,
                          color: part.mutedByMe
                              ? p.danger
                              : (part.speaking ? speakingColor : p.textMuted),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (widget.expanded)
              Container(
                padding: const EdgeInsets.fromLTRB(64, 2, 14, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (widget.isSpeaker) ...<Widget>[
                      Row(
                        children: <Widget>[
                          SolarIcon(
                            'settings_sounds',
                            size: 14,
                            color: p.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Volume',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.0,
                              fontFamily: widget.fontFamily,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${_volumePct.round()}%',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 12.0,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                            ),
                          ),
                        ],
                      ),
                      ExteraM3Slider(
                        palette: p,
                        value: _volumePct,
                        min: 0.0,
                        max: 200.0,
                        md3: widget.md3Controls,
                        onChanged: (v) {
                          final clamped = v.clamp(0.0, 200.0);
                          final roundedVol = (clamped * 100).round().clamp(0, 20000);
                          setState(() => _volumePct = clamped);
                          if ((roundedVol - _lastSentVol).abs() >= 200 ||
                              roundedVol == 0 ||
                              roundedVol == 10000 ||
                              roundedVol == 20000) {
                            _lastSentVol = roundedVol;
                            widget.onVolumeChanged(roundedVol);
                          }
                        },
                      ),
                      const SizedBox(height: 4),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: <Widget>[
                        _SmallActionChip(
                          icon: part.mutedByMe ? 'unmute' : 'mute',
                          label: part.mutedByMe ? 'Unmute Locally' : 'Mute Locally',
                          color: part.mutedByMe ? p.danger : p.textSecondary,
                          fontFamily: widget.fontFamily,
                          onTap: widget.onToggleLocalMute,
                        ),
                        if (widget.canManage && !widget.isSpeaker)
                          _SmallActionChip(
                            icon: 'mic',
                            label: 'Allow to Speak',
                            color: p.accent,
                            fontFamily: widget.fontFamily,
                            onTap: widget.onAllowSpeak,
                          ),
                        if (widget.canManage)
                          _SmallActionChip(
                            icon: 'delete',
                            label: 'Kick',
                            color: p.danger,
                            fontFamily: widget.fontFamily,
                            onTap: widget.onKick,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SmallRoundIconBtn extends StatelessWidget {
  const _SmallRoundIconBtn({
    required this.icon,
    required this.tooltip,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final String icon;
  final String tooltip;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: ExteraSpringTap(
        pressScale: 0.93,
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: SolarIcon(icon, size: 15, color: fg),
        ),
      ),
    );
  }
}

class _SmallActionChip extends StatelessWidget {
  const _SmallActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.fontFamily,
    required this.onTap,
  });

  final String icon;
  final String label;
  final Color color;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(icon, size: 13, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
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

class _GroupControlButton extends StatefulWidget {
  const _GroupControlButton({
    required this.palette,
    required this.fontFamily,
    required this.size,
    required this.iconSize,
    required this.color,
    required this.iconColor,
    this.icon,
    this.iconWidget,
    required this.label,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final double size;
  final double iconSize;
  final Color color;
  final Color iconColor;
  final String? icon;
  final Widget? iconWidget;
  final String label;
  final VoidCallback onTap;

  @override
  State<_GroupControlButton> createState() => _GroupControlButtonState();
}

class _GroupControlButtonState extends State<_GroupControlButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered
        ? (Color.lerp(widget.color, Colors.white, 0.10) ?? widget.color)
        : widget.color;
    return ExteraSpringTap(
      pressScale: 0.93,
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: SizedBox(
        width: 78,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedContainer(
              duration: ExteraMotion.duration(
                context,
                const Duration(milliseconds: 110),
              ),
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: widget.iconWidget ??
                  SolarIcon(
                    widget.icon ?? 'calls',
                    size: widget.iconSize,
                    color: widget.iconColor,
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
                fontSize: 11.4,
                fontWeight: FontWeight.w500,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupSpeakingRingsPainter extends CustomPainter {
  const _GroupSpeakingRingsPainter({
    required this.progress,
    required this.color,
    required this.active,
    required this.cornerRadius,
  });

  final double progress;
  final Color color;
  final bool active;
  final double cornerRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (!active) {
      return;
    }
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final baseHalf = 21.0;
    final maxHalf = math.min(size.width, size.height) * 0.5;
    for (var i = 0; i < 2; i++) {
      final t = (progress + i * 0.5) % 1.0;
      final eased = Curves.easeOut.transform(t);
      final half = baseHalf + (maxHalf - baseHalf) * eased;
      final alpha = (1.0 - eased) * 0.48;
      final rect = Rect.fromCenter(
        center: center,
        width: half * 2,
        height: half * 2,
      );
      final r = (cornerRadius + (half - baseHalf)).clamp(0.0, half);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(r)),
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GroupSpeakingRingsPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.active != active ||
        oldDelegate.cornerRadius != cornerRadius;
  }
}
