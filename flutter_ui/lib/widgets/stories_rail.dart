import 'dart:async';

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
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
  @override
  void initState() {
    super.initState();
    widget.store.loadStories();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final sources = store.storySources;
        if (sources.isEmpty) {
          return const SizedBox.shrink();
        }
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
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
            itemCount: prefixCount + sources.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              if (index == 0) {
                return _RailActionItem(
                  icon: 'add',
                  label: 'New Story',
                  palette: p,
                  avatarCorners: config.avatarCorners,
                  fontFamily: fontFamily,
                  highlight: true,
                  onTap: () => StoryComposerModal.show(context, store),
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
              final src = sources[index - prefixCount];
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
              Text(
                _firstName(src.name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: hasUnread ? p.textPrimary : p.textSecondary,
                  fontSize: 11.2,
                  fontWeight: hasUnread ? FontWeight.w500 : FontWeight.w400,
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

  @override
  void initState() {
    super.initState();
    final selfId = widget.store.session.selfId;
    if (selfId != 0) {
      widget.store.loadStoryArchive(selfId);
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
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
      listenable: widget.store,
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
                            selfId: selfId,
                            item: item,
                            palette: p,
                            fontFamily: fontFamily,
                            onTap: () {
                              if (selfId != 0) {
                                showStoryViewerDialog(context, store, selfId);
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
  final int selfId;
  final StoryItem item;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onToggleProfile;
  final VoidCallback onDelete;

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
                child: PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  color: p.elevatedBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  onSelected: (v) {
                    switch (v) {
                      case 'pin':
                        onTogglePin();
                      case 'profile':
                        onToggleProfile();
                      case 'delete':
                        onDelete();
                    }
                  },
                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'pin',
                      child: Row(
                        children: <Widget>[
                          SolarIcon(
                            item.pinned ? 'unpin' : 'pin',
                            size: 16,
                            color: p.textPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.pinned ? 'Unpin' : 'Pin to Profile',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.0,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'profile',
                      child: Row(
                        children: <Widget>[
                          SolarIcon(
                            'save',
                            size: 16,
                            color: p.textPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.inProfile
                                ? 'Remove from Profile'
                                : 'Save to Profile',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.0,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'delete',
                      child: Row(
                        children: <Widget>[
                          SolarIcon('delete', size: 16, color: p.danger),
                          const SizedBox(width: 8),
                          Text(
                            'Delete',
                            style: TextStyle(
                              color: p.danger,
                              fontSize: 13.0,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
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
