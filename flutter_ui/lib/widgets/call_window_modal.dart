import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/controllers/texture_registry.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

Future<void> showCallWindowModal(BuildContext context, ChatStore store) {
  if (!store.callState.active) {
    return Future<void>.value();
  }
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => CallWindowModal(store: store),
  );
}

class CallHangUpIcon extends StatelessWidget {
  const CallHangUpIcon({
    super.key,
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    // Solar `calls` handset opens toward top-right; +135° points both ends down.
    return Transform.rotate(
      angle: math.pi * 0.75,
      child: SolarIcon('calls', size: size, color: color),
    );
  }
}

Future<ScreenSourceItem?> showScreenSourcePickerModal(
  BuildContext context,
  ChatStore store,
) {
  store.loadScreenSources();
  return showExteraDialog<ScreenSourceItem>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => _ScreenSourcePickerModal(store: store),
  );
}

class CallSignalBars extends StatelessWidget {
  const CallSignalBars({
    super.key,
    required this.bars,
    required this.palette,
    this.height = 14.0,
  });

  final int bars;
  final ExteraPalette palette;
  final double height;

  @override
  Widget build(BuildContext context) {
    final level = bars.clamp(0, 4);
    final Color activeColor;
    if (level >= 3) {
      activeColor = const Color(0xFF2EA44F);
    } else if (level == 2) {
      activeColor = const Color(0xFFF5A623);
    } else if (level == 1) {
      activeColor = palette.danger;
    } else {
      activeColor = palette.textMuted;
    }
    final inactiveColor = palette.textMuted.withValues(alpha: 0.28);

    return Tooltip(
      message: level == 0 ? 'Signal: poor' : 'Signal: $level/4',
      child: SizedBox(
        height: height,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List<Widget>.generate(4, (i) {
            final barH = height * (0.36 + 0.16 * (i + 1));
            return Container(
              width: 3.0,
              height: barH,
              margin: EdgeInsets.only(right: i == 3 ? 0 : 2.0),
              decoration: BoxDecoration(
                color: i < level ? activeColor : inactiveColor,
                borderRadius: BorderRadius.circular(1.5),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class CallFingerprintPill extends StatelessWidget {
  const CallFingerprintPill({
    super.key,
    required this.emojis,
    required this.palette,
    required this.expanded,
    required this.onTap,
    this.emojiSize = 16.0,
  });

  final List<String> emojis;
  final ExteraPalette palette;
  final bool expanded;
  final VoidCallback onTap;
  final double emojiSize;

  @override
  Widget build(BuildContext context) {
    if (emojis.isEmpty) {
      return const SizedBox.shrink();
    }
    final visible = emojis.take(4).toList(growable: false);
    return Tooltip(
      message: 'Encryption fingerprint',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: expanded
                  ? palette.accent.withValues(alpha: 0.18)
                  : (palette.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.06)),
              borderRadius: BorderRadius.circular(14),
              border: expanded
                  ? Border.all(
                      color: palette.accent.withValues(alpha: 0.55),
                      width: 1.0,
                    )
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var i = 0; i < visible.length; i++) ...<Widget>[
                  AppleEmojiGlyph(emoji: visible[i], size: emojiSize),
                  if (i < visible.length - 1) const SizedBox(width: 4),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CallFingerprintBanner extends StatelessWidget {
  const CallFingerprintBanner({
    super.key,
    required this.emojis,
    required this.palette,
    required this.fontFamily,
    required this.description,
  });

  final List<String> emojis;
  final ExteraPalette palette;
  final String? fontFamily;
  final String description;

  @override
  Widget build(BuildContext context) {
    final visible = emojis.take(4).toList(growable: false);
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: palette.isDark
            ? Colors.white.withValues(alpha: 0.055)
            : Colors.black.withValues(alpha: 0.045),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: palette.accent.withValues(alpha: 0.25),
          width: 1.0,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              for (var i = 0; i < visible.length; i++) ...<Widget>[
                AppleEmojiGlyph(emoji: visible[i], size: 24),
                if (i < visible.length - 1) const SizedBox(width: 10),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12.0,
              height: 1.35,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScreenSourcePickerModal extends StatefulWidget {
  const _ScreenSourcePickerModal({required this.store});

  final ChatStore store;

  @override
  State<_ScreenSourcePickerModal> createState() =>
      _ScreenSourcePickerModalState();
}

class _ScreenSourcePickerModalState extends State<_ScreenSourcePickerModal> {
  Timer? _timeoutTimer;
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    _startScanTimeout();
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    super.dispose();
  }

  void _startScanTimeout() {
    _timeoutTimer?.cancel();
    _timedOut = false;
    _timeoutTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && widget.store.screenSources.isEmpty) {
        setState(() => _timedOut = true);
      }
    });
  }

  void _refreshSources() {
    setState(_startScanTimeout);
    widget.store.loadScreenSources();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final sources = widget.store.screenSources;
        if (sources.isNotEmpty) {
          _timeoutTimer?.cancel();
          _timedOut = false;
        }

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Share Screen or Window',
          width: 430,
          maxHeight: 520,
          fontFamily: fontFamily,
          headerActions: <Widget>[
            _HeaderIconButton(
              palette: p,
              icon: 'history',
              tooltip: 'Refresh Sources',
              onTap: _refreshSources,
            ),
          ],
          child: sources.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 38,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: _timedOut
                        ? <Widget>[
                            SolarIcon('maximize', size: 28, color: p.textMuted),
                            const SizedBox(height: 10),
                            Text(
                              'No screens or windows found.',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.2,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ExteraTonalButton(
                              palette: p,
                              fontFamily: fontFamily,
                              label: 'Retry',
                              expanded: false,
                              onTap: _refreshSources,
                            ),
                          ]
                        : <Widget>[
                            ExteraM3Loader(
                              color: p.accent,
                              size: 34,
                              enabled: cfg.newLoadingStyle,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Scanning screens and windows...',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.2,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                  ),
                )
              : ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(0, 4, 0, 14),
                  children: <Widget>[
                    ExteraSectionCard(
                      palette: p,
                      radius: cfg.sectionRadius,
                      dividerIndent: 58,
                      children: sources.map((src) {
                        return ExteraSettingsRow(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: src.isWindow ? 'devices' : 'maximize',
                          iconColor: p.accent,
                          title: src.title.isNotEmpty
                              ? src.title
                              : (src.isWindow ? 'Window' : 'Entire Screen'),
                          subtitle: src.isWindow ? 'Application window' : 'Display',
                          trailing: SolarIcon(
                            'chevron_right',
                            size: 16,
                            color: p.textMuted,
                          ),
                          onTap: () => Navigator.of(context).pop(src),
                        );
                      }).toList(growable: false),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class CallWindowModal extends StatefulWidget {
  const CallWindowModal({super.key, required this.store});

  static final ValueNotifier<bool> isOpen = ValueNotifier<bool>(false);
  static int _openCount = 0;

  final ChatStore store;

  @override
  State<CallWindowModal> createState() => _CallWindowModalState();
}

class _CallWindowModalState extends State<CallWindowModal>
    with TickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final AnimationController _bgCtrl;
  Timer? _durationTimer;
  int _activeSeconds = 0;
  String _lastState = '';
  double _volume = 100.0;
  int _lastSentVolume = 100;
  bool _closing = false;
  bool _showFingerprintInfo = false;
  bool _showAudioPrefs = false;
  bool _noiseSuppression = true;
  bool _audioDucking = true;
  bool _depsReady = false;
  Offset? _pipOffset;

  @override
  void initState() {
    super.initState();
    CallWindowModal._openCount++;
    scheduleMicrotask(() {
      if (CallWindowModal._openCount > 0 && !CallWindowModal.isOpen.value) {
        CallWindowModal.isOpen.value = true;
      }
    });
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    _bgCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    );
    final call = widget.store.callState;
    _volume = call.playbackVolume.clamp(0, 200).toDouble();
    _lastSentVolume = _volume.round();
    _noiseSuppression = call.noiseSuppression;
    _audioDucking = call.audioDucking;
    widget.store.loadMediaDevices();
    widget.store.addListener(_onStoreChanged);
    _syncCallState(call);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _depsReady = true;
    _syncBgAnimation();
    _syncCallState(widget.store.callState);
  }

  void _syncBgAnimation() {
    if (!mounted || !_depsReady) {
      return;
    }
    final enabled = widget.store.callState.active &&
        ExteraMotion.animationsEnabled(context) &&
        TickerMode.of(context);
    if (enabled) {
      if (!_bgCtrl.isAnimating) {
        _bgCtrl.repeat(reverse: true);
      }
    } else if (_bgCtrl.isAnimating) {
      _bgCtrl.stop();
    }
  }

  @override
  void dispose() {
    CallWindowModal._openCount = math.max(0, CallWindowModal._openCount - 1);
    scheduleMicrotask(() {
      if (CallWindowModal._openCount == 0 && CallWindowModal.isOpen.value) {
        CallWindowModal.isOpen.value = false;
      }
    });
    widget.store.removeListener(_onStoreChanged);
    _durationTimer?.cancel();
    _bgCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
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
    required String? fontFamily,
  }) async {
    if (devices.isEmpty) {
      widget.store.loadMediaDevices();
      widget.store.showToast('No devices detected');
      return;
    }
    final box = anchorCtx.findRenderObject() as RenderBox?;
    final anchor = box != null
        ? box.localToGlobal(Offset(box.size.width, box.size.height))
        : const Offset(420, 360);
    final options = <({String value, String label, bool selected, String? icon})>[
      (
        value: '',
        label: 'System Default',
        selected: selectedId.isEmpty,
        icon: kind == 'camera' ? 'video' : (kind == 'capture' ? 'mic' : 'unmute'),
      ),
      for (final d in devices)
        (
          value: d.id,
          label: d.name.isNotEmpty ? d.name : d.id,
          selected: d.id == selectedId,
          icon: kind == 'camera' ? 'video' : (kind == 'capture' ? 'mic' : 'unmute'),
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

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final call = widget.store.callState;
    if (!call.active) {
      _syncBgAnimation();
      _syncCallState(call);
      _closeIfNeeded();
      return;
    }
    _syncBgAnimation();
    _syncCallState(call);
    if ((call.playbackVolume - _lastSentVolume).abs() > 1) {
      _volume = call.playbackVolume.clamp(0, 200).toDouble();
      _lastSentVolume = _volume.round();
    }
    _noiseSuppression = call.noiseSuppression;
    _audioDucking = call.audioDucking;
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
    final animationsEnabled = mounted && _depsReady
        ? (ExteraMotion.animationsEnabled(context) && TickerMode.of(context))
        : false;
    final shouldPulse = animationsEnabled &&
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

  Future<void> _onToggleScreenShare(CallStateInfo call) async {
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

  void _updateAudioPrefs({bool? noiseSuppression, bool? audioDucking}) {
    final nextNoise = noiseSuppression ?? _noiseSuppression;
    final nextDuck = audioDucking ?? _audioDucking;
    setState(() {
      _noiseSuppression = nextNoise;
      _audioDucking = nextDuck;
    });
    widget.store.setCallAudioPrefs(
      noiseSuppression: nextNoise,
      audioDucking: nextDuck,
    );
  }

  Widget _buildVideoStage(
    CallStateInfo call,
    ExteraPalette p,
    ExteraConfig cfg,
    String? fontFamily,
    Color ringColor,
  ) {
    return Container(
      height: 290,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF0A0D12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const pipW = 128.0;
          const pipH = 84.0;
          const margin = 10.0;
          final maxX = math.max(margin, constraints.maxWidth - pipW - margin);
          final maxY = math.max(margin, constraints.maxHeight - pipH - margin);
          final effectiveOffset = Offset(
            (_pipOffset?.dx ?? maxX).clamp(margin, maxX),
            (_pipOffset?.dy ?? maxY).clamp(margin, maxY),
          );
          final showLocalPip = call.cameraSharing || call.screenSharing;

          return Stack(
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
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SizedBox(
                              width: 112,
                              height: 112,
                              child: Stack(
                                alignment: Alignment.center,
                                children: <Widget>[
                                  AnimatedBuilder(
                                    animation: _pulseCtrl,
                                    builder: (context, _) {
                                      return CustomPaint(
                                        size: const Size(112, 112),
                                        painter: _CallPulsePainter(
                                          progress: _pulseCtrl.value,
                                          color: ringColor,
                                          active: _pulseCtrl.isAnimating,
                                        ),
                                      );
                                    },
                                  ),
                                  PeerAvatar(
                                    size: 78,
                                    colorIndex: call.colorIndex,
                                    initials: call.initials,
                                    store: widget.store,
                                    peerId: call.peerId,
                                    avatarCorners: cfg.avatarCorners,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              call.remoteVideoActive
                                  ? 'Waiting for video...'
                                  : 'Camera off',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.68),
                                fontSize: 12.2,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
              if (call.screenSharing)
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCC16202C),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFF2EA44F).withValues(alpha: 0.7),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const SolarIcon(
                          'devices',
                          size: 13,
                          color: Color(0xFF2EA44F),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Sharing Screen',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (showLocalPip)
                Positioned(
                  left: effectiveOffset.dx,
                  top: effectiveOffset.dy,
                  width: pipW,
                  height: pipH,
                  child: GestureDetector(
                    onPanUpdate: (details) {
                      setState(() {
                        final cur = _pipOffset ?? effectiveOffset;
                        _pipOffset = Offset(
                          (cur.dx + details.delta.dx).clamp(margin, maxX),
                          (cur.dy + details.delta.dy).clamp(margin, maxY),
                        );
                      });
                    },
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF141922),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.24),
                            width: 1.2,
                          ),
                          boxShadow: const <BoxShadow>[
                            BoxShadow(
                              color: Color(0x66000000),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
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
                                    size: 22,
                                    color: Colors.white.withValues(alpha: 0.72),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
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
    final hasVideoStage = call.isVideo ||
        call.remoteVideoActive ||
        call.cameraSharing ||
        call.screenSharing ||
        widget.store.streamFrameFor('call:in') != null ||
        widget.store.streamFrameFor('call:out') != null ||
        TextureRegistry.instance.current('frame:call:in') != null ||
        TextureRegistry.instance.current('frame:call:out') != null;
    final ringColor =
        call.state == 'active' ? const Color(0xFF2EA44F) : p.accent;
    final devices = widget.store.mediaDevices;
    final activePlaybackId = devices.callPlaybackId.isNotEmpty
        ? devices.callPlaybackId
        : devices.playbackId;
    final activeCaptureId = devices.callCaptureId.isNotEmpty
        ? devices.callCaptureId
        : devices.captureId;
    final stageRadius = BorderRadius.circular(28);
    final peerDisplayName = call.peerName.isNotEmpty ? call.peerName : 'Call';

    final Color glowPrimary = call.state == 'active'
        ? const Color(0xFF1F7A4D)
        : (call.state == 'busy'
            ? const Color(0xFF9C4B3B)
            : Color.lerp(p.accent, const Color(0xFF1B3A6B), 0.35)!);
    final Color glowSecondary = call.state == 'active'
        ? const Color(0xFF134B69)
        : Color.lerp(p.accent, const Color(0xFF243B63), 0.58)!;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Material(
          type: MaterialType.transparency,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: hasVideoStage ? 620 : 420),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: stageRadius,
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x88000000),
                    blurRadius: 38,
                    offset: Offset(0, 16),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: stageRadius,
                child: AnimatedBuilder(
                  animation: _bgCtrl,
                  builder: (context, child) {
                    final t = _bgCtrl.value;
                    final beginAlign = Alignment(-0.9 + 0.55 * t, -1.0 + 0.35 * t);
                    final endAlign = Alignment(0.9 - 0.55 * t, 1.0 - 0.25 * t);
                    return Stack(
                      children: <Widget>[
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: beginAlign,
                                end: endAlign,
                                colors: <Color>[
                                  Color.lerp(
                                    const Color(0xFF0E1522),
                                    glowPrimary,
                                    p.isDark ? 0.42 : 0.26,
                                  )!,
                                  const Color(0xFF0E131D),
                                  Color.lerp(
                                    const Color(0xFF0A0F18),
                                    glowSecondary,
                                    p.isDark ? 0.38 : 0.22,
                                  )!,
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  center: Alignment(
                                    -0.35 + 0.7 * t,
                                    -0.55 + 0.35 * t,
                                  ),
                                  radius: 1.05,
                                  colors: <Color>[
                                    ringColor.withValues(alpha: 0.24),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        child!,
                      ],
                    );
                  },
                  child: GlassSurface(
                    palette: p.isDark ? p : ExteraPalette.night,
                    baseColor: const Color(0x55121824),
                    surfaceStyle:
                        cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
                            ? GlassSurfaceStyle.frosted
                            : cfg.glassSurfaceStyle,
                    outlineStyle: cfg.glassOutlineStyle == GlassOutlineStyle.hidden
                        ? GlassOutlineStyle.glare
                        : cfg.glassOutlineStyle,
                    borderRadius: stageRadius,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    child: SingleChildScrollView(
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
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    SolarIcon(
                                      hasVideoStage ? 'video' : 'calls',
                                      size: 14,
                                      color: p.accent,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      hasVideoStage ? 'Video Call' : 'Voice Call',
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.85),
                                        fontSize: 12.0,
                                        fontWeight: FontWeight.w500,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              CallSignalBars(bars: call.signalBars, palette: p.isDark ? p : ExteraPalette.night),
                              const Spacer(),
                              if (call.emojiFingerprint.isNotEmpty) ...<Widget>[
                                CallFingerprintPill(
                                  emojis: call.emojiFingerprint,
                                  palette: p.isDark ? p : ExteraPalette.night,
                                  expanded: _showFingerprintInfo,
                                  onTap: () => setState(
                                    () => _showFingerprintInfo =
                                        !_showFingerprintInfo,
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              _HeaderIconButton(
                                palette: ExteraPalette.night,
                                icon: 'settings_sounds',
                                tooltip: 'Audio & Devices',
                                onTap: () {
                                  if (!_showAudioPrefs) {
                                    widget.store.loadMediaDevices();
                                  }
                                  setState(
                                    () => _showAudioPrefs = !_showAudioPrefs,
                                  );
                                },
                              ),
                              const SizedBox(width: 6),
                              _HeaderIconButton(
                                palette: ExteraPalette.night,
                                icon: 'minimize',
                                tooltip: 'Minimize',
                                onTap: () => Navigator.of(context).pop(),
                              ),
                            ],
                          ),
                          if (_showFingerprintInfo &&
                              call.emojiFingerprint.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 12),
                            CallFingerprintBanner(
                              emojis: call.emojiFingerprint,
                              palette: ExteraPalette.night,
                              fontFamily: fontFamily,
                              description:
                                  'If these four emoji match on $peerDisplayName\'s screen, this call is end-to-end encrypted.',
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (hasVideoStage)
                            _buildVideoStage(call, p, cfg, fontFamily, ringColor)
                          else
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
                          Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                peerDisplayName,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 19.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  _statusLabel(call),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: call.state == 'active'
                                        ? const Color(0xFF42D68A)
                                        : Colors.white.withValues(alpha: 0.78),
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              if (call.screenSharing && !hasVideoStage) ...<Widget>[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2EA44F)
                                        .withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'Sharing Screen',
                                    style: TextStyle(
                                      color: const Color(0xFF63E6A1),
                                      fontSize: 11.2,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.065),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    SolarIcon(
                                      _volume <= 0.5 ? 'mute' : 'unmute',
                                      size: 16,
                                      color: Colors.white70,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Playback Volume',
                                        style: TextStyle(
                                          color: Colors.white,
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
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ],
                                ),
                                ExteraM3Slider(
                                  palette: ExteraPalette.night,
                                  value: _volume,
                                  min: 0.0,
                                  max: 200.0,
                                  md3: cfg.md3Controls,
                                  onChanged: (v) {
                                    final rounded = v.round().clamp(0, 200);
                                    setState(
                                      () => _volume = v.clamp(0.0, 200.0),
                                    );
                                    if (rounded != _lastSentVolume) {
                                      _lastSentVolume = rounded;
                                      widget.store.callSetVolume(rounded);
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                          if (_showAudioPrefs) ...<Widget>[
                            const SizedBox(height: 10),
                            ExteraSectionCard(
                              palette: ExteraPalette.night,
                              margin: EdgeInsets.zero,
                              radius: 16,
                              dividerIndent: 54,
                              children: <Widget>[
                                Builder(
                                  builder: (rowCtx) => ExteraSettingsRow(
                                    palette: ExteraPalette.night,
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
                                      p: ExteraPalette.night,
                                      cfg: cfg,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                                Builder(
                                  builder: (rowCtx) => ExteraSettingsRow(
                                    palette: ExteraPalette.night,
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
                                      p: ExteraPalette.night,
                                      cfg: cfg,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                                Builder(
                                  builder: (rowCtx) => ExteraSettingsRow(
                                    palette: ExteraPalette.night,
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
                                      p: ExteraPalette.night,
                                      cfg: cfg,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                                ExteraSettingsRow(
                                  palette: ExteraPalette.night,
                                  fontFamily: fontFamily,
                                  icon: 'settings_sounds',
                                  title: 'Noise Suppression',
                                  subtitle:
                                      'Reduce background microphone noise',
                                  switchValue: _noiseSuppression,
                                  md3Controls: cfg.md3Controls,
                                  transitionMode: cfg.transitionMode,
                                  onSwitchChanged: (v) =>
                                      _updateAudioPrefs(noiseSuppression: v),
                                ),
                                ExteraSettingsRow(
                                  palette: ExteraPalette.night,
                                  fontFamily: fontFamily,
                                  icon: 'settings_sounds',
                                  title: 'Audio Ducking',
                                  subtitle: 'Lower other audio while speaking',
                                  switchValue: _audioDucking,
                                  md3Controls: cfg.md3Controls,
                                  transitionMode: cfg.transitionMode,
                                  onSwitchChanged: (v) =>
                                      _updateAudioPrefs(audioDucking: v),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 18),
                          Wrap(
                            alignment: WrapAlignment.spaceEvenly,
                            spacing: 8,
                            runSpacing: 10,
                            children: <Widget>[
                              if (isIncomingPending) ...<Widget>[
                                _CallActionCircle(
                                  palette: ExteraPalette.night,
                                  fontFamily: fontFamily,
                                  color: const Color(0xFF2EA44F),
                                  iconColor: Colors.white,
                                  icon: 'calls',
                                  label: 'Answer',
                                  onTap: () => widget.store.callAction('answer'),
                                ),
                                _CallActionCircle(
                                  palette: ExteraPalette.night,
                                  fontFamily: fontFamily,
                                  color: Colors.white.withValues(alpha: 0.14),
                                  iconColor: Colors.white,
                                  icon: 'minimize',
                                  label: 'Minimize',
                                  onTap: () => Navigator.of(context).pop(),
                                ),
                                _CallActionCircle(
                                  palette: ExteraPalette.night,
                                  fontFamily: fontFamily,
                                  color: const Color(0xFFE5484D),
                                  iconColor: Colors.white,
                                  iconWidget: const CallHangUpIcon(
                                    size: 21,
                                    color: Colors.white,
                                  ),
                                  label: 'Decline',
                                  onTap: () => widget.store.callAction('hangup'),
                                ),
                              ] else ...<Widget>[
                                _CallActionCircle(
                                  palette: ExteraPalette.night,
                                  fontFamily: fontFamily,
                                  color: call.muted
                                      ? p.accent
                                      : Colors.white.withValues(alpha: 0.14),
                                  iconColor:
                                      call.muted ? p.onAccent : Colors.white,
                                  icon: call.muted ? 'mute' : 'mic',
                                  label: call.muted ? 'Unmute' : 'Mute',
                                  onTap: () =>
                                      widget.store.callAction('toggle_mute'),
                                ),
                                _CallActionCircle(
                                  palette: ExteraPalette.night,
                                  fontFamily: fontFamily,
                                  color: call.cameraSharing
                                      ? p.accent
                                      : Colors.white.withValues(alpha: 0.14),
                                  iconColor: call.cameraSharing
                                      ? p.onAccent
                                      : Colors.white,
                                  icon: 'video',
                                  label: call.cameraSharing
                                      ? 'Camera On'
                                      : 'Camera',
                                  onTap: () => widget.store
                                      .callToggleCamera(!call.cameraSharing),
                                ),
                                _CallActionCircle(
                                  palette: ExteraPalette.night,
                                  fontFamily: fontFamily,
                                  color: call.screenSharing
                                      ? const Color(0xFF2EA44F)
                                      : Colors.white.withValues(alpha: 0.14),
                                  iconColor: Colors.white,
                                  icon: 'devices',
                                  label: call.screenSharing
                                      ? 'Stop Share'
                                      : 'Share',
                                  onTap: () => _onToggleScreenShare(call),
                                ),
                                _CallActionCircle(
                                  palette: ExteraPalette.night,
                                  fontFamily: fontFamily,
                                  color: Colors.white.withValues(alpha: 0.14),
                                  iconColor: Colors.white,
                                  icon: 'minimize',
                                  label: 'Minimize',
                                  onTap: () => Navigator.of(context).pop(),
                                ),
                                _CallActionCircle(
                                  palette: ExteraPalette.night,
                                  fontFamily: fontFamily,
                                  color: const Color(0xFFE5484D),
                                  iconColor: Colors.white,
                                  iconWidget: const CallHangUpIcon(
                                    size: 21,
                                    color: Colors.white,
                                  ),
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
                ),
              ),
            ),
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
    final baseR = size.width * 0.33;
    final maxR = math.min(size.width, size.height) * 0.5;

    for (var i = 0; i < 3; i++) {
      final t = (progress + i / 3.0) % 1.0;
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
      child: ExteraSpringTap(
        pressScale: 0.93,
        onTap: widget.onTap,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedContainer(
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 110),
          ),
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
    );
  }
}

class _CallActionCircle extends StatefulWidget {
  const _CallActionCircle({
    required this.palette,
    required this.fontFamily,
    required this.color,
    required this.iconColor,
    this.icon,
    this.iconWidget,
    required this.label,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final Color color;
  final Color iconColor;
  final String? icon;
  final Widget? iconWidget;
  final String label;
  final VoidCallback onTap;

  @override
  State<_CallActionCircle> createState() => _CallActionCircleState();
}

class _CallActionCircleState extends State<_CallActionCircle> {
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
        width: 68,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedContainer(
              duration: ExteraMotion.duration(
                context,
                const Duration(milliseconds: 110),
              ),
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: widget.iconWidget ??
                  SolarIcon(
                    widget.icon ?? 'calls',
                    size: 20,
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
