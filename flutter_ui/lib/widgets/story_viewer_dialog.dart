import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

Future<void> showStoryViewerDialog(
  BuildContext context,
  ChatStore store,
  int peerId,
) {
  final config = store.config;
  final duration = Material3Tokens.durationFor(
    config.transitionMode,
    springMs: 220,
    standardMs: 150,
  );
  final curve = Material3Tokens.curveFor(config.transitionMode);

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close story viewer',
    barrierColor: const Color(0xA605070B),
    transitionDuration: duration,
    pageBuilder: (dialogCtx, _, __) {
      return _StoryViewerDialog(
        store: store,
        initialPeerId: peerId,
      );
    },
    transitionBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(parent: animation, curve: curve);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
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
  });

  final ChatStore store;
  final int initialPeerId;

  @override
  State<_StoryViewerDialog> createState() => _StoryViewerDialogState();
}

class _StoryViewerDialogState extends State<_StoryViewerDialog>
    with SingleTickerProviderStateMixin {
  static const Duration _storyDuration = Duration(seconds: 5);
  static const List<String> _quickReactions = <String>[
    '❤',
    '🔥',
    '👍',
    '😍',
    '👏',
  ];

  final FocusNode _focusNode = FocusNode();
  late final AnimationController _progressCtrl;

  late int _currentPeerId;
  int _initializedPeerId = 0;
  int _index = 0;
  String _activeStoryKey = '';
  bool _manualPaused = false;
  bool _holdPaused = false;

  final Set<String> _markedReadKeys = <String>{};
  final Map<String, String> _optimisticReactions = <String, String>{};
  ValueListenable<int>? _activeMediaNotifier;

  bool get _isPaused => _manualPaused || _holdPaused;

  @override
  void initState() {
    super.initState();
    _currentPeerId = widget.initialPeerId;
    _progressCtrl = AnimationController(
      vsync: this,
      duration: _storyDuration,
    )..addStatusListener(_onProgressStatus);
    widget.store.addListener(_onStoreChanged);
    widget.store.openPeerStories(_currentPeerId);
    _syncPeerState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _activeMediaNotifier?.removeListener(_onStoryMediaLoaded);
    _activeMediaNotifier = null;
    widget.store.removeListener(_onStoreChanged);
    _progressCtrl.removeStatusListener(_onProgressStatus);
    _progressCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onStoryMediaLoaded() {
    if (!mounted) {
      return;
    }
    _syncPeerState();
  }

  void _bindMediaNotifier(int peerId, int storyId) {
    final next = (peerId != 0 && storyId > 0)
        ? widget.store.storyMediaNotifier(peerId, storyId)
        : null;
    if (!identical(_activeMediaNotifier, next)) {
      _activeMediaNotifier?.removeListener(_onStoryMediaLoaded);
      _activeMediaNotifier = next;
      _activeMediaNotifier?.addListener(_onStoryMediaLoaded);
    }
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    _syncPeerState();
  }

  void _onProgressStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      _step(1);
    }
  }

  void _syncPeerState() {
    final stories = widget.store.peerStoriesFor(_currentPeerId);
    if (stories.isEmpty) {
      _progressCtrl.stop();
      _progressCtrl.value = 0.0;
      _activeStoryKey = '';
      return;
    }

    var nextIndex = _index;
    if (_initializedPeerId != _currentPeerId) {
      _initializedPeerId = _currentPeerId;
      final firstUnread = stories.indexWhere((s) => s.unread);
      nextIndex = firstUnread >= 0 ? firstUnread : 0;
    } else if (nextIndex >= stories.length) {
      nextIndex = stories.length - 1;
    } else if (nextIndex < 0) {
      nextIndex = 0;
    }

    if (nextIndex != _index) {
      _index = nextIndex;
    }

    final story = stories[_index];
    final key = '$_currentPeerId:${story.id}';
    _bindMediaNotifier(_currentPeerId, story.id);

    // Clear optimistic override once backend reflects the chosen reaction.
    final optimistic = _optimisticReactions[key];
    if (optimistic != null && story.sentEmoji == optimistic) {
      _optimisticReactions.remove(key);
    }

    final cfg = widget.store.config;
    final ghostSuppress = cfg.ayuGhostEnabled && cfg.ayuDontReadMessages;
    if (!ghostSuppress && _markedReadKeys.add(key)) {
      widget.store.markStoryRead(_currentPeerId, story.id);
    }

    final hasMedia =
        widget.store.storyMediaFor(_currentPeerId, story.id) != null;
    if (_activeStoryKey != key) {
      _activeStoryKey = key;
      _progressCtrl.stop();
      _progressCtrl.value = 0.0;
      if (!_isPaused && hasMedia) {
        _progressCtrl.forward(from: 0.0);
      }
    } else if (!_isPaused &&
        hasMedia &&
        !_progressCtrl.isAnimating &&
        _progressCtrl.status != AnimationStatus.completed) {
      _progressCtrl.forward();
    }
  }

  void _step(int delta) {
    final stories = widget.store.peerStoriesFor(_currentPeerId);
    if (stories.isEmpty) {
      _switchPeerBy(delta > 0 ? 1 : -1, closeAtEnd: delta > 0);
      return;
    }

    final nextIndex = _index + delta;
    if (nextIndex >= 0 && nextIndex < stories.length) {
      setState(() {
        _index = nextIndex;
        _activeStoryKey = '';
      });
      _syncPeerState();
      return;
    }

    if (nextIndex >= stories.length) {
      _switchPeerBy(1, closeAtEnd: true);
    } else {
      _switchPeerBy(-1, closeAtEnd: false);
    }
  }

  void _switchPeerBy(int peerDelta, {required bool closeAtEnd}) {
    final sources = widget.store.storySources;
    final srcIdx = sources.indexWhere((s) => s.peerId == _currentPeerId);
    final nextSrcIdx = srcIdx >= 0 ? srcIdx + peerDelta : -1;
    if (nextSrcIdx >= 0 && nextSrcIdx < sources.length) {
      final nextPeerId = sources[nextSrcIdx].peerId;
      _progressCtrl.stop();
      _progressCtrl.value = 0.0;
      setState(() {
        _currentPeerId = nextPeerId;
        _initializedPeerId = 0;
        _index = 0;
        _activeStoryKey = '';
      });
      widget.store.openPeerStories(nextPeerId);
      _syncPeerState();
      return;
    }

    if (closeAtEnd) {
      if (mounted) {
        Navigator.of(context).pop();
      }
      return;
    }

    _progressCtrl.stop();
    _progressCtrl.value = 0.0;
    if (!_isPaused && widget.store.peerStoriesFor(_currentPeerId).isNotEmpty) {
      _progressCtrl.forward(from: 0.0);
    }
  }

  void _toggleManualPause() {
    setState(() {
      _manualPaused = !_manualPaused;
    });
    _applyPauseState();
  }

  void _setHoldPaused(bool held) {
    if (_holdPaused == held) {
      return;
    }
    setState(() {
      _holdPaused = held;
    });
    _applyPauseState();
  }

  void _applyPauseState() {
    if (_isPaused) {
      _progressCtrl.stop();
    } else {
      final stories = widget.store.peerStoriesFor(_currentPeerId);
      if (stories.isNotEmpty) {
        final safeIdx = _index.clamp(0, stories.length - 1);
        final hasMedia = widget.store.storyMediaFor(
              _currentPeerId,
              stories[safeIdx].id,
            ) !=
            null;
        if (hasMedia) {
          _progressCtrl.forward();
        }
      }
    }
  }

  void _toggleReaction(StoryItem story, String emoji) {
    final key = '$_currentPeerId:${story.id}';
    final current = _optimisticReactions[key] ?? story.sentEmoji;
    final next = current == emoji ? '' : emoji;
    setState(() {
      _optimisticReactions[key] = next;
    });
    widget.store.reactStory(_currentPeerId, story.id, next);
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) {
        Navigator.of(context).pop();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _step(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) {
        _toggleManualPause();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  ({String name, int colorIndex, String initials, bool hasAvatar})
      _resolvePeerMeta(ChatStore store) {
    for (final src in store.storySources) {
      if (src.peerId == _currentPeerId) {
        return (
          name: src.name.isNotEmpty ? src.name : 'Story',
          colorIndex: src.colorIndex,
          initials: src.initials,
          hasAvatar: src.hasAvatar,
        );
      }
    }
    for (final dlg in store.dialogs) {
      if (dlg.peerId == _currentPeerId) {
        return (
          name: dlg.title.isNotEmpty ? dlg.title : 'Story',
          colorIndex: dlg.colorIndex,
          initials: dlg.initials,
          hasAvatar: dlg.hasAvatar,
        );
      }
    }
    final info = store.peerInfo;
    if (info != null && info.peerId == _currentPeerId) {
      return (
        name: info.title.isNotEmpty ? info.title : 'Story',
        colorIndex: info.colorIndex,
        initials: info.initials,
        hasAvatar: info.hasAvatar,
      );
    }
    return (
      name: 'Story',
      colorIndex: _currentPeerId,
      initials: '?',
      hasAvatar: false,
    );
  }

  String _formatRelativeTime(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final posted = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000);
    final diff = DateTime.now().difference(posted);
    if (diff.isNegative || diff.inSeconds < 60) {
      return 'Just now';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    }
    return '${diff.inDays}d ago';
  }

  String _formatCount(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    }
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return '$count';
  }

  bool _hasPeerOffset(ChatStore store, int delta) {
    final sources = store.storySources;
    final idx = sources.indexWhere((s) => s.peerId == _currentPeerId);
    if (idx < 0) {
      return false;
    }
    final target = idx + delta;
    return target >= 0 && target < sources.length;
  }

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

            final stories = store.peerStoriesFor(_currentPeerId);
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

            final canGoPrev = safeIndex > 0 || _hasPeerOffset(store, -1);
            final canGoNext = (stories.isNotEmpty &&
                    safeIndex < stories.length - 1) ||
                _hasPeerOffset(store, 1);

            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Positioned.fill(
                  child: ClipRect(
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(
                        sigmaX: 20.0,
                        sigmaY: 20.0,
                        tileMode: TileMode.clamp,
                      ),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(context).pop(),
                        child: const ColoredBox(color: Color(0xB8070A10)),
                      ),
                    ),
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final showSideArrows = constraints.maxWidth >= 620.0;
                    final maxCardHeight =
                        math.max(320.0, constraints.maxHeight - 40.0);
                    final sideReserve = showSideArrows ? 148.0 : 24.0;
                    final maxCardWidth = math.max(
                      280.0,
                      math.min(480.0, constraints.maxWidth - sideReserve),
                    );
                    final idealWidth = maxCardHeight * (9.0 / 16.0);
                    final cardWidth = idealWidth.clamp(
                      math.min(300.0, maxCardWidth),
                      maxCardWidth,
                    ).toDouble();
                    final cardHeight = math.min(
                      maxCardHeight,
                      cardWidth * (16.0 / 9.0),
                    );

                    return Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        SizedBox(
                          width: cardWidth,
                          height: cardHeight,
                          child: _StoryStageCard(
                            store: store,
                            peerId: _currentPeerId,
                            peerHasAvatar: peer.hasAvatar,
                            palette: p,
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
                            progressListenable: _progressCtrl,
                            paused: _isPaused,
                            chosenReaction: chosenReaction,
                            quickReactions: _quickReactions,
                            onTapPrev: () => _step(-1),
                            onTapNext: () => _step(1),
                            onHoldChanged: _setHoldPaused,
                            onTogglePause: _toggleManualPause,
                            onClose: () => Navigator.of(context).pop(),
                            onReact: (emoji) {
                              if (currentStory != null) {
                                _toggleReaction(currentStory, emoji);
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

class _StoryStageCard extends StatelessWidget {
  const _StoryStageCard({
    required this.store,
    required this.peerId,
    required this.peerHasAvatar,
    required this.palette,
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
    required this.progressListenable,
    required this.paused,
    required this.chosenReaction,
    required this.quickReactions,
    required this.onTapPrev,
    required this.onTapNext,
    required this.onHoldChanged,
    required this.onTogglePause,
    required this.onClose,
    required this.onReact,
    required this.formatCount,
  });

  final ChatStore store;
  final int peerId;
  final bool peerHasAvatar;
  final ExteraPalette palette;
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
  final Animation<double> progressListenable;
  final bool paused;
  final String chosenReaction;
  final List<String> quickReactions;
  final VoidCallback onTapPrev;
  final VoidCallback onTapNext;
  final ValueChanged<bool> onHoldChanged;
  final VoidCallback onTogglePause;
  final VoidCallback onClose;
  final ValueChanged<String> onReact;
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
                    // Story media surface
                    Positioned.fill(
                      child: _buildMediaBody(story),
                    ),

                    // Tap navigation & press-and-hold pause layer
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTapUp: (details) {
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

                    // Top readability scrim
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

                    // Bottom readability scrim
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      height: 176,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: <Color>[
                                Colors.black.withValues(alpha: 0.80),
                                Colors.black.withValues(alpha: 0.36),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Segmented progress bars + top header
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
                          ),
                          const SizedBox(height: 12),
                          Row(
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      peerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.8,
                                        fontWeight: FontWeight.w600,
                                        height: 1.2,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                    if (timeLabel.isNotEmpty) ...<Widget>[
                                      const SizedBox(height: 1),
                                      Text(
                                        paused ? '$timeLabel · Paused' : timeLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white
                                              .withValues(alpha: 0.74),
                                          fontSize: 11.8,
                                          height: 1.2,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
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

                    // Bottom bar: caption, views counter, quick reactions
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
                                    const BoxConstraints(maxHeight: 112),
                                child: GlassSurface(
                                  palette: glassPalette,
                                  baseColor: glassBaseColor,
                                  surfaceStyle: surfaceStyle,
                                  outlineStyle: outlineStyle,
                                  borderRadius: BorderRadius.circular(16),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 9,
                                  ),
                                  child: SingleChildScrollView(
                                    child: Text(
                                      story.caption,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.4,
                                        height: 1.36,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            Row(
                              children: <Widget>[
                                GlassSurface(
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
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Spacer(),
                                GlassSurface(
                                  palette: glassPalette,
                                  baseColor: glassBaseColor,
                                  surfaceStyle: surfaceStyle,
                                  outlineStyle: outlineStyle,
                                  borderRadius: BorderRadius.circular(20),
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
                                          selected: chosenReaction == emoji,
                                          accentColor: palette.accent,
                                          onTap: () => onReact(emoji),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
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
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Center(
              child: Image.memory(
                mediaBytes,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                gaplessPlayback: true,
              ),
            ),
            if (story.isVideo)
          Center(
            child: IgnorePointer(
              child: GlassSurface(
                palette: glassPalette,
                baseColor: glassBaseColor,
                surfaceStyle: surfaceStyle,
                outlineStyle: outlineStyle,
                borderRadius: BorderRadius.circular(24),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const SolarIcon(
                      'video',
                      size: 18,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'Video preview',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
      },
    );
  }
}

class _SegmentedStoryProgressBar extends StatelessWidget {
  const _SegmentedStoryProgressBar({
    required this.segmentCount,
    required this.currentIndex,
    required this.progress,
  });

  final int segmentCount;
  final int currentIndex;
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final currentVal = progress.value.clamp(0.0, 1.0);
        return Row(
          children: List<Widget>.generate(segmentCount, (i) {
            final fill = i < currentIndex
                ? 1.0
                : (i == currentIndex ? currentVal : 0.0);
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i == segmentCount - 1 ? 0 : 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: SizedBox(
                    height: 2.6,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        ColoredBox(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                        if (fill > 0)
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: fill,
                            child: const ColoredBox(color: Colors.white),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class _StoryGlassIconButton extends StatefulWidget {
  const _StoryGlassIconButton({
    required this.palette,
    required this.baseColor,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final Color baseColor;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_StoryGlassIconButton> createState() => _StoryGlassIconButtonState();
}

class _StoryGlassIconButtonState extends State<_StoryGlassIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _hovered ? 1.06 : 1.0,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOutCubic,
            child: GlassSurface(
              palette: widget.palette,
              baseColor: widget.baseColor,
              surfaceStyle: widget.surfaceStyle,
              outlineStyle: widget.outlineStyle,
              borderRadius: BorderRadius.circular(18),
              width: 34,
              height: 34,
              child: Center(
                child: SolarIcon(
                  widget.icon,
                  size: 17,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoryNavPill extends StatefulWidget {
  const _StoryNavPill({
    required this.palette,
    required this.baseColor,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final ExteraPalette palette;
  final Color baseColor;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final String icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_StoryNavPill> createState() => _StoryNavPillState();
}

class _StoryNavPillState extends State<_StoryNavPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return const SizedBox(width: 44, height: 44);
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _hovered ? 1.06 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: GlassSurface(
              palette: widget.palette,
              baseColor: widget.baseColor,
              surfaceStyle: widget.surfaceStyle,
              outlineStyle: widget.outlineStyle,
              borderRadius: BorderRadius.circular(22),
              width: 44,
              height: 44,
              child: Center(
                child: SolarIcon(
                  widget.icon,
                  size: 20,
                  color: _hovered
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.82),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReactionPillButton extends StatefulWidget {
  const _ReactionPillButton({
    required this.emoji,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  State<_ReactionPillButton> createState() => _ReactionPillButtonState();
}

class _ReactionPillButtonState extends State<_ReactionPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hovered ? 1.16 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            width: 30,
            height: 28,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: widget.selected
                  ? widget.accentColor.withValues(alpha: 0.32)
                  : (_hovered
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.transparent),
              borderRadius: BorderRadius.circular(14),
              border: widget.selected
                  ? Border.all(
                      color: widget.accentColor.withValues(alpha: 0.85),
                      width: 1.0,
                    )
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(
              widget.emoji,
              style: const TextStyle(
                fontSize: 15.5,
                height: 1.0,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
