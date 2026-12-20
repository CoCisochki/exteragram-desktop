import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import 'peer_avatar.dart';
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
            itemCount: sources.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final src = sources[index];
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
