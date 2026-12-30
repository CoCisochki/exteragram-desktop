part of '../story_viewer_dialog.dart';

extension _StoryStageCardMedia on _StoryStageCard {
  List<Widget> _buildInteractiveAreas(
    BuildContext context,
    StoryItem story,
    BoxConstraints box,
  ) {
    final widgets = <Widget>[];
    for (final area in story.areas) {
      final w = math.max(36.0, area.w * box.maxWidth);
      final h = math.max(28.0, area.h * box.maxHeight);
      final left = (area.x * box.maxWidth - w * 0.5)
          .clamp(8.0, math.max(8.0, box.maxWidth - w - 8.0))
          .toDouble();
      final top = (area.y * box.maxHeight - h * 0.5)
          .clamp(68.0, math.max(68.0, box.maxHeight - h - 120.0))
          .toDouble();

      final typeLower = area.type.toLowerCase();
      final isReaction =
          typeLower == 'reaction' || typeLower == 'suggested_reaction';
      final isChannel = area.peerId != 0 &&
          (typeLower.contains('channel') || typeLower.contains('post'));
      final isWeather = typeLower == 'weather';
      final isLocation = typeLower == 'location' || typeLower == 'venue';

      final String? iconName = isReaction
          ? null
          : (isChannel
              ? 'channel'
              : (isLocation ? 'external' : (isWeather ? null : 'link')));

      final areaLabel = area.title.isNotEmpty
          ? area.title
          : (isWeather
              ? '${area.temperatureC.toStringAsFixed(1)}°C'
              : (area.url.isNotEmpty
                  ? area.url
                  : (isReaction && area.count > 0 ? '${area.count}' : '')));

      widgets.add(
        Positioned(
          left: left,
          top: top,
          width: w,
          height: h,
          child: Transform.rotate(
            angle: area.rotation * math.pi / 180.0,
            child: Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (isReaction) {
                    final emoji =
                        area.emoji.isNotEmpty ? area.emoji : '❤️';
                    onReact(emoji);
                  } else if (area.peerId != 0) {
                    onClose();
                    store.openChat(area.peerId);
                    if (area.msgId != 0) {
                      store.jumpToMessage(area.peerId, area.msgId);
                    }
                  } else if (area.url.isNotEmpty) {
                    unawaited(openExternalUrl(area.url));
                  }
                },
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xB811161E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (area.emoji.isNotEmpty) ...<Widget>[
                          AppleEmojiGlyph(emoji: area.emoji, size: 16),
                          if (areaLabel.isNotEmpty) const SizedBox(width: 5),
                        ] else if (iconName != null) ...<Widget>[
                          SolarIcon(iconName, size: 14, color: Colors.white),
                          if (areaLabel.isNotEmpty) const SizedBox(width: 5),
                        ],
                        if (areaLabel.isNotEmpty)
                          Flexible(
                            child: Text(
                              areaLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.0,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return widgets;
  }

  Widget _buildMediaBody(StoryItem? story) {
    if (story == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExteraM3Loader(
              color: palette.accent,
              size: 38,
              enabled: newLoadingStyle,
            ),
            const SizedBox(height: 12),
            Text(
              'Loading story',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.76),
                fontSize: 12.8,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      );
    }

    if (story.isVideo) {
      return ValueListenableBuilder<TextureSlot?>(
        valueListenable: TextureRegistry.instance.slotFor('frame:story'),
        builder: (context, slot, _) {
          if (slot != null && slot.textureId > 0) {
            return FittedBox(
              fit: BoxFit.contain,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: slot.width.toDouble(),
                height: slot.height.toDouble(),
                child: Texture(
                  textureId: slot.textureId,
                  filterQuality: PerformanceController.instance.policy.isPotato
                      ? FilterQuality.low
                      : FilterQuality.medium,
                ),
              ),
            );
          }
          return ValueListenableBuilder<int>(
            valueListenable: store.streamFrameNotifier('story'),
            builder: (context, _, __) {
              final frame = store.streamFrameFor('story');
              if (frame != null) {
                return RawImage(
                  image: frame,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                );
              }
              return ValueListenableBuilder<int>(
                valueListenable: store.storyMediaNotifier(peerId, story.id),
                builder: (context, _, __) {
                  final mediaBytes = store.storyMediaFor(peerId, story.id);
                  return Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      if (mediaBytes != null)
                        Center(
                          child: Image.memory(
                            mediaBytes,
                            cacheWidth: 1280,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                            gaplessPlayback: true,
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                      Center(
                        child: ExteraM3Loader(
                          color: palette.accent,
                          size: 36,
                          enabled: newLoadingStyle,
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
      );
    }

    return ValueListenableBuilder<int>(
      valueListenable: store.storyMediaNotifier(peerId, story.id),
      builder: (context, _, __) {
        final mediaBytes = store.storyMediaFor(peerId, story.id);
        if (mediaBytes == null) {
          return Center(
            child: ExteraM3Loader(
              color: palette.accent,
              size: 38,
              enabled: newLoadingStyle,
            ),
          );
        }
        return Center(
          child: Image.memory(
            mediaBytes,
            cacheWidth: 1280,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => const ColoredBox(
              color: Color(0xFF10151E),
              child: SizedBox(width: 240, height: 240),
            ),
          ),
        );
      },
    );
  }
}

class _SiblingStoryPreviewCard extends StatefulWidget {
  const _SiblingStoryPreviewCard({
    required this.store,
    required this.source,
    required this.avatarCorners,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final StorySourceItem source;
  final double avatarCorners;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_SiblingStoryPreviewCard> createState() =>
      _SiblingStoryPreviewCardState();
}

class _SiblingStoryPreviewCardState extends State<_SiblingStoryPreviewCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final src = widget.source;
    final stories = widget.store.peerStoriesFor(src.peerId);
    final previewStory = stories.isNotEmpty ? stories.first : null;
    final borderRadius = BorderRadius.circular(20);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: _hovered ? 0.72 : 0.44,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            scale: _hovered ? 1.03 : 1.0,
            child: ClipRRect(
              borderRadius: borderRadius,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF10151E),
                  borderRadius: borderRadius,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    if (previewStory != null)
                      ValueListenableBuilder<int>(
                        valueListenable: widget.store
                            .storyMediaNotifier(src.peerId, previewStory.id),
                        builder: (_, __, ___) {
                          final bytes = widget.store
                              .storyMediaFor(src.peerId, previewStory.id);
                          if (bytes != null) {
                            return Image.memory(
                              bytes,
                              cacheWidth: 1280,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                              errorBuilder: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                      ),
                    const ColoredBox(color: Color(0x70070A10)),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: src.unreadCount > 0
                                      ? widget.store.palette.accent
                                      : Colors.white38,
                                  width: 2.0,
                                ),
                              ),
                              child: PeerAvatar(
                                size: 48,
                                colorIndex: src.colorIndex,
                                initials: src.initials,
                                store: widget.store,
                                peerId: src.peerId,
                                hasAvatar: src.hasAvatar,
                                avatarCorners: widget.avatarCorners,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text.rich(
                              TextSpan(
                                children: buildAppleEmojiSpans(
                                  src.name.isNotEmpty ? src.name : 'Story',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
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
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoryMenuButton extends StatelessWidget {
  const _StoryMenuButton({
    required this.palette,
    required this.config,
    required this.baseColor,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.story,
    required this.isOwner,
    required this.fontFamily,
    required this.onMenuOpenChanged,
    required this.onSelected,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final Color baseColor;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final StoryItem story;
  final bool isOwner;
  final String fontFamily;
  final ValueChanged<bool> onMenuOpenChanged;
  final ValueChanged<String> onSelected;

  Future<void> _openMenu(BuildContext btnCtx) async {
    final box = btnCtx.findRenderObject() as RenderBox?;
    final anchor = box != null
        ? box.localToGlobal(Offset(box.size.width, box.size.height))
        : const Offset(480, 120);
    onMenuOpenChanged(true);
    final options = isOwner
        ? <({String value, String label, bool selected, String? icon})>[
            (
              value: story.pinned ? 'unpin' : 'pin',
              label: story.pinned ? 'Unpin from Profile' : 'Pin to Profile',
              selected: story.pinned,
              icon: story.pinned ? 'unpin' : 'pin',
            ),
            (
              value: story.inProfile ? 'remove_profile' : 'save_profile',
              label: story.inProfile ? 'Remove from Profile' : 'Save to Profile',
              selected: story.inProfile,
              icon: 'save',
            ),
            const (
              value: 'save',
              label: 'Save',
              selected: false,
              icon: 'download',
            ),
            const (
              value: 'copy_link',
              label: 'Copy Link',
              selected: false,
              icon: 'link',
            ),
            const (
              value: 'delete',
              label: 'Delete Story',
              selected: false,
              icon: 'delete',
            ),
          ]
        : const <({String value, String label, bool selected, String? icon})>[
            (
              value: 'save',
              label: 'Save',
              selected: false,
              icon: 'download',
            ),
            (
              value: 'copy_link',
              label: 'Copy Link',
              selected: false,
              icon: 'link',
            ),
            (
              value: 'stealth',
              label: 'Stealth Mode',
              selected: false,
              icon: 'incognito',
            ),
            (
              value: 'report',
              label: 'Report',
              selected: false,
              icon: 'info',
            ),
          ];

    final choice = await showExteraGlassMenu<String>(
      context: btnCtx,
      anchorGlobal: anchor,
      palette: palette,
      surfaceStyle: surfaceStyle,
      outlineStyle: outlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: fontFamily,
      width: 214.0,
      options: options,
    );
    if (btnCtx.mounted) {
      onMenuOpenChanged(false);
    }
    if (choice != null) {
      onSelected(choice);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (btnCtx) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Tooltip(
          message: 'More options',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _openMenu(btnCtx),
            child: GlassSurface(
              palette: palette,
              baseColor: baseColor,
              surfaceStyle: surfaceStyle,
              outlineStyle: outlineStyle,
              borderRadius: BorderRadius.circular(18),
              width: 34,
              height: 34,
              child: const Center(
                child: SolarIcon('more', size: 17, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
