part of '../group_call_modal.dart';

extension _GroupCallModalActions on _GroupCallModalState {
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
    final options =
        <({String value, String label, bool selected, String? icon})>[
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
    _setState(() => _selectedJoinAsPeerId = choice);
    widget.store.groupCallAction(
      'rejoin_as',
      extra: <String, dynamic>{'peerId': '$choice'},
    );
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

  void _setJoinMuted(bool value) {
    if (_pendingJoinMuted) {
      return;
    }
    _setState(() {
      _previousJoinMuted = _muteNewParticipants;
      _muteNewParticipants = value;
      _pendingJoinMuted = true;
    });
    widget.store.groupCallAction(
      'set_join_muted',
      extra: <String, dynamic>{'joinMuted': value},
    );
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
}

class _GroupCallOptionsCard extends StatelessWidget {
  const _GroupCallOptionsCard({
    required this.store,
    required this.groupCall,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.joinAsLabel,
    required this.muteNewParticipants,
    required this.canChangeJoinMuted,
    required this.deviceLabel,
    required this.onPickDevice,
    required this.onPickJoinAs,
    required this.onJoinMutedChanged,
  });

  final ChatStore store;
  final GroupCallStateInfo groupCall;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String joinAsLabel;
  final bool muteNewParticipants;
  final bool canChangeJoinMuted;
  final String Function(List<MediaDeviceItem> devices, String selectedId)
      deviceLabel;
  final Future<void> Function(
    BuildContext anchorCtx, {
    required String kind,
    required List<MediaDeviceItem> devices,
    required String selectedId,
  }) onPickDevice;
  final Future<void> Function(BuildContext anchorCtx) onPickJoinAs;
  final ValueChanged<bool> onJoinMutedChanged;

  @override
  Widget build(BuildContext context) {
    final devices = store.mediaDevices;
    final activePlaybackId = devices.callPlaybackId.isNotEmpty
        ? devices.callPlaybackId
        : devices.playbackId;
    final activeCaptureId = devices.callCaptureId.isNotEmpty
        ? devices.callCaptureId
        : devices.captureId;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: ExteraSectionCard(
        palette: palette,
        margin: EdgeInsets.zero,
        radius: config.sectionRadius,
        dividerIndent: 54,
        children: <Widget>[
          Builder(
            builder: (rowCtx) => ExteraSettingsRow(
              palette: palette,
              fontFamily: fontFamily,
              icon: 'unmute',
              title: 'Output Device',
              trailingText: deviceLabel(devices.playback, activePlaybackId),
              onTap: () => onPickDevice(
                rowCtx,
                kind: 'playback',
                devices: devices.playback,
                selectedId: activePlaybackId,
              ),
            ),
          ),
          Builder(
            builder: (rowCtx) => ExteraSettingsRow(
              palette: palette,
              fontFamily: fontFamily,
              icon: 'mic',
              title: 'Microphone',
              trailingText: deviceLabel(devices.capture, activeCaptureId),
              onTap: () => onPickDevice(
                rowCtx,
                kind: 'capture',
                devices: devices.capture,
                selectedId: activeCaptureId,
              ),
            ),
          ),
          Builder(
            builder: (rowCtx) => ExteraSettingsRow(
              palette: palette,
              fontFamily: fontFamily,
              icon: 'video',
              title: 'Camera',
              trailingText: deviceLabel(devices.camera, devices.cameraId),
              onTap: () => onPickDevice(
                rowCtx,
                kind: 'camera',
                devices: devices.camera,
                selectedId: devices.cameraId,
              ),
            ),
          ),
          Builder(
            builder: (rowCtx) => ExteraSettingsRow(
              palette: palette,
              fontFamily: fontFamily,
              icon: 'profile',
              title: 'Display As',
              trailingText: joinAsLabel,
              onTap: () => onPickJoinAs(rowCtx),
            ),
          ),
          if (groupCall.canManage && canChangeJoinMuted)
            ExteraSettingsRow(
              palette: palette,
              fontFamily: fontFamily,
              icon: 'mute',
              title: 'Mute New Participants',
              subtitle: 'New participants join muted',
              switchValue: muteNewParticipants,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: onJoinMutedChanged,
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
