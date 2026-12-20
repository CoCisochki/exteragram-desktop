import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

Future<void> showGroupCallModal(BuildContext context, ChatStore store) {
  if (!store.groupCallState.active) {
    return Future<void>.value();
  }
  return showDialog<void>(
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

class _GroupCallModalState extends State<_GroupCallModal> {
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    if (!widget.store.groupCallState.active) {
      _closeIfNeeded();
      return;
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

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: title,
      width: 440,
      maxHeight: 620,
      fontFamily: fontFamily,
      headerActions: <Widget>[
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
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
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
                if (gc.cameraSharing)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SolarIcon('video', size: 13, color: p.accent),
                        const SizedBox(width: 5),
                        Text(
                          'Camera On',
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
                : Container(
                    margin: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: p.settingsCard,
                      borderRadius: BorderRadius.circular(cfg.sectionRadius),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: gc.participants.length,
                      separatorBuilder: (_, __) => Padding(
                        padding: const EdgeInsets.only(left: 68),
                        child: ColoredBox(
                          color: dividerColor,
                          child: const SizedBox(
                            width: double.infinity,
                            height: 0.75,
                          ),
                        ),
                      ),
                      itemBuilder: (context, index) {
                        final part = gc.participants[index];
                        return _ParticipantRow(
                          participant: part,
                          store: widget.store,
                          palette: p,
                          avatarCorners: cfg.avatarCorners,
                          fontFamily: fontFamily,
                          canManage: gc.canManage,
                          onToggleMute: () {
                            widget.store.groupCallAction(
                              'mute_participant',
                              extra: <String, dynamic>{
                                'peerId': '${part.peerId}',
                                'mute': !part.muted,
                              },
                            );
                          },
                        );
                      },
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          ColoredBox(
            color: dividerColor,
            child: const SizedBox(width: double.infinity, height: 0.75),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    _GroupControlButton(
                      palette: p,
                      fontFamily: fontFamily,
                      size: 48,
                      iconSize: 20,
                      color: gc.cameraSharing ? p.accent : p.searchBg,
                      iconColor: gc.cameraSharing ? p.onAccent : p.textPrimary,
                      icon: 'video',
                      label: gc.cameraSharing ? 'Camera On' : 'Camera',
                      onTap: () => widget.store.groupCallAction('toggle_camera'),
                    ),
                    _GroupControlButton(
                      palette: p,
                      fontFamily: fontFamily,
                      size: 62,
                      iconSize: 25,
                      color: micSpec.bg,
                      iconColor: micSpec.fg,
                      icon: micSpec.icon,
                      label: micSpec.label,
                      onTap: () => widget.store.groupCallAction(micSpec.action),
                    ),
                    _GroupControlButton(
                      palette: p,
                      fontFamily: fontFamily,
                      size: 48,
                      iconSize: 20,
                      color: const Color(0xFFE5484D),
                      iconColor: Colors.white,
                      icon: 'close',
                      label: 'Leave',
                      onTap: () => widget.store.groupCallAction('hangup'),
                    ),
                  ],
                ),
                if (gc.canManage) ...<Widget>[
                  const SizedBox(height: 12),
                  ExteraDangerButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'End for All',
                    icon: 'delete',
                    height: 38,
                    onTap: _confirmEndForAll,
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
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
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
            width: 38,
            height: 38,
            child: Center(
              child: SolarIcon(icon, size: 18, color: palette.textPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

class _ParticipantRow extends StatefulWidget {
  const _ParticipantRow({
    required this.participant,
    required this.store,
    required this.palette,
    required this.avatarCorners,
    required this.fontFamily,
    required this.canManage,
    required this.onToggleMute,
  });

  final GroupCallParticipantItem participant;
  final ChatStore store;
  final ExteraPalette palette;
  final double avatarCorners;
  final String? fontFamily;
  final bool canManage;
  final VoidCallback onToggleMute;

  @override
  State<_ParticipantRow> createState() => _ParticipantRowState();
}

class _ParticipantRowState extends State<_ParticipantRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final part = widget.participant;
    final speakingColor = const Color(0xFF2EA44F);

    final String statusText;
    final Color statusColor;
    if (part.speaking) {
      statusText = 'Speaking';
      statusColor = speakingColor;
    } else if (part.raisedHand) {
      statusText = 'Hand raised';
      statusColor = p.accent;
    } else if (part.muted) {
      statusText = 'Muted';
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: <Widget>[
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(outerRadius),
                border: Border.all(
                  color: part.speaking ? speakingColor : Colors.transparent,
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
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    part.name.isNotEmpty ? part.name : 'Participant',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    statusText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 12.2,
                      fontWeight:
                          part.speaking ? FontWeight.w600 : FontWeight.w400,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
            ),
            if (part.raisedHand) ...<Widget>[
              SolarIcon('stop_hand', size: 17, color: p.accent),
              const SizedBox(width: 8),
            ],
            if (widget.canManage)
              Tooltip(
                message: part.muted ? 'Unmute participant' : 'Mute participant',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onToggleMute,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: part.muted
                            ? p.searchBg
                            : speakingColor.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        part.muted ? 'mute' : 'mic',
                        size: 16,
                        color: part.muted ? p.textSecondary : speakingColor,
                      ),
                    ),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: SolarIcon(
                  part.muted ? 'mute' : 'mic',
                  size: 17,
                  color: part.speaking ? speakingColor : p.textMuted,
                ),
              ),
          ],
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
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final double size;
  final double iconSize;
  final Color color;
  final Color iconColor;
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_GroupControlButton> createState() => _GroupControlButtonState();
}

class _GroupControlButtonState extends State<_GroupControlButton> {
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
          width: 92,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AnimatedScale(
                scale: _pressed ? 0.93 : 1.0,
                duration: const Duration(milliseconds: 90),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    color: bg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon(
                    widget.icon,
                    size: widget.iconSize,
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
                  fontSize: 11.8,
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
