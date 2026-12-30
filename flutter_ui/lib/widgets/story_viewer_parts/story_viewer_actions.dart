part of '../story_viewer_dialog.dart';

final Expando<VoidCallback> _activeStorySaveCleanup =
    Expando<VoidCallback>('activeStorySaveCleanup');

extension _StoryViewerActions on _StoryViewerDialogState {
  void _onReplyFocusChanged() {
    if (!mounted) {
      return;
    }
    _applyPauseState();
    _setState(() {});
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
    final ghostSuppress = cfg.ayuGhostEnabled && cfg.ayuDontReadStories;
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
      _setState(() {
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
      _setState(() {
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
      _setState(() => _manualPaused = isPlaying);
      return;
    }
    _setState(() {
      _manualPaused = !_manualPaused;
    });
    _applyPauseState();
  }

  void _setHoldPaused(bool held) {
    if (_holdPaused == held) {
      return;
    }
    _setState(() {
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
    _setState(() {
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
    _setState(() => _replySentBanner = true);
    _replySentTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        _setState(() => _replySentBanner = false);
      }
    });
  }

  Future<void> _openViewsSheet(StoryItem story) async {
    _setState(() => _modalOverlayPaused = true);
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
      _setState(() => _modalOverlayPaused = false);
      _applyPauseState();
    }
  }

  Future<void> _openRepostDialog(StoryItem story, String peerName) async {
    _setState(() => _modalOverlayPaused = true);
    _applyPauseState();
    await _StoryRepostDialog.show(
      context,
      widget.store,
      fromPeerId: _currentPeerId,
      storyId: story.id,
      peerName: peerName,
    );
    if (mounted) {
      _setState(() => _modalOverlayPaused = false);
      _applyPauseState();
    }
  }

  String _detectMediaExtension(List<int> bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'jpg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'webp';
    }
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38 &&
        (bytes[4] == 0x37 || bytes[4] == 0x39) &&
        bytes[5] == 0x61) {
      return 'gif';
    }
    if (bytes.length >= 8 &&
        bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      return 'mp4';
    }
    return 'jpg';
  }

  Future<void> _saveCurrentStory(StoryItem story) async {
    final peerId = _currentPeerId;
    final storyId = story.id;
    if (story.isVideo) {
      _activeStorySaveCleanup[this]?.call();
      StreamSubscription<dynamic>? sub;
      Timer? timeoutTimer;
      var cleaned = false;
      void cleanup() {
        if (cleaned) {
          return;
        }
        cleaned = true;
        timeoutTimer?.cancel();
        timeoutTimer = null;
        sub?.cancel();
        sub = null;
        if (identical(_activeStorySaveCleanup[this], cleanup)) {
          _activeStorySaveCleanup[this] = null;
        }
      }

      _activeStorySaveCleanup[this] = cleanup;
      sub = widget.store.bridge.jsonStream.listen((event) {
        if (!mounted) {
          cleanup();
          return;
        }
        if (event.kind != 'story_save_result') {
          return;
        }
        final payload = event.payload;
        if (parseUint64Id(payload['peerId']) != peerId ||
            parseUint64Id(payload['storyId']) != storyId) {
          return;
        }
        cleanup();
        if (payload['ok'] == true) {
          final path = payload['path']?.toString().trim() ?? '';
          widget.store.showToast(
            path.isNotEmpty ? 'Saved to $path' : 'Story video saved',
          );
        } else {
          final err = payload['error']?.toString().trim() ?? '';
          widget.store.showToast(
            err.isNotEmpty ? err : 'Failed to save story video',
          );
        }
      });
      timeoutTimer = Timer(const Duration(seconds: 30), () {
        cleanup();
        if (mounted) {
          widget.store.showToast('Story video save timed out');
        }
      });
      widget.store.showToast('Saving story video...');
      widget.store.bridge.messageExtraAction(<String, dynamic>{
        'action': 'save_story_video',
        'peerId': '$peerId',
        'storyId': storyId,
      });
      return;
    }

    final bytes = widget.store.storyMediaFor(peerId, storyId);
    if (bytes == null || bytes.isEmpty) {
      widget.store.showToast('Story media is still loading');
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
      final ext = _detectMediaExtension(bytes);
      final fileName = 'exteragram_story_${peerId}_$storyId.$ext';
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
    _setState(() => _modalOverlayPaused = true);
    _applyPauseState();
    await _showReportStoryDialog(
      context,
      widget.store,
      peerId: _currentPeerId,
      storyId: story.id,
      storyLink: _storyLinkFor(story),
    );
    if (mounted) {
      _setState(() => _modalOverlayPaused = false);
      _applyPauseState();
    }
  }

  void _setMenuPaused(bool paused) {
    if (_modalOverlayPaused == paused || !mounted) {
      return;
    }
    _setState(() => _modalOverlayPaused = paused);
    _applyPauseState();
  }

  Future<void> _deleteCurrentStory(StoryItem story) async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    _setState(() => _modalOverlayPaused = true);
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
    _setState(() => _modalOverlayPaused = false);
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
}
