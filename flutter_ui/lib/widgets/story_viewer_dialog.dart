import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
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

  void _onReplyFocusChanged() {
    if (!mounted) {
      return;
    }
    _applyPauseState();
    setState(() {});
  }

  void _closeOpenedVideo() {
    if (_openedVideoPeerId != 0 && _openedVideoStoryId != 0) {
      widget.store.storyVideoControl(
        _openedVideoPeerId,
        _openedVideoStoryId,
        'close',
      );
      _openedVideoPeerId = 0;
      _openedVideoStoryId = 0;
    }
  }

  void _onStoryMediaLoaded() {
    if (!mounted) {
      return;
    }
    _syncPeerState();
  }

  void _bindMediaNotifier(int peerId, int storyId) {
    final next = (peerId != 0 && storyId != 0)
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

  List<StoryItem> _activeStories() {
    final override = widget.archiveStories;
    if (override != null && override.isNotEmpty) {
      return override;
    }
    return widget.store.peerStoriesFor(_currentPeerId);
  }

  StoryItem? _currentStoryOrNull() {
    final stories = _activeStories();
    if (stories.isEmpty) {
      return null;
    }
    return stories[_index.clamp(0, stories.length - 1)];
  }

  void _syncPeerState() {
    final stories = _activeStories();
    if (stories.isEmpty) {
      _progressCtrl.stop();
      _progressCtrl.value = 0.0;
      _activeStoryKey = '';
      _closeOpenedVideo();
      return;
    }

    var nextIndex = _index;
    if (_initializedPeerId != _currentPeerId) {
      _initializedPeerId = _currentPeerId;
      final wantedId = _currentPeerId == widget.initialPeerId
          ? widget.initialStoryId
          : null;
      if (wantedId != null) {
        final matchIdx = stories.indexWhere((s) => s.id == wantedId);
        nextIndex = matchIdx >= 0 ? matchIdx : 0;
      } else {
        final firstUnread = stories.indexWhere((s) => s.unread);
        nextIndex = firstUnread >= 0 ? firstUnread : 0;
      }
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

    if (story.isVideo) {
      if (_openedVideoPeerId != _currentPeerId ||
          _openedVideoStoryId != story.id) {
        _closeOpenedVideo();
        _openedVideoPeerId = _currentPeerId;
        _openedVideoStoryId = story.id;
        _completedVideoKey = '';
        widget.store.storyVideoControl(_currentPeerId, story.id, 'open');
      }
      final vs = widget.store.storyVideoState;
      if (vs != null &&
          vs.peerId == _currentPeerId &&
          vs.storyId == story.id &&
          vs.durationMs > 0 &&
          !vs.playing &&
          vs.positionMs >= vs.durationMs - 150 &&
          !_isPaused &&
          _completedVideoKey != key) {
        _completedVideoKey = key;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _step(1);
          }
        });
      }
    } else {
      _closeOpenedVideo();
    }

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
      if (!story.isVideo && !_isPaused && hasMedia) {
        _progressCtrl.forward(from: 0.0);
      }
    } else if (!story.isVideo &&
        !_isPaused &&
        hasMedia &&
        !_progressCtrl.isAnimating &&
        _progressCtrl.status != AnimationStatus.completed) {
      _progressCtrl.forward();
    }
  }

  void _step(int delta) {
    final stories = _activeStories();
    if (stories.isEmpty) {
      if (widget.archiveStories != null) {
        if (delta > 0 && mounted) {
          Navigator.of(context).pop();
        }
        return;
      }
      _switchPeerBy(delta > 0 ? 1 : -1, closeAtEnd: delta > 0);
      return;
    }

    final nextIndex = _index + delta;
    if (nextIndex >= 0 && nextIndex < stories.length) {
      setState(() {
        _storyTransitionDir = delta >= 0 ? 1 : -1;
        _index = nextIndex;
        _activeStoryKey = '';
      });
      _syncPeerState();
      return;
    }

    _storyTransitionDir = delta >= 0 ? 1 : -1;
    if (widget.archiveStories != null) {
      if (nextIndex >= stories.length && mounted) {
        Navigator.of(context).pop();
      }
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
      _closeOpenedVideo();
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
    final cur = _currentStoryOrNull();
    if (cur != null && !cur.isVideo && !_isPaused) {
      _progressCtrl.forward(from: 0.0);
    }
  }

  void _toggleManualPause() {
    final cur = _currentStoryOrNull();
    if (cur != null && cur.isVideo) {
      final vs = widget.store.storyVideoState;
      final isPlaying = vs != null &&
          vs.peerId == _currentPeerId &&
          vs.storyId == cur.id &&
          vs.playing;
      widget.store.storyVideoControl(
        _currentPeerId,
        cur.id,
        isPlaying ? 'pause' : 'play',
      );
      setState(() => _manualPaused = isPlaying);
      return;
    }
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
    final cur = _currentStoryOrNull();
    if (cur != null && cur.isVideo) {
      widget.store.storyVideoControl(
        _currentPeerId,
        cur.id,
        _isPaused ? 'pause' : 'play',
      );
      return;
    }
    if (_isPaused) {
      _progressCtrl.stop();
    } else if (cur != null) {
      final hasMedia =
          widget.store.storyMediaFor(_currentPeerId, cur.id) != null;
      if (hasMedia) {
        _progressCtrl.forward();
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

  void _sendReply(StoryItem story) {
    final text = _replyCtrl.text.trim();
    if (text.isEmpty) {
      return;
    }
    widget.store.replyStory(_currentPeerId, story.id, text);
    _replyCtrl.clear();
    _replyFocus.unfocus();
    _focusNode.requestFocus();
    _replySentTimer?.cancel();
    setState(() => _replySentBanner = true);
    _replySentTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _replySentBanner = false);
      }
    });
  }

  Future<void> _openViewsSheet(StoryItem story) async {
    setState(() => _modalOverlayPaused = true);
    _applyPauseState();
    await _StoryViewsDialog.show(
      context,
      widget.store,
      peerId: _currentPeerId,
      storyId: story.id,
      onCloseParentViewer: () {
        if (mounted) {
          Navigator.of(context).pop();
        }
      },
    );
    if (mounted) {
      setState(() => _modalOverlayPaused = false);
      _applyPauseState();
    }
  }

  Future<void> _openRepostDialog(StoryItem story, String peerName) async {
    setState(() => _modalOverlayPaused = true);
    _applyPauseState();
    await _StoryRepostDialog.show(
      context,
      widget.store,
      fromPeerId: _currentPeerId,
      storyId: story.id,
      peerName: peerName,
    );
    if (mounted) {
      setState(() => _modalOverlayPaused = false);
      _applyPauseState();
    }
  }

  Future<void> _saveCurrentStory(StoryItem story) async {
    final bytes = widget.store.storyMediaFor(_currentPeerId, story.id);
    if (bytes == null || bytes.isEmpty) {
      widget.store.showToast(
        story.isVideo
            ? 'Video download is not cached locally'
            : 'Story media is still loading',
      );
      return;
    }
    try {
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          Directory.systemTemp.path;
      final dir = Directory('$home${Platform.pathSeparator}Downloads');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final fileName = 'exteragram_story_${_currentPeerId}_${story.id}.jpg';
      final file = File('${dir.path}${Platform.pathSeparator}$fileName');
      await file.writeAsBytes(bytes, flush: true);
      if (mounted) {
        widget.store.showToast('Saved to Downloads/$fileName');
      }
    } catch (_) {
      if (mounted) {
        widget.store.showToast('Failed to save story media');
      }
    }
  }

  String _storyLinkFor(StoryItem story) {
    final store = widget.store;
    final info = store.peerInfo;
    if (info != null &&
        info.peerId == _currentPeerId &&
        info.username.trim().isNotEmpty) {
      return 'https://t.me/${info.username.trim()}/s/${story.id}';
    }
    return 'tg://story?peer=$_currentPeerId&id=${story.id}';
  }

  Future<void> _copyStoryLink(StoryItem story) async {
    final link = _storyLinkFor(story);
    await Clipboard.setData(ClipboardData(text: link));
    if (mounted) {
      widget.store.showToast('Story link copied');
    }
  }

  Future<void> _openReportDialog(StoryItem story) async {
    setState(() => _modalOverlayPaused = true);
    _applyPauseState();
    await _showReportStoryDialog(
      context,
      widget.store,
      peerId: _currentPeerId,
      storyId: story.id,
      storyLink: _storyLinkFor(story),
    );
    if (mounted) {
      setState(() => _modalOverlayPaused = false);
      _applyPauseState();
    }
  }

  void _setMenuPaused(bool paused) {
    if (_modalOverlayPaused == paused || !mounted) {
      return;
    }
    setState(() => _modalOverlayPaused = paused);
    _applyPauseState();
  }

  Future<void> _deleteCurrentStory(StoryItem story) async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    setState(() => _modalOverlayPaused = true);
    _applyPauseState();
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
    if (!mounted) {
      return;
    }
    setState(() => _modalOverlayPaused = false);
    if (ok) {
      widget.store.storyAction(_currentPeerId, story.id, 'delete');
      final stories = _activeStories();
      if (stories.length <= 1) {
        Navigator.of(context).pop();
      } else {
        _step(1);
      }
    } else {
      _applyPauseState();
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (_replyFocus.hasFocus) {
      if (key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
        _replyFocus.unfocus();
        _focusNode.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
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
    if (widget.archiveStories != null) {
      return false;
    }
    final sources = store.storySources;
    final idx = sources.indexWhere((s) => s.peerId == _currentPeerId);
    if (idx < 0) {
      return false;
    }
    final target = idx + delta;
    return target >= 0 && target < sources.length;
  }

  StorySourceItem? _peerSourceAtOffset(ChatStore store, int delta) {
    if (widget.archiveStories != null) {
      return null;
    }
    final sources = store.storySources;
    final idx = sources.indexWhere((s) => s.peerId == _currentPeerId);
    if (idx < 0) {
      return null;
    }
    final target = idx + delta;
    if (target < 0 || target >= sources.length) {
      return null;
    }
    return sources[target];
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
                      child: AnimatedSwitcher(
                        duration: ExteraMotion.duration(
                          context,
                          ExteraSprings.snappyDuration,
                        ),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, animation) {
                          final activeKey =
                              ValueKey<String>('$peerId:${story?.id ?? 0}');
                          final isIncoming = child.key == activeKey;
                          final beginOffset = isIncoming
                              ? Offset(0.10 * transitionDirection, 0)
                              : Offset(-0.10 * transitionDirection, 0);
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
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        gaplessPlayback: true,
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
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            gaplessPlayback: true,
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
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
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
    onMenuOpenChanged(false);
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

Future<void> _showReportStoryDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required int storyId,
  required String storyLink,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  const reasons = <String>[
    'Spam',
    'Violence',
    'Pornography',
    'Child Abuse',
    'Copyright',
    'Fake',
    'Other',
  ];
  var selectedReason = reasons.first;
  final noteCtrl = TextEditingController();

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (_, setModalState) {
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            fontFamily: ff,
            title: 'Report Story',
            width: 390,
            maxHeight: 540,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ExteraSectionCard(
                    palette: p,
                    radius: cfg.sectionRadius,
                    dividerIndent: 16.0,
                    children: <Widget>[
                      for (final reason in reasons)
                        ExteraSettingsRow(
                          palette: p,
                          fontFamily: ff,
                          title: reason,
                          trailing: selectedReason == reason
                              ? SolarIcon(
                                  'check_circle',
                                  size: 18,
                                  color: p.accent,
                                )
                              : null,
                          onTap: () =>
                              setModalState(() => selectedReason = reason),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ExteraTextField(
                    controller: noteCtrl,
                    palette: p,
                    fontFamily: ff,
                    labelText: 'Additional details (optional)',
                    hintText: 'Describe the issue...',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Cancel',
                          onTap: () => Navigator.of(dialogCtx).pop(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Report',
                          danger: true,
                          onTap: () {
                            final note = noteCtrl.text.trim();
                            final summary = note.isEmpty
                                ? 'Report [$selectedReason]: $storyLink (peer=$peerId story=$storyId)'
                                : 'Report [$selectedReason]: $storyLink (peer=$peerId story=$storyId) — $note';
                            Clipboard.setData(ClipboardData(text: summary));
                            Navigator.of(dialogCtx).pop();
                            store.showToast(
                              'Report copied ($selectedReason)',
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  ).whenComplete(noteCtrl.dispose);
}

class _StoryRepostDialog extends StatefulWidget {
  const _StoryRepostDialog({
    required this.store,
    required this.fromPeerId,
    required this.storyId,
    required this.peerName,
  });

  final ChatStore store;
  final int fromPeerId;
  final int storyId;
  final String peerName;

  static Future<void> show(
    BuildContext context,
    ChatStore store, {
    required int fromPeerId,
    required int storyId,
    required String peerName,
  }) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _StoryRepostDialog(
        store: store,
        fromPeerId: fromPeerId,
        storyId: storyId,
        peerName: peerName,
      ),
    );
  }

  @override
  State<_StoryRepostDialog> createState() => _StoryRepostDialogState();
}

class _StoryRepostDialogState extends State<_StoryRepostDialog> {
  final TextEditingController _captionCtrl = TextEditingController();
  String _privacy = 'everyone';
  int _period = 86400;
  bool _pinned = false;
  bool _submitting = false;
  String? _errorText;
  Map<String, dynamic>? _lastHandledResult;

  @override
  void initState() {
    super.initState();
    _lastHandledResult = widget.store.storySendResultNotifier.value;
    widget.store.storySendResultNotifier.addListener(_onResult);
  }

  @override
  void dispose() {
    widget.store.storySendResultNotifier.removeListener(_onResult);
    _captionCtrl.dispose();
    super.dispose();
  }

  void _onResult() {
    if (!mounted || !_submitting) {
      return;
    }
    final res = widget.store.storySendResultNotifier.value;
    if (res == null || identical(res, _lastHandledResult)) {
      return;
    }
    _lastHandledResult = res;
    final ok =
        (res['ok'] as bool? ?? false) || (res['success'] as bool? ?? false);
    if (ok) {
      widget.store.loadStories();
      widget.store.showToast('Story reposted');
      Navigator.of(context).pop();
      return;
    }
    final err = (res['error'] as String?) ??
        (res['message'] as String?) ??
        'Failed to repost story.';
    setState(() {
      _submitting = false;
      _errorText = err.isNotEmpty ? err : 'Failed to repost story.';
    });
  }

  void _submit() {
    if (_submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    widget.store.repostStory(
      widget.fromPeerId,
      widget.storyId,
      caption: _captionCtrl.text.trim(),
      privacyJson: '{"option":"$_privacy"}',
      periodSec: _period,
      pinned: _pinned,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final sourceLabel = widget.peerName.trim().isNotEmpty
        ? 'Repost story from ${widget.peerName.trim()}'
        : 'Repost story to your profile';

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Repost Story',
      width: 420,
      fontFamily: fontFamily,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              sourceLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.6,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _captionCtrl,
              palette: p,
              fontFamily: fontFamily,
              hintText: 'Add a caption (optional)',
              maxLines: 3,
              autofocus: true,
            ),
            const SizedBox(height: 12),
            Text(
              'Who can view this story',
              style: TextStyle(
                color: p.accent,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
            const SizedBox(height: 6),
            ExteraPillSelector<String>(
              palette: p,
              fontFamily: fontFamily,
              value: _privacy,
              onChanged: (v) => setState(() => _privacy = v),
              options: const <({String value, String label})>[
                (value: 'everyone', label: 'Everyone'),
                (value: 'contacts', label: 'Contacts'),
                (value: 'close_friends', label: 'Close'),
                (value: 'nobody', label: 'Nobody'),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Duration',
              style: TextStyle(
                color: p.accent,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
            const SizedBox(height: 6),
            ExteraPillSelector<int>(
              palette: p,
              fontFamily: fontFamily,
              value: _period,
              onChanged: (v) => setState(() => _period = v),
              options: const <({int value, String label})>[
                (value: 21600, label: '6h'),
                (value: 43200, label: '12h'),
                (value: 86400, label: '24h'),
                (value: 172800, label: '48h'),
              ],
            ),
            const SizedBox(height: 10),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: cfg.sectionRadius,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'pin',
                  title: 'Pin to Profile',
                  subtitle: 'Keep visible on your profile after expiry',
                  switchValue: _pinned,
                  md3Controls: cfg.md3Controls,
                  transitionMode: cfg.transitionMode,
                  onSwitchChanged: (v) => setState(() => _pinned = v),
                ),
              ],
            ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: p.danger.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _errorText!,
                  style: TextStyle(
                    color: p.danger,
                    fontSize: 12.5,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Cancel',
                    height: 38,
                    onTap: _submitting ? null : () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'forward',
                    label: _submitting ? 'Reposting...' : 'Repost',
                    height: 38,
                    onTap: _submitting ? null : _submit,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StoryViewsDialog extends StatefulWidget {
  const _StoryViewsDialog({
    required this.store,
    required this.peerId,
    required this.storyId,
    required this.onCloseParentViewer,
  });

  final ChatStore store;
  final int peerId;
  final int storyId;
  final VoidCallback onCloseParentViewer;

  static Future<void> show(
    BuildContext context,
    ChatStore store, {
    required int peerId,
    required int storyId,
    required VoidCallback onCloseParentViewer,
  }) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _StoryViewsDialog(
        store: store,
        peerId: peerId,
        storyId: storyId,
        onCloseParentViewer: onCloseParentViewer,
      ),
    );
  }

  @override
  State<_StoryViewsDialog> createState() => _StoryViewsDialogState();
}

class _StoryViewsDialogState extends State<_StoryViewsDialog> {
  @override
  void initState() {
    super.initState();
    widget.store.loadStoryViews(widget.peerId, widget.storyId);
  }

  String _formatTime(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000);
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) {
      return 'Just now';
    }
    if (diff.inHours < 1) {
      return '${diff.inMinutes}m ago';
    }
    if (diff.inDays < 1) {
      return '${diff.inHours}h ago';
    }
    return '${diff.inDays}d ago';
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
        final raw = store.storyViews;
        final data = (raw != null &&
                raw.peerId == widget.peerId &&
                raw.storyId == widget.storyId)
            ? raw
            : null;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Story Views',
          width: 420,
          maxHeight: 560,
          fontFamily: fontFamily,
          child: data == null
              ? Padding(
                  padding: const EdgeInsets.all(36),
                  child: Center(
                    child: ExteraM3Loader(
                      color: p.accent,
                      size: 34,
                      enabled: cfg.newLoadingStyle,
                    ),
                  ),
                )
              : Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          _StatChip(
                            icon: 'eye',
                            label: '${data.viewsCount} views',
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                          _StatChip(
                            icon: 'reactions',
                            label: '${data.reactionsCount}',
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                          _StatChip(
                            icon: 'forward',
                            label: '${data.forwardsCount}',
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: data.viewers.isEmpty
                          ? Center(
                              child: Text(
                                'No viewer details available',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13.5,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            )
                          : ListView(
                              padding: const EdgeInsets.only(bottom: 14),
                              children: <Widget>[
                                ExteraSectionCard(
                                  palette: p,
                                  radius: cfg.sectionRadius,
                                  dividerIndent: 66,
                                  margin:
                                      const EdgeInsets.fromLTRB(14, 0, 14, 10),
                                  children: data.viewers.map((v) {
                                    Widget? trailing;
                                    if (v.reactionCustomId != 0) {
                                      trailing = AnimatedCustomEmoji(
                                        store: store,
                                        docId: v.reactionCustomId,
                                        fallbackEmoji: v.reactionEmoji,
                                        size: 22,
                                      );
                                    } else if (v.reactionEmoji.isNotEmpty) {
                                      trailing = AppleEmojiGlyph(
                                        emoji: v.reactionEmoji,
                                        size: 20,
                                      );
                                    }
                                    return ExteraSettingsRow(
                                      palette: p,
                                      fontFamily: fontFamily,
                                      minHeight: 54,
                                      leading: PeerAvatar(
                                        size: 36,
                                        colorIndex: v.colorIndex,
                                        initials: v.initials,
                                        store: store,
                                        peerId: v.peerId,
                                        hasAvatar: v.hasAvatar,
                                        avatarCorners: cfg.avatarCorners,
                                      ),
                                      title: v.name.isNotEmpty
                                          ? v.name
                                          : 'User',
                                      subtitle: _formatTime(v.date),
                                      trailing: trailing,
                                      onTap: () {
                                        final viewerId = v.peerId;
                                        Navigator.of(context).pop();
                                        widget.onCloseParentViewer();
                                        if (viewerId != 0) {
                                          showPeerProfileModal(
                                            context,
                                            store,
                                            peerId: viewerId,
                                          );
                                        }
                                      },
                                    );
                                  }).toList(growable: false),
                                ),
                                if (data.nextOffset.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    child: ExteraTonalButton(
                                      palette: p,
                                      fontFamily: fontFamily,
                                      label: 'Load More',
                                      height: 38,
                                      onTap: () => store.loadStoryViews(
                                        widget.peerId,
                                        widget.storyId,
                                        offset: data.nextOffset,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.icon,
    required this.label,
    required this.palette,
    required this.fontFamily,
  });

  final String icon;
  final String label;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: palette.isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon(icon, size: 14, color: palette.accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 12.2,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentedStoryProgressBar extends StatefulWidget {
  const _SegmentedStoryProgressBar({
    required this.segmentCount,
    required this.currentIndex,
    required this.progress,
    this.overrideFraction,
    this.videoDurationMs = 0,
    this.videoPlaying = false,
  });

  final int segmentCount;
  final int currentIndex;
  final Animation<double> progress;
  final double? overrideFraction;
  final int videoDurationMs;
  final bool videoPlaying;

  @override
  State<_SegmentedStoryProgressBar> createState() =>
      _SegmentedStoryProgressBarState();
}

class _SegmentedStoryProgressBarState extends State<_SegmentedStoryProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _videoSmoothCtrl;

  @override
  void initState() {
    super.initState();
    _videoSmoothCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
    _syncVideoController();
  }

  @override
  void didUpdateWidget(covariant _SegmentedStoryProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _videoSmoothCtrl.stop();
      _videoSmoothCtrl.value = 0.0;
    }
    _syncVideoController();
  }

  void _syncVideoController() {
    final override = widget.overrideFraction;
    if (override == null) {
      if (_videoSmoothCtrl.isAnimating) {
        _videoSmoothCtrl.stop();
      }
      return;
    }
    final durMs = widget.videoDurationMs > 0 ? widget.videoDurationMs : 5000;
    _videoSmoothCtrl.duration = Duration(milliseconds: durMs);
    if ((_videoSmoothCtrl.value - override).abs() > 0.04 ||
        !widget.videoPlaying) {
      _videoSmoothCtrl.value = override.clamp(0.0, 1.0);
    }
    if (widget.videoPlaying && override < 1.0) {
      if (!_videoSmoothCtrl.isAnimating) {
        _videoSmoothCtrl.forward(from: _videoSmoothCtrl.value);
      }
    } else if (_videoSmoothCtrl.isAnimating) {
      _videoSmoothCtrl.stop();
    }
  }

  @override
  void dispose() {
    _videoSmoothCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Animation<double> effectiveAnim = widget.overrideFraction != null
        ? _videoSmoothCtrl
        : widget.progress;
    return AnimatedBuilder(
      animation: effectiveAnim,
      builder: (context, _) {
        final currentVal = effectiveAnim.value.clamp(0.0, 1.0);
        return Row(
          children: List<Widget>.generate(widget.segmentCount, (i) {
            final fill = i < widget.currentIndex
                ? 1.0
                : (i == widget.currentIndex ? currentVal : 0.0);
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: i == widget.segmentCount - 1 ? 0 : 4,
                ),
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
    return ExteraBouncePop(
      triggerKey: '${widget.emoji}:${widget.selected}',
      peakScale: 1.24,
      child: ExteraSpringTap(
        pressScale: 0.90,
        onTap: widget.onTap,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.16 : 1.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 110),
          ),
          curve: ExteraSprings.snappy,
          child: AnimatedContainer(
            duration: ExteraMotion.duration(
              context,
              const Duration(milliseconds: 130),
            ),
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
            child: AppleEmojiGlyph(
              emoji: widget.emoji,
              size: 17,
            ),
          ),
        ),
      ),
    );
  }
}
