part of '../story_viewer_dialog.dart';

class _StoryStageCard extends StatelessWidget {
  const _StoryStageCard({
    required this.store,
    required this.peerId,
    required this.peerHasAvatar,
    required this.palette,
    required this.config,
    required this.glassPalette,
    required this.glassBaseColor,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.fontFamily,
    required this.avatarCorners,
    required this.newLoadingStyle,
    required this.peerName,
    required this.peerColorIndex,
    required this.peerInitials,
    required this.timeLabel,
    required this.stories,
    required this.currentIndex,
    required this.currentStory,
    required this.transitionDirection,
    required this.progressListenable,
    required this.videoFraction,
    required this.videoState,
    required this.paused,
    required this.isOwner,
    required this.canReply,
    required this.replyController,
    required this.replyFocusNode,
    required this.replySentBanner,
    required this.chosenReaction,
    required this.quickReactions,
    required this.onTapPrev,
    required this.onTapNext,
    required this.onHoldChanged,
    required this.onMenuOpenChanged,
    required this.onTogglePause,
    required this.onToggleMute,
    required this.onClose,
    this.onTapAuthor,
    required this.onReact,
    required this.onSendReply,
    required this.onOpenViews,
    this.onRepost,
    required this.onMenuAction,
    required this.formatCount,
  });

  final ChatStore store;
  final int peerId;
  final bool peerHasAvatar;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ExteraPalette glassPalette;
  final Color glassBaseColor;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final String fontFamily;
  final double avatarCorners;
  final bool newLoadingStyle;
  final String peerName;
  final int peerColorIndex;
  final String peerInitials;
  final String timeLabel;
  final List<StoryItem> stories;
  final int currentIndex;
  final StoryItem? currentStory;
  final int transitionDirection;
  final Animation<double> progressListenable;
  final double? videoFraction;
  final StoryVideoState? videoState;
  final bool paused;
  final bool isOwner;
  final bool canReply;
  final TextEditingController replyController;
  final FocusNode replyFocusNode;
  final bool replySentBanner;
  final String chosenReaction;
  final List<String> quickReactions;
  final VoidCallback onTapPrev;
  final VoidCallback onTapNext;
  final ValueChanged<bool> onHoldChanged;
  final ValueChanged<bool> onMenuOpenChanged;
  final VoidCallback onTogglePause;
  final VoidCallback? onToggleMute;
  final VoidCallback onClose;
  final VoidCallback? onTapAuthor;
  final ValueChanged<String> onReact;
  final VoidCallback onSendReply;
  final VoidCallback onOpenViews;
  final VoidCallback? onRepost;
  final ValueChanged<String> onMenuAction;
  final String Function(int) formatCount;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(24);
    final story = currentStory;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x88000000),
            blurRadius: 36,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: CustomPaint(
          foregroundPainter: GlassRimPainter(
            borderRadius: borderRadius,
            outlineStyle: outlineStyle,
            isDark: true,
          ),
          child: ColoredBox(
            color: const Color(0xFF0C1016),
            child: LayoutBuilder(
              builder: (context, box) {
                return Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Positioned.fill(
                      child: ClipRect(
                        child: AnimatedSwitcher(
                          duration: ExteraMotion.duration(
                            context,
                            ExteraSprings.snappyDuration,
                          ),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeOutCubic,
                          layoutBuilder: (currentChild, previousChildren) =>
                              Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              for (final prev in previousChildren)
                                IgnorePointer(child: prev),
                              if (currentChild != null) currentChild,
                            ],
                          ),
                          transitionBuilder: (child, animation) {
                            final activeKey =
                                ValueKey<String>('$peerId:${story?.id ?? 0}');
                            final dir = transitionDirection < 0 ? -1.0 : 1.0;
                            final isIncoming = child.key == activeKey &&
                                animation.status != AnimationStatus.reverse;
                            final beginOffset = isIncoming
                                ? Offset(0.10 * dir, 0)
                                : Offset(-0.10 * dir, 0);
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: beginOffset,
                                  end: Offset.zero,
                                ).animate(animation),
                                child: child,
                              ),
                            );
                          },
                          child: KeyedSubtree(
                            key: ValueKey<String>('$peerId:${story?.id ?? 0}'),
                            child: _buildMediaBody(story),
                          ),
                        ),
                      ),
                    ),

                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTapUp: (details) {
                          if (replyFocusNode.hasFocus) {
                            replyFocusNode.unfocus();
                            return;
                          }
                          if (details.localPosition.dx < box.maxWidth * 0.32) {
                            onTapPrev();
                          } else {
                            onTapNext();
                          }
                        },
                        onLongPressStart: (_) => onHoldChanged(true),
                        onLongPressEnd: (_) => onHoldChanged(false),
                        onLongPressCancel: () => onHoldChanged(false),
                        child: const SizedBox.expand(),
                      ),
                    ),

                    if (story != null && story.areas.isNotEmpty)
                      ..._buildInteractiveAreas(context, story, box),

                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 112,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Colors.black.withValues(alpha: 0.72),
                                Colors.black.withValues(alpha: 0.30),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      height: 210,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: <Color>[
                                Colors.black.withValues(alpha: 0.86),
                                Colors.black.withValues(alpha: 0.40),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    Positioned(
                      top: 12,
                      left: 14,
                      right: 14,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _SegmentedStoryProgressBar(
                            segmentCount: math.max(1, stories.length),
                            currentIndex: currentIndex,
                            progress: progressListenable,
                            overrideFraction: videoFraction,
                            videoDurationMs: videoState?.durationMs ?? 0,
                            videoPlaying: videoState?.playing ?? false,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: MouseRegion(
                                  cursor: onTapAuthor != null
                                      ? SystemMouseCursors.click
                                      : MouseCursor.defer,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: onTapAuthor,
                                    child: Row(
                                      children: <Widget>[
                                        PeerAvatar(
                                          size: 34,
                                          colorIndex: peerColorIndex,
                                          initials: peerInitials,
                                          store: store,
                                          peerId: peerId,
                                          hasAvatar: peerHasAvatar,
                                          avatarCorners: avatarCorners,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              Text.rich(
                                                TextSpan(
                                                  children:
                                                      buildAppleEmojiSpans(
                                                    peerName,
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 13.8,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      height: 1.2,
                                                      fontFamily: fontFamily,
                                                      fontFamilyFallback:
                                                          ExteraTypography
                                                              .fallbackChain,
                                                    ),
                                                  ),
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              if (timeLabel
                                                  .isNotEmpty) ...<Widget>[
                                                const SizedBox(height: 1),
                                                Text(
                                                  paused
                                                      ? '$timeLabel · Paused'
                                                      : timeLabel,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: Colors.white
                                                        .withValues(
                                                      alpha: 0.74,
                                                    ),
                                                    fontSize: 11.8,
                                                    height: 1.2,
                                                    fontFamily: fontFamily,
                                                    fontFamilyFallback:
                                                        ExteraTypography
                                                            .fallbackChain,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (onToggleMute != null) ...<Widget>[
                                const SizedBox(width: 6),
                                _StoryGlassIconButton(
                                  palette: glassPalette,
                                  baseColor: glassBaseColor,
                                  surfaceStyle: surfaceStyle,
                                  outlineStyle: outlineStyle,
                                  icon: (videoState?.muted ?? false)
                                      ? 'mute'
                                      : 'unmute',
                                  tooltip: (videoState?.muted ?? false)
                                      ? 'Unmute'
                                      : 'Mute',
                                  onTap: onToggleMute!,
                                ),
                              ],
                              const SizedBox(width: 6),
                              _StoryGlassIconButton(
                                palette: glassPalette,
                                baseColor: glassBaseColor,
                                surfaceStyle: surfaceStyle,
                                outlineStyle: outlineStyle,
                                icon: paused ? 'play' : 'pause',
                                tooltip: paused
                                    ? 'Resume (Space)'
                                    : 'Pause (Space)',
                                onTap: onTogglePause,
                              ),
                              if (story != null) ...<Widget>[
                                const SizedBox(width: 6),
                                _StoryMenuButton(
                                  palette: glassPalette,
                                  config: config,
                                  baseColor: glassBaseColor,
                                  surfaceStyle: surfaceStyle,
                                  outlineStyle: outlineStyle,
                                  story: story,
                                  isOwner: isOwner,
                                  fontFamily: fontFamily,
                                  onMenuOpenChanged: onMenuOpenChanged,
                                  onSelected: onMenuAction,
                                ),
                              ],
                              const SizedBox(width: 6),
                              _StoryGlassIconButton(
                                palette: glassPalette,
                                baseColor: glassBaseColor,
                                surfaceStyle: surfaceStyle,
                                outlineStyle: outlineStyle,
                                icon: 'close',
                                tooltip: 'Close (Esc)',
                                onTap: onClose,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    if (story != null)
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 14,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            if (story.caption.isNotEmpty) ...<Widget>[
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxHeight: 100),
                                child: GlassSurface(
                                  palette: glassPalette,
                                  baseColor: glassBaseColor,
                                  surfaceStyle: surfaceStyle,
                                  outlineStyle: outlineStyle,
                                  borderRadius: BorderRadius.circular(16),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 8,
                                  ),
                                  child: SingleChildScrollView(
                                    child: Text(
                                      story.caption,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.2,
                                        height: 1.35,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            if (replySentBanner)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Align(
                                  alignment: Alignment.center,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xCC2EA44F),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(
                                      'Reply sent',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.0,
                                        fontWeight: FontWeight.w500,
                                        fontFamily: fontFamily,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Row(
                              children: <Widget>[
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: onOpenViews,
                                  child: MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GlassSurface(
                                      palette: glassPalette,
                                      baseColor: glassBaseColor,
                                      surfaceStyle: surfaceStyle,
                                      outlineStyle: outlineStyle,
                                      borderRadius: BorderRadius.circular(18),
                                      height: 36,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          SolarIcon(
                                            'eye',
                                            size: 16,
                                            color: Colors.white
                                                .withValues(alpha: 0.86),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            formatCount(story.views),
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.6,
                                              fontWeight: FontWeight.w500,
                                              fontFamily: fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (onRepost != null) ...<Widget>[
                                  const SizedBox(width: 6),
                                  _StoryGlassIconButton(
                                    palette: glassPalette,
                                    baseColor: glassBaseColor,
                                    surfaceStyle: surfaceStyle,
                                    outlineStyle: outlineStyle,
                                    icon: 'forward',
                                    tooltip: 'Repost Story',
                                    onTap: onRepost!,
                                  ),
                                ],
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: GlassSurface(
                                        palette: glassPalette,
                                        baseColor: glassBaseColor,
                                        surfaceStyle: surfaceStyle,
                                        outlineStyle: outlineStyle,
                                        borderRadius:
                                            BorderRadius.circular(20),
                                        height: 36,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            for (final emoji in quickReactions)
                                              _ReactionPillButton(
                                                emoji: emoji,
                                                selected:
                                                    chosenReaction == emoji,
                                                accentColor: palette.accent,
                                                onTap: () => onReact(emoji),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (canReply) ...<Widget>[
                              const SizedBox(height: 8),
                              GlassSurface(
                                palette: glassPalette,
                                baseColor: glassBaseColor,
                                surfaceStyle: surfaceStyle,
                                outlineStyle: outlineStyle,
                                borderRadius: BorderRadius.circular(20),
                                height: 40,
                                padding: const EdgeInsets.only(
                                  left: 14,
                                  right: 6,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Stack(
                                        alignment: Alignment.centerLeft,
                                        children: <Widget>[
                                          ListenableBuilder(
                                            listenable: replyController,
                                            builder: (_, __) {
                                              if (replyController
                                                  .text.isNotEmpty) {
                                                return const SizedBox.shrink();
                                              }
                                              return IgnorePointer(
                                                child: Text(
                                                  'Reply to story...',
                                                  style: TextStyle(
                                                    color: Colors.white
                                                        .withValues(
                                                      alpha: 0.56,
                                                    ),
                                                    fontSize: 13.2,
                                                    fontFamily: fontFamily,
                                                    fontFamilyFallback:
                                                        ExteraTypography
                                                            .fallbackChain,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          EditableText(
                                            controller: replyController,
                                            focusNode: replyFocusNode,
                                            onSubmitted: (_) => onSendReply(),
                                            textInputAction:
                                                TextInputAction.send,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13.2,
                                              fontFamily: fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                            cursorColor: palette.accent,
                                            backgroundCursorColor:
                                                Colors.transparent,
                                            selectionColor: palette.accent
                                                .withValues(alpha: 0.35),
                                          ),
                                        ],
                                      ),
                                    ),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: onSendReply,
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.click,
                                        child: Container(
                                          width: 30,
                                          height: 30,
                                          decoration: BoxDecoration(
                                            color: palette.accent,
                                            shape: BoxShape.circle,
                                          ),
                                          alignment: Alignment.center,
                                          child: SolarIcon(
                                            'send',
                                            size: 14,
                                            color: palette.onAccent,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
