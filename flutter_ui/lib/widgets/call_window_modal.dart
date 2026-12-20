import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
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
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => _CallWindowModal(store: store),
  );
}

Future<ScreenSourceItem?> showScreenSourcePickerModal(
  BuildContext context,
  ChatStore store,
) {
  store.loadScreenSources();
  return showDialog<ScreenSourceItem>(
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
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final sources = widget.store.screenSources;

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
              onTap: () => widget.store.loadScreenSources(),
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
                    children: <Widget>[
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
                          fontFamilyFallback: ExteraTypography.fallbackChain,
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
  bool _showFingerprintInfo = false;
  bool _showAudioPrefs = false;
  bool _noiseSuppression = true;
  bool _audioDucking = true;
  Offset? _pipOffset;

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
    _noiseSuppression = call.noiseSuppression;
    _audioDucking = call.audioDucking;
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
              ValueListenableBuilder<int>(
                valueListenable: widget.store.streamFrameNotifier('call:in'),
                builder: (context, _, __) {
                  final remoteFrame = widget.store.streamFrameFor('call:in');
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
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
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
                        child: ValueListenableBuilder<int>(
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
        widget.store.streamFrameFor('call:out') != null;
    final ringColor =
        call.state == 'active' ? const Color(0xFF2EA44F) : p.accent;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: hasVideoStage ? 620 : 410),
        child: GlassSurface(
          palette: p,
          baseColor: p.settingsCard,
          surfaceStyle: cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
              ? GlassSurfaceStyle.frosted
              : cfg.glassSurfaceStyle,
          outlineStyle: cfg.glassOutlineStyle,
          borderRadius: BorderRadius.circular(26),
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
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.05),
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
                              color: p.textSecondary,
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
                    CallSignalBars(bars: call.signalBars, palette: p),
                    const Spacer(),
                    if (call.emojiFingerprint.isNotEmpty) ...<Widget>[
                      CallFingerprintPill(
                        emojis: call.emojiFingerprint,
                        palette: p,
                        expanded: _showFingerprintInfo,
                        onTap: () => setState(
                          () => _showFingerprintInfo = !_showFingerprintInfo,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    _HeaderIconButton(
                      palette: p,
                      icon: 'settings_sounds',
                      tooltip: 'Audio Preferences',
                      onTap: () =>
                          setState(() => _showAudioPrefs = !_showAudioPrefs),
                    ),
                    const SizedBox(width: 6),
                    _HeaderIconButton(
                      palette: p,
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
                    palette: p,
                    fontFamily: fontFamily,
                    description:
                        'If these four emoji match on ${call.peerName.isNotEmpty ? call.peerName : "your peer"}\'s screen, this call is end-to-end encrypted.',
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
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
                    if (call.screenSharing && !hasVideoStage) ...<Widget>[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2EA44F).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Sharing Screen',
                          style: TextStyle(
                            color: const Color(0xFF2EA44F),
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
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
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
                if (_showAudioPrefs) ...<Widget>[
                  const SizedBox(height: 10),
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: 16,
                    dividerIndent: 54,
                    children: <Widget>[
                      ExteraSettingsRow(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'mic',
                        title: 'Noise Suppression',
                        subtitle: 'Reduce background microphone noise',
                        switchValue: _noiseSuppression,
                        md3Controls: cfg.md3Controls,
                        transitionMode: cfg.transitionMode,
                        onSwitchChanged: (v) =>
                            _updateAudioPrefs(noiseSuppression: v),
                      ),
                      ExteraSettingsRow(
                        palette: p,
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
                        color: call.screenSharing
                            ? const Color(0xFF2EA44F)
                            : p.searchBg,
                        iconColor:
                            call.screenSharing ? Colors.white : p.textPrimary,
                        icon: 'devices',
                        label: call.screenSharing ? 'Stop Share' : 'Share',
                        onTap: () => _onToggleScreenShare(call),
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
          width: 68,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AnimatedScale(
                scale: _pressed ? 0.93 : 1.0,
                duration: const Duration(milliseconds: 90),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: bg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon(
                    widget.icon,
                    size: 20,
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
                  fontSize: 11.4,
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
