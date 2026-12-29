import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/controllers/texture_registry.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_custom_emoji.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

part 'story_viewer_parts/story_viewer_actions.dart';
part 'story_viewer_parts/story_viewer_stage.dart';
part 'story_viewer_parts/story_viewer_stage_media.dart';
part 'story_viewer_parts/story_viewer_dialogs.dart';
part 'story_viewer_parts/story_viewer_controls.dart';

Future<void> showStoryViewerDialog(
  BuildContext context,
  ChatStore store,
  int peerId, {
  int? initialStoryId,
  List<StoryItem>? archiveStories,
}) {
  final enabled = ExteraMotion.animationsEnabled(context);

  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close story viewer',
    barrierColor: const Color(0xA605070B),
    transitionDuration: enabled ? ExteraSprings.snappyDuration : Duration.zero,
    reverseTransitionDuration:
        enabled ? ExteraSprings.dismissDuration : Duration.zero,
    builder: (_) => _StoryViewerDialog(
      store: store,
      initialPeerId: peerId,
      initialStoryId: initialStoryId,
      archiveStories: archiveStories,
    ),
    transitionBuilder: (_, animation, __, child) {
      if (!enabled) {
        return child;
      }
      final isClosing = animation.status == AnimationStatus.reverse;
      final curved = CurvedAnimation(
        parent: animation,
        curve: isClosing ? Curves.easeIn : ExteraSprings.snappy,
      );
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: isClosing ? Curves.easeIn : Curves.easeOutCubic,
        ),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _StoryViewerDialog extends StatefulWidget {
  const _StoryViewerDialog({
    required this.store,
    required this.initialPeerId,
    this.initialStoryId,
    this.archiveStories,
  });

  final ChatStore store;
  final int initialPeerId;
  final int? initialStoryId;
  final List<StoryItem>? archiveStories;

  @override
  State<_StoryViewerDialog> createState() => _StoryViewerDialogState();
}

class _StoryViewerDialogState extends State<_StoryViewerDialog>
    with SingleTickerProviderStateMixin {
  static const Duration _storyDuration = Duration(seconds: 5);
  static const List<String> _quickReactions = <String>[
    '❤️',
    '🔥',
    '👍',
    '😍',
    '👏',
  ];

  final FocusNode _focusNode = FocusNode();
  final FocusNode _replyFocus = FocusNode();
  final TextEditingController _replyCtrl = TextEditingController();
  late final AnimationController _progressCtrl;

  late int _currentPeerId;
  int _initializedPeerId = 0;
  int _index = 0;
  int _storyTransitionDir = 1;
  String _activeStoryKey = '';
  bool _manualPaused = false;
  bool _holdPaused = false;
  bool _modalOverlayPaused = false;
  bool _replySentBanner = false;
  Timer? _replySentTimer;

  int _openedVideoPeerId = 0;
  int _openedVideoStoryId = 0;
  String _completedVideoKey = '';

  final Set<String> _markedReadKeys = <String>{};
  final Map<String, String> _optimisticReactions = <String, String>{};
  ValueListenable<int>? _activeMediaNotifier;

  bool get _isPaused =>
      _manualPaused ||
      _holdPaused ||
      _modalOverlayPaused ||
      _replyFocus.hasFocus;

  @override
  void initState() {
    super.initState();
    _currentPeerId = widget.initialPeerId;
    _progressCtrl = AnimationController(
      vsync: this,
      duration: _storyDuration,
    )..addStatusListener(_onProgressStatus);
    _replyFocus.addListener(_onReplyFocusChanged);
    widget.store.addListener(_onStoreChanged);
    if (widget.archiveStories == null) {
      widget.store.openPeerStories(_currentPeerId);
    }
    _syncPeerState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _closeOpenedVideo();
    _replySentTimer?.cancel();
    _replyFocus.removeListener(_onReplyFocusChanged);
    _replyFocus.dispose();
    _replyCtrl.dispose();
    _activeMediaNotifier?.removeListener(_onStoryMediaLoaded);
    _activeMediaNotifier = null;
    widget.store.removeListener(_onStoreChanged);
    _progressCtrl.removeStatusListener(_onProgressStatus);
    _progressCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _setState(VoidCallback fn) => setState(fn);

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final store = widget.store;
            final p = store.palette;
            final config = store.config;
            final fontFamily = ExteraTypography.fontFamily(config.fontMode);

            final glassPalette = p.isDark ? p : ExteraPalette.night;
            final glassBaseColor =
                p.isDark ? p.elevatedBg : const Color(0xFF1C2129);
            final glassSurfaceStyle =
                config.glassSurfaceStyle == GlassSurfaceStyle.solid
                    ? GlassSurfaceStyle.frosted
                    : config.glassSurfaceStyle;
            final outlineStyle =
                config.glassOutlineStyle == GlassOutlineStyle.hidden
                    ? GlassOutlineStyle.glare
                    : config.glassOutlineStyle;

            final stories = _activeStories();
            final safeIndex = stories.isEmpty
                ? 0
                : _index.clamp(0, stories.length - 1);
            final StoryItem? currentStory =
                stories.isNotEmpty ? stories[safeIndex] : null;
            final peer = _resolvePeerMeta(store);
            final timeLabel = currentStory != null
                ? _formatRelativeTime(currentStory.date)
                : '';
            final storyKey = currentStory != null
                ? '$_currentPeerId:${currentStory.id}'
                : '';
            final chosenReaction = currentStory != null
                ? (_optimisticReactions[storyKey] ?? currentStory.sentEmoji)
                : '';

            final isOwner = currentStory != null &&
                (currentStory.canDelete ||
                    (_currentPeerId != 0 &&
                        _currentPeerId == store.session.selfId));
            final canReply = _currentPeerId != 0 &&
                _currentPeerId != store.session.selfId &&
                currentStory != null;

            final vs = store.storyVideoState;
            final activeVideoState = (currentStory != null &&
                    currentStory.isVideo &&
                    vs != null &&
                    vs.peerId == _currentPeerId &&
                    vs.storyId == currentStory.id)
                ? vs
                : null;
            final double? videoFraction = (activeVideoState != null &&
                    activeVideoState.durationMs > 0)
                ? (activeVideoState.positionMs / activeVideoState.durationMs)
                    .clamp(0.0, 1.0)
                : null;
            final videoPaused = activeVideoState != null
                ? !activeVideoState.playing
                : _isPaused;
            final effectivePaused =
                currentStory != null && currentStory.isVideo
                    ? videoPaused
                    : _isPaused;

            final canGoPrev = safeIndex > 0 || _hasPeerOffset(store, -1);
            final canGoNext =
                (stories.isNotEmpty && safeIndex < stories.length - 1) ||
                    _hasPeerOffset(store, 1);

            final allowStaticBlur =
                PerformanceController.instance.policy.allowStaticBlur;
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Positioned.fill(
                  child: ClipRect(
                    child: exteraOptionalBlur(
                      enabled: allowStaticBlur,
                      sigmaX: 20.0,
                      sigmaY: 20.0,
                      tileMode: TileMode.clamp,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(context).pop(),
                        child: ColoredBox(
                          color: allowStaticBlur
                              ? const Color(0xB8070A10)
                              : const Color(0xEB070A10),
                        ),
                      ),
                    ),
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final showSideArrows = constraints.maxWidth >= 620.0;
                    final showSiblingCards = constraints.maxWidth >= 900.0 &&
                        widget.archiveStories == null;
                    final maxCardHeight =
                        math.max(320.0, constraints.maxHeight - 40.0);
                    final sideReserve = showSideArrows ? 148.0 : 24.0;
                    final maxCardWidth = math.max(
                      280.0,
                      math.min(480.0, constraints.maxWidth - sideReserve),
                    );
                    final idealWidth = maxCardHeight * (9.0 / 16.0);
                    final cardWidth = idealWidth
                        .clamp(math.min(300.0, maxCardWidth), maxCardWidth)
                        .toDouble();
                    final cardHeight = math.min(
                      maxCardHeight,
                      cardWidth * (16.0 / 9.0),
                    );
                    final prevPeer =
                        showSiblingCards ? _peerSourceAtOffset(store, -1) : null;
                    final nextPeer =
                        showSiblingCards ? _peerSourceAtOffset(store, 1) : null;
                    final siblingW = (cardWidth * 0.54).clamp(150.0, 240.0);
                    final siblingH = siblingW * (16.0 / 9.0);
                    final centerX = constraints.maxWidth * 0.5;
                    final siblingGap = 28.0;

                    return Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        if (prevPeer != null &&
                            centerX - cardWidth * 0.5 - siblingGap - siblingW >
                                12.0)
                          Positioned(
                            left: centerX -
                                cardWidth * 0.5 -
                                siblingGap -
                                siblingW,
                            width: siblingW,
                            height: siblingH,
                            child: _SiblingStoryPreviewCard(
                              store: store,
                              source: prevPeer,
                              avatarCorners: config.avatarCorners,
                              fontFamily: fontFamily,
                              onTap: () => _switchPeerBy(-1, closeAtEnd: false),
                            ),
                          ),
                        if (nextPeer != null &&
                            centerX + cardWidth * 0.5 + siblingGap + siblingW <
                                constraints.maxWidth - 12.0)
                          Positioned(
                            left: centerX + cardWidth * 0.5 + siblingGap,
                            width: siblingW,
                            height: siblingH,
                            child: _SiblingStoryPreviewCard(
                              store: store,
                              source: nextPeer,
                              avatarCorners: config.avatarCorners,
                              fontFamily: fontFamily,
                              onTap: () => _switchPeerBy(1, closeAtEnd: false),
                            ),
                          ),
                        SizedBox(
                          width: cardWidth,
                          height: cardHeight,
                          child: _StoryStageCard(
                            store: store,
                            peerId: _currentPeerId,
                            peerHasAvatar: peer.hasAvatar,
                            palette: p,
                            config: config,
                            glassPalette: glassPalette,
                            glassBaseColor: glassBaseColor,
                            surfaceStyle: glassSurfaceStyle,
                            outlineStyle: outlineStyle,
                            fontFamily: fontFamily,
                            avatarCorners: config.avatarCorners,
                            newLoadingStyle: config.newLoadingStyle,
                            peerName: peer.name,
                            peerColorIndex: peer.colorIndex,
                            peerInitials: peer.initials,
                            timeLabel: timeLabel,
                            stories: stories,
                            currentIndex: safeIndex,
                            currentStory: currentStory,
                            transitionDirection: _storyTransitionDir,
                            progressListenable: _progressCtrl,
                            videoFraction: videoFraction,
                            videoState: activeVideoState,
                            paused: effectivePaused,
                            isOwner: isOwner,
                            canReply: canReply,
                            replyController: _replyCtrl,
                            replyFocusNode: _replyFocus,
                            replySentBanner: _replySentBanner,
                            chosenReaction: chosenReaction,
                            quickReactions: _quickReactions,
                            onTapPrev: () => _step(-1),
                            onTapNext: () => _step(1),
                            onHoldChanged: _setHoldPaused,
                            onMenuOpenChanged: _setMenuPaused,
                            onTogglePause: _toggleManualPause,
                            onToggleMute: currentStory != null &&
                                    currentStory.isVideo
                                ? () {
                                    final muted =
                                        activeVideoState?.muted ?? false;
                                    store.storyVideoControl(
                                      _currentPeerId,
                                      currentStory.id,
                                      muted ? 'unmute' : 'mute',
                                    );
                                  }
                                : null,
                            onClose: () => Navigator.of(context).pop(),
                            onTapAuthor: () {
                              final targetId = _currentPeerId;
                              if (targetId != 0) {
                                final wasPaused = _isPaused;
                                if (!wasPaused) {
                                  _setHoldPaused(true);
                                }
                                showPeerProfileModal(
                                  context,
                                  store,
                                  peerId: targetId,
                                ).then((_) {
                                  if (mounted && !wasPaused) {
                                    _setHoldPaused(false);
                                  }
                                });
                              }
                            },
                            onReact: (emoji) {
                              if (currentStory != null) {
                                _toggleReaction(currentStory, emoji);
                              }
                            },
                            onSendReply: () {
                              if (currentStory != null) {
                                _sendReply(currentStory);
                              }
                            },
                            onOpenViews: () {
                              if (currentStory != null) {
                                _openViewsSheet(currentStory);
                              }
                            },
                            onRepost: currentStory != null
                                ? () => _openRepostDialog(
                                      currentStory,
                                      peer.name,
                                    )
                                : null,
                            onMenuAction: (action) {
                              if (currentStory == null) {
                                return;
                              }
                              switch (action) {
                                case 'delete':
                                  _deleteCurrentStory(currentStory);
                                case 'save':
                                  unawaited(_saveCurrentStory(currentStory));
                                case 'copy_link':
                                  unawaited(_copyStoryLink(currentStory));
                                case 'stealth':
                                  store.activateStoryStealth();
                                  store.showToast('Stealth mode requested');
                                case 'report':
                                  unawaited(_openReportDialog(currentStory));
                                default:
                                  store.storyAction(
                                    _currentPeerId,
                                    currentStory.id,
                                    action,
                                  );
                              }
                            },
                            formatCount: _formatCount,
                          ),
                        ),
                        if (showSideArrows) ...<Widget>[
                          Positioned(
                            left: math.max(
                              16.0,
                              (constraints.maxWidth - cardWidth) * 0.5 - 64.0,
                            ),
                            child: _StoryNavPill(
                              palette: glassPalette,
                              baseColor: glassBaseColor,
                              surfaceStyle: glassSurfaceStyle,
                              outlineStyle: outlineStyle,
                              icon: 'back',
                              tooltip: 'Previous story (Left Arrow)',
                              enabled: canGoPrev,
                              onTap: () => _step(-1),
                            ),
                          ),
                          Positioned(
                            right: math.max(
                              16.0,
                              (constraints.maxWidth - cardWidth) * 0.5 - 64.0,
                            ),
                            child: _StoryNavPill(
                              palette: glassPalette,
                              baseColor: glassBaseColor,
                              surfaceStyle: glassSurfaceStyle,
                              outlineStyle: outlineStyle,
                              icon: 'chevron_right',
                              tooltip: 'Next story (Right Arrow)',
                              enabled: canGoNext,
                              onTap: () => _step(1),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
