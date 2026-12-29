part of '../group_call_modal.dart';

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
                    ValueListenableBuilder<TextureSlot?>(
                      valueListenable:
                          TextureRegistry.instance.slotFor('frame:$streamKey'),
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
  final String? fontFamily;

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
                          final roundedVol =
                              (clamped * 100).round().clamp(0, 20000);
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
                          label: part.mutedByMe
                              ? 'Unmute Locally'
                              : 'Mute Locally',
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
    const baseHalf = 21.0;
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
