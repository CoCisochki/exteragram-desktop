import 'dart:async';

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'peer_avatar.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';
import 'story_composer_modal.dart';
import 'story_viewer_dialog.dart';

class StoriesRail extends StatefulWidget {
  const StoriesRail({
    super.key,
    required this.store,
  });

  final ChatStore store;

  @override
  State<StoriesRail> createState() => _StoriesRailState();
}

class _StoriesRailState extends State<StoriesRail> {
  final ValueNotifier<int> _stealthTick = ValueNotifier<int>(0);
  late StoryStealthState _lastStealth;

  void _onStoreChange() {
    final next = widget.store.storyStealthState;
    if (!identical(next, _lastStealth)) {
      _lastStealth = next;
      _stealthTick.value++;
    }
  }

  @override
  void initState() {
    super.initState();
    _lastStealth = widget.store.storyStealthState;
    widget.store.addListener(_onStoreChange);
    widget.store.loadStories();
  }

  @override
  void didUpdateWidget(covariant StoriesRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChange);
      _lastStealth = widget.store.storyStealthState;
      widget.store.addListener(_onStoreChange);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChange);
    _stealthTick.dispose();
    super.dispose();
  }

  String _initialsFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return 'M';
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0].characters.first}${parts[1].characters.first}'
          .toUpperCase();
    }
    return trimmed.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.store.dialogsTick,
        widget.store.shellTick,
        _stealthTick,
      ]),
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final selfId = store.session.selfId;
        StorySourceItem? selfSource;
        if (selfId != 0) {
          for (final s in store.storySources) {
            if (s.peerId == selfId) {
              selfSource = s;
              break;
            }
          }
        }
        final otherSources = store.storySources
            .where((s) => selfId == 0 || s.peerId != selfId)
            .toList(growable: false);
        final stealth = store.storyStealthState;
        final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final stealthActive = stealth != null && stealth.activeUntil > nowSec;
        const prefixCount = 2;

        return Container(
          height: 82,
          decoration: config.dividerStyle == DividerStyle.line
              ? BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72),
                      width: 0.75,
                    ),
                  ),
                )
              : null,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            itemCount: prefixCount + otherSources.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              if (index == 0) {
                return _MyStoryTile(
                  store: store,
                  selfId: selfId,
                  selfName: store.session.selfName,
                  selfColorIndex: store.session.selfColorIndex,
                  selfInitials: selfSource?.initials ??
                      _initialsFor(store.session.selfName),
                  selfSource: selfSource,
                  palette: p,
                  avatarCorners: config.avatarCorners,
                  fontFamily: fontFamily,
                  onOpenViewer: selfSource != null && selfId != 0
                      ? () => showStoryViewerDialog(context, store, selfId)
                      : null,
                  onCompose: () => StoryComposerModal.show(context, store),
                );
              }
              if (index == 1) {
                return _RailActionItem(
                  icon: stealthActive ? 'incognito' : 'archive',
                  label: stealthActive ? 'Stealth' : 'Archive',
                  palette: p,
                  avatarCorners: config.avatarCorners,
                  fontFamily: fontFamily,
                  highlight: stealthActive,
                  onTap: () => StoryArchiveModal.show(context, store),
                );
              }
              final src = otherSources[index - prefixCount];
              return _StoryAvatarItem(
                source: src,
                store: store,
                palette: p,
                avatarCorners: config.avatarCorners,
                fontFamily: fontFamily,
                onTap: () => showStoryViewerDialog(context, store, src.peerId),
              );
            },
          ),
        );
      },
    );
  }
}

class _MyStoryTile extends StatefulWidget {
  const _MyStoryTile({
    required this.store,
    required this.selfId,
    required this.selfName,
    required this.selfColorIndex,
    required this.selfInitials,
    required this.selfSource,
    required this.palette,
    required this.avatarCorners,
    required this.fontFamily,
    required this.onOpenViewer,
    required this.onCompose,
  });

  final ChatStore store;
  final int selfId;
  final String selfName;
  final int selfColorIndex;
  final String selfInitials;
  final StorySourceItem? selfSource;
  final ExteraPalette palette;
  final double avatarCorners;
  final String fontFamily;
  final VoidCallback? onOpenViewer;
  final VoidCallback onCompose;

  @override
  State<_MyStoryTile> createState() => _MyStoryTileState();
}

class _MyStoryTileState extends State<_MyStoryTile> {
  bool _hovered = false;
  bool _pressed = false;

  static const double _ringSize = 50.0;
  static const double _avatarSize = 42.0;
  static const double _itemWidth = 58.0;

  double _radiusFor(double size) {
    if (widget.avatarCorners >= 28.0) {
      return size / 2.0;
    }
    return widget.avatarCorners.clamp(0.0, 28.0) * size / 56.0;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final hasStory = widget.selfSource != null;
    final hasUnread = (widget.selfSource?.unreadCount ?? 0) > 0;
    final outerRadius = _radiusFor(_ringSize);
    final innerGapSize = _avatarSize + 4.0;
    final innerGapRadius = _radiusFor(innerGapSize);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onOpenViewer ?? widget.onCompose,
        onSecondaryTap: widget.onCompose,
        child: SizedBox(
          width: _itemWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedScale(
                scale: _pressed ? 0.93 : (_hovered ? 1.04 : 1.0),
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOutCubic,
                child: SizedBox(
                  width: _ringSize,
                  height: _ringSize,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Container(
                        width: _ringSize,
                        height: _ringSize,
                        padding: EdgeInsets.all(hasUnread ? 2.0 : 0.8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(outerRadius),
                          gradient: hasUnread
                              ? LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    p.accent,
                                    const Color(0xFF42D6A4),
                                  ],
                                )
                              : null,
                          border: hasUnread
                              ? null
                              : Border.all(
                                  color: hasStory
                                      ? p.accent.withValues(alpha: 0.55)
                                      : p.divider.withValues(alpha: 0.45),
                                  width: 1.4,
                                ),
                        ),
                        child: Container(
                          width: innerGapSize,
                          height: innerGapSize,
                          padding: const EdgeInsets.all(2.0),
                          decoration: BoxDecoration(
                            color: p.windowBg,
                            borderRadius: BorderRadius.circular(innerGapRadius),
                          ),
                          child: widget.selfId != 0
                              ? PeerAvatar(
                                  size: _avatarSize,
                                  colorIndex: widget.selfColorIndex,
                                  initials: widget.selfInitials,
                                  store: widget.store,
                                  peerId: widget.selfId,
                                  hasAvatar: widget.selfSource?.hasAvatar ?? true,
                                  avatarCorners: widget.avatarCorners,
                                )
                              : Container(
                                  decoration: BoxDecoration(
                                    color: p.accent.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(
                                      _radiusFor(_avatarSize),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: SolarIcon(
                                    'profile',
                                    size: 20,
                                    color: p.accent,
                                  ),
                                ),
                        ),
                      ),
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onCompose,
                          child: Container(
                            width: 19,
                            height: 19,
                            decoration: BoxDecoration(
                              color: p.accent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: p.windowBg,
                                width: 2.0,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: SolarIcon(
                              'add',
                              size: 11,
                              color: p.onAccent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'My Story',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: hasStory ? p.textPrimary : p.textSecondary,
                  fontSize: 11.2,
                  fontWeight: hasStory ? FontWeight.w500 : FontWeight.w400,
                  height: 1.18,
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

class _RailActionItem extends StatefulWidget {
  const _RailActionItem({
    required this.icon,
    required this.label,
    required this.palette,
    required this.avatarCorners,
    required this.fontFamily,
    required this.highlight,
    required this.onTap,
  });

  final String icon;
  final String label;
  final ExteraPalette palette;
  final double avatarCorners;
  final String fontFamily;
  final bool highlight;
  final VoidCallback onTap;

  @override
  State<_RailActionItem> createState() => _RailActionItemState();
}

class _RailActionItemState extends State<_RailActionItem> {
  bool _hovered = false;
  bool _pressed = false;

  static const double _size = 50.0;
  static const double _itemWidth = 58.0;

  double _radiusFor(double size) {
    if (widget.avatarCorners >= 28.0) {
      return size / 2.0;
    }
    return widget.avatarCorners.clamp(0.0, 28.0) * size / 56.0;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final radius = _radiusFor(_size);
    final bg = widget.highlight
        ? p.accent.withValues(alpha: _hovered ? 0.22 : 0.14)
        : (p.isDark
            ? Colors.white.withValues(alpha: _hovered ? 0.11 : 0.06)
            : Colors.black.withValues(alpha: _hovered ? 0.09 : 0.05));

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
          width: _itemWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedScale(
                scale: _pressed ? 0.93 : (_hovered ? 1.04 : 1.0),
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOutCubic,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: _size,
                  height: _size,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(
                      color: widget.highlight
                          ? p.accent.withValues(alpha: 0.45)
                          : p.divider.withValues(alpha: 0.45),
                      width: 1.2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon(
                    widget.icon,
                    size: 21,
                    color: widget.highlight ? p.accent : p.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: widget.highlight ? p.accent : p.textSecondary,
                  fontSize: 11.2,
                  fontWeight:
                      widget.highlight ? FontWeight.w500 : FontWeight.w400,
                  height: 1.18,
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

class _StoryAvatarItem extends StatefulWidget {
  const _StoryAvatarItem({
    required this.source,
    required this.store,
    required this.palette,
    required this.avatarCorners,
    required this.fontFamily,
    required this.onTap,
  });

  final StorySourceItem source;
  final ChatStore store;
  final ExteraPalette palette;
  final double avatarCorners;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_StoryAvatarItem> createState() => _StoryAvatarItemState();
}

class _StoryAvatarItemState extends State<_StoryAvatarItem> {
  bool _hovered = false;
  bool _pressed = false;

  static const double _ringSize = 50.0;
  static const double _avatarSize = 42.0;
  static const double _itemWidth = 58.0;

  double _radiusFor(double size) {
    if (widget.avatarCorners >= 28.0) {
      return size / 2.0;
    }
    return widget.avatarCorners.clamp(0.0, 28.0) * size / 56.0;
  }

  String _firstName(String fullName) {
    final trimmed = fullName.trim();
    if (trimmed.isEmpty) {
      return 'Story';
    }
    final spaceIdx = trimmed.indexOf(RegExp(r'\s'));
    return spaceIdx > 0 ? trimmed.substring(0, spaceIdx) : trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final src = widget.source;
    final p = widget.palette;
    final hasUnread = src.unreadCount > 0;
    final outerRadius = _radiusFor(_ringSize);
    final innerGapSize = _avatarSize + 4.0;
    final innerGapRadius = _radiusFor(innerGapSize);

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
          width: _itemWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedScale(
                scale: _pressed ? 0.93 : (_hovered ? 1.04 : 1.0),
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOutCubic,
                child: Container(
                  width: _ringSize,
                  height: _ringSize,
                  padding: EdgeInsets.all(hasUnread ? 2.0 : 0.5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(outerRadius),
                    gradient: hasUnread
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              p.accent,
                              const Color(0xFF42D6A4),
                            ],
                          )
                        : null,
                    border: hasUnread
                        ? null
                        : Border.all(
                            color: p.textMuted.withValues(alpha: 0.42),
                            width: 1.5,
                          ),
                  ),
                  child: Container(
                    width: innerGapSize,
                    height: innerGapSize,
                    padding: const EdgeInsets.all(2.0),
                    decoration: BoxDecoration(
                      color: p.windowBg,
                      borderRadius: BorderRadius.circular(innerGapRadius),
                    ),
                    child: PeerAvatar(
                      size: _avatarSize,
                      colorIndex: src.colorIndex,
                      initials: src.initials,
                      store: widget.store,
                      peerId: src.peerId,
                      hasAvatar: src.hasAvatar,
                      avatarCorners: widget.avatarCorners,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(
                  children: buildAppleEmojiSpans(
                    _firstName(src.name),
                    style: TextStyle(
                      color: hasUnread ? p.textPrimary : p.textSecondary,
                      fontSize: 11.2,
                      fontWeight: hasUnread ? FontWeight.w500 : FontWeight.w400,
                      height: 1.18,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _ArchiveTab { archive, saved }

class StoryArchiveModal extends StatefulWidget {
  const StoryArchiveModal({
    super.key,
    required this.store,
  });

  final ChatStore store;

  static Future<void> show(BuildContext context, ChatStore store) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => StoryArchiveModal(store: store),
    );
  }

  @override
  State<StoryArchiveModal> createState() => _StoryArchiveModalState();
}

class _StoryArchiveModalState extends State<StoryArchiveModal> {
  _ArchiveTab _tab = _ArchiveTab.archive;
  Timer? _tick;
  bool _tickerEnabled = true;
  final ValueNotifier<int> _storyStateTick = ValueNotifier<int>(0);
  late List<StoryItem> _lastArchive;
  late List<StoryItem> _lastSavedProfile;
  late StoryStealthState _lastStealth;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.of(context);
  }

  void _onStoreChange() {
    final s = widget.store;
    if (!identical(s.storyArchive, _lastArchive) ||
        !identical(s.storySavedProfile, _lastSavedProfile) ||
        !identical(s.storyStealthState, _lastStealth)) {
      _lastArchive = s.storyArchive;
      _lastSavedProfile = s.storySavedProfile;
      _lastStealth = s.storyStealthState;
      _storyStateTick.value++;
    }
  }

  @override
  void initState() {
    super.initState();
    _lastArchive = widget.store.storyArchive;
    _lastSavedProfile = widget.store.storySavedProfile;
    _lastStealth = widget.store.storyStealthState;
    widget.store.addListener(_onStoreChange);
    final selfId = widget.store.session.selfId;
    if (selfId != 0) {
      widget.store.loadStoryArchive(selfId);
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_tickerEnabled) {
        return;
      }
      final stealth = widget.store.storyStealthState;
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (stealth.activeUntil >= nowSec || stealth.cooldownUntil >= nowSec) {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant StoryArchiveModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChange);
      _lastArchive = widget.store.storyArchive;
      _lastSavedProfile = widget.store.storySavedProfile;
      _lastStealth = widget.store.storyStealthState;
      widget.store.addListener(_onStoreChange);
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    widget.store.removeListener(_onStoreChange);
    _storyStateTick.dispose();
    super.dispose();
  }

  String _formatRemaining(int seconds) {
    if (seconds <= 0) {
      return '0s';
    }
    final m = seconds ~/ 60;
    final s = seconds % 60;
    if (m >= 60) {
      final h = m ~/ 60;
      final remM = m % 60;
      return '${h}h ${remM}m';
    }
    return '${m}m ${s.toString().padLeft(2, '0')}s';
  }

  Future<void> _deleteStory(int selfId, StoryItem item) async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      title: 'Delete Story',
      message: 'Delete this story permanently?',
      confirmLabel: 'Delete',
      destructive: true,
      fontFamily: fontFamily,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.storyAction(selfId, item.id, 'delete');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.store.dialogsTick,
        widget.store.shellTick,
        _storyStateTick,
      ]),
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final cfg = store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final selfId = store.session.selfId;
        final stealth = store.storyStealthState;
        final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final activeRem =
            stealth != null ? (stealth.activeUntil - nowSec) : 0;
        final cooldownRem =
            stealth != null ? (stealth.cooldownUntil - nowSec) : 0;
        final stealthActive = activeRem > 0;
        final onCooldown = !stealthActive && cooldownRem > 0;

        final items = _tab == _ArchiveTab.archive
            ? store.storyArchive
            : store.storySavedProfile;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Story Archive & Stealth',
          width: 500,
          maxHeight: 650,
          fontFamily: fontFamily,
          headerActions: <Widget>[
            Tooltip(
              message: 'New Story',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Navigator.of(context).pop();
                    StoryComposerModal.show(context, store);
                  },
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: SolarIcon('add', size: 18, color: p.accent),
                  ),
                ),
              ),
            ),
          ],
          child: Column(
            children: <Widget>[
              Container(
                margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: p.settingsCard,
                  borderRadius: BorderRadius.circular(cfg.sectionRadius),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: (stealthActive
                                    ? const Color(0xFF2EA44F)
                                    : p.accent)
                                .withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: SolarIcon(
                            'incognito',
                            size: 18,
                            color: stealthActive
                                ? const Color(0xFF2EA44F)
                                : p.accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                stealthActive
                                    ? 'Stealth Mode Active · ${_formatRemaining(activeRem)}'
                                    : 'Stealth Mode',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 14.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                stealthActive
                                    ? 'Your story views are hidden.'
                                    : (onCooldown
                                        ? 'Available again in ${_formatRemaining(cooldownRem)}'
                                        : 'Hide your views for 25 minutes and erase recent views.'),
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.2,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (!stealthActive) ...<Widget>[
                      const SizedBox(height: 10),
                      ExteraPrimaryButton(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'incognito',
                        height: 38,
                        label: onCooldown
                            ? 'Cooldown (${_formatRemaining(cooldownRem)})'
                            : 'Enable Stealth Mode',
                        onTap: onCooldown ? null : store.activateStoryStealth,
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: ExteraPillSelector<_ArchiveTab>(
                  palette: p,
                  fontFamily: fontFamily,
                  value: _tab,
                  onChanged: (next) => setState(() => _tab = next),
                  options: <({_ArchiveTab value, String label})>[
                    (
                      value: _ArchiveTab.archive,
                      label: 'Archive (${store.storyArchive.length})',
                    ),
                    (
                      value: _ArchiveTab.saved,
                      label: 'Saved (${store.storySavedProfile.length})',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SolarIcon(
                              _tab == _ArchiveTab.archive ? 'archive' : 'save',
                              size: 34,
                              color: p.textMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _tab == _ArchiveTab.archive
                                  ? 'No archived stories yet'
                                  : 'No stories saved to profile',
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
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 0.68,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return _ArchiveStoryTile(
                            store: store,
                            config: cfg,
                            selfId: selfId,
                            item: item,
                            palette: p,
                            fontFamily: fontFamily,
                            onTap: () {
                              if (selfId != 0) {
                                showStoryViewerDialog(
                                  context,
                                  store,
                                  selfId,
                                  initialStoryId: item.id,
                                  archiveStories: items,
                                );
                              }
                            },
                            onTogglePin: () => store.storyAction(
                              selfId,
                              item.id,
                              item.pinned ? 'unpin' : 'pin',
                            ),
                            onToggleProfile: () => store.storyAction(
                              selfId,
                              item.id,
                              item.inProfile
                                  ? 'remove_profile'
                                  : 'save_profile',
                            ),
                            onDelete: () => _deleteStory(selfId, item),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ArchiveStoryTile extends StatelessWidget {
  const _ArchiveStoryTile({
    required this.store,
    required this.config,
    required this.selfId,
    required this.item,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
    required this.onTogglePin,
    required this.onToggleProfile,
    required this.onDelete,
  });

  final ChatStore store;
  final ExteraConfig config;
  final int selfId;
  final StoryItem item;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onToggleProfile;
  final VoidCallback onDelete;

  Future<void> _openMenu(BuildContext btnCtx) async {
    final box = btnCtx.findRenderObject() as RenderBox?;
    final anchor = box != null
        ? box.localToGlobal(Offset(box.size.width, box.size.height))
        : const Offset(300, 240);
    final choice = await showExteraGlassMenu<String>(
      context: btnCtx,
      anchorGlobal: anchor,
      palette: palette,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: fontFamily,
      width: 204.0,
      options: <({String value, String label, bool selected, String? icon})>[
        (
          value: 'pin',
          label: item.pinned ? 'Unpin' : 'Pin to Profile',
          selected: item.pinned,
          icon: item.pinned ? 'unpin' : 'pin',
        ),
        (
          value: 'profile',
          label: item.inProfile ? 'Remove from Profile' : 'Save to Profile',
          selected: item.inProfile,
          icon: 'save',
        ),
        const (
          value: 'delete',
          label: 'Delete',
          selected: false,
          icon: 'delete',
        ),
      ],
    );
    switch (choice) {
      case 'pin':
        onTogglePin();
      case 'profile':
        onToggleProfile();
      case 'delete':
        onDelete();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0E131B),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: p.divider.withValues(alpha: 0.35),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (selfId != 0)
                ValueListenableBuilder<int>(
                  valueListenable: store.storyMediaNotifier(selfId, item.id),
                  builder: (context, _, __) {
                    final bytes = store.storyMediaFor(selfId, item.id);
                    if (bytes != null) {
                      return Image.memory(
                        bytes,
                        cacheWidth: 320,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      );
                    }
                    return Center(
                      child: SolarIcon(
                        item.isVideo ? 'video' : 'photo',
                        size: 24,
                        color: Colors.white54,
                      ),
                    );
                  },
                ),
              Positioned(
                top: 6,
                left: 6,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (item.pinned)
                      Container(
                        padding: const EdgeInsets.all(4),
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xA6070A10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: SolarIcon('pin', size: 12, color: p.accent),
                      ),
                    if (item.isVideo)
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xA6070A10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const SolarIcon(
                          'video',
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                top: 6,
                right: 6,
                child: Builder(
                  builder: (btnCtx) => MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openMenu(btnCtx),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xA6070A10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const SolarIcon(
                          'more',
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(7, 14, 7, 6),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: <Color>[
                        Color(0xCC06080D),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      const SolarIcon('eye', size: 12, color: Colors.white70),
                      const SizedBox(width: 4),
                      Text(
                        '${item.views}',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.2,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
