part of '../chat_view.dart';

extension _ChatViewScrollAndSearch on _ChatViewState {
  void _scrollToBottom() {
    if (widget.store.hasMoreNewer) {
      _pendingScrollToBottom = true;
      widget.store.jumpToLatest();
      return;
    }
    _pendingScrollToBottom = false;
    final suppressRead = widget.store.config.ayuGhostEnabled &&
        widget.store.config.ayuDontReadMessages;
    if (!suppressRead &&
        !_didMarkReadOnCurrentChat &&
        widget.store.activePeerId != 0) {
      _didMarkReadOnCurrentChat = true;
      if (widget.store.activeTopicRootId != 0) {
        widget.store.markTopicRead(
          widget.store.activePeerId,
          widget.store.activeTopicRootId,
        );
      } else {
        widget.store.markActiveChatRead();
      }
    }
    if (!_scrollController.hasClients) {
      return;
    }
    final config = widget.store.config;
    _scrollController.animateTo(
      0,
      duration: Material3Tokens.durationFor(
        config.transitionMode,
        springMs: 220,
        standardMs: 160,
      ),
      curve: Material3Tokens.curveFor(config.transitionMode),
    );
  }

  int? _findFirstUnreadIndex(List<ChatMessage> displayMessages) {
    final store = widget.store;
    final pid = store.activePeerId;
    if (pid == 0 || displayMessages.isEmpty) {
      return null;
    }
    final explicitUnreadId = store.firstUnreadMsgId;
    if (explicitUnreadId > 0) {
      for (var i = 0; i < displayMessages.length; i++) {
        final m = displayMessages[i];
        if (!m.isService && !m.isOut && m.msgId >= explicitUnreadId) {
          return i;
        }
      }
    }
    final effectiveRead = store.effectiveInboxReadTillId(pid);
    final readMaxId = effectiveRead > 0 ? effectiveRead : store.readInboxMaxId;
    if (readMaxId > 0) {
      for (var i = 0; i < displayMessages.length; i++) {
        final m = displayMessages[i];
        if (m.msgId > readMaxId && !m.isOut && !m.isService) {
          return i;
        }
      }
    }
    return null;
  }

  void _jumpToFirstUnread(
    List<ChatMessage> displayMessages, {
    bool animate = false,
  }) {
    final targetIdx = _findFirstUnreadIndex(displayMessages);
    if (targetIdx != null) {
      _jumpToMessageIndex(
        displayMessages,
        targetIdx,
        highlight: false,
        alignment: 0.72,
        animate: animate,
      );
    } else if (animate) {
      _scrollToBottom();
    } else if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  bool _isSameDay(int aSec, int bSec) {
    if (aSec <= 0 || bSec <= 0) {
      return false;
    }
    final a = DateTime.fromMillisecondsSinceEpoch(aSec * 1000).toLocal();
    final b = DateTime.fromMillisecondsSinceEpoch(bSec * 1000).toLocal();
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _sameGroup(ChatMessage prev, ChatMessage curr) {
    return !prev.isService &&
        !curr.isService &&
        prev.isOut == curr.isOut &&
        prev.fromId == curr.fromId &&
        _isSameDay(prev.date, curr.date) &&
        (curr.date - prev.date).abs() <= 300;
  }

  List<_SearchMatchEntry> _collectMergedMatches(
    List<ChatMessage> messages,
    List<ChatMessage> serverResults,
    String query,
  ) {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return const <_SearchMatchEntry>[];
    }
    final localIndexByMsgId = <int, int>{};
    for (var i = 0; i < messages.length; i++) {
      localIndexByMsgId[messages[i].msgId] = i;
    }

    final seenIds = <int>{};
    final result = <_SearchMatchEntry>[];
    for (int i = messages.length - 1; i >= 0; i--) {
      final m = messages[i];
      if (!m.isService &&
          m.text.toLowerCase().contains(trimmed) &&
          seenIds.add(m.msgId)) {
        result.add(_SearchMatchEntry(message: m, localIndex: i));
      }
    }
    for (final sm in serverResults) {
      if (!sm.isService && seenIds.add(sm.msgId)) {
        result.add(
          _SearchMatchEntry(
            message: sm,
            localIndex: localIndexByMsgId[sm.msgId],
          ),
        );
      }
    }
    result.sort((a, b) => b.message.msgId.compareTo(a.message.msgId));
    return result;
  }

  bool _isAlbumItem(ChatMessage m) =>
      !m.isService &&
      m.groupedId != 0 &&
      (m.mediaType == 'photo' || m.mediaType == 'video');

  List<_TimelineEntry> _buildTimelineEntries(List<ChatMessage> messages) {
    final entries = <_TimelineEntry>[];
    var i = 0;
    while (i < messages.length) {
      final m = messages[i];
      if (_isAlbumItem(m)) {
        final album = <ChatMessage>[m];
        var j = i + 1;
        while (j < messages.length && album.length < 10) {
          final next = messages[j];
          if (_isAlbumItem(next) &&
              next.groupedId == m.groupedId &&
              next.isOut == m.isOut) {
            album.add(next);
            j++;
          } else {
            break;
          }
        }
        if (album.length >= 2) {
          entries.add(_TimelineEntry.album(album));
          i = j;
          continue;
        }
      }
      entries.add(_TimelineEntry.single(m));
      i++;
    }
    return entries;
  }

  void _flashHighlightMsg(int msgId) {
    _highlightTimer?.cancel();
    _setState(() => _highlightedMsgId = msgId);
    _highlightTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted && _highlightedMsgId == msgId) {
        _setState(() => _highlightedMsgId = null);
      }
    });
  }

  void _jumpToMessageIndex(
    List<ChatMessage> messages,
    int msgIndex, {
    bool highlight = true,
    double alignment = 0.5,
    bool animate = false,
  }) {
    if (msgIndex < 0 || msgIndex >= messages.length) {
      return;
    }
    final targetId = messages[msgIndex].msgId;
    final gen = ++_jumpGeneration;
    if (highlight) {
      _flashHighlightMsg(targetId);
    }
    final effectsEnabled = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.chatEffects);
    final animDur = Duration(
      milliseconds: (effectsEnabled && (highlight || animate)) ? 180 : 0,
    );

    final mountedCtx = _mountedMessageContexts[targetId];
    if (mountedCtx != null && mountedCtx.mounted) {
      Scrollable.ensureVisible(
        mountedCtx,
        alignment: alignment,
        duration: animDur,
        curve: Curves.easeOutCubic,
      );
      return;
    }
    if (!_scrollController.hasClients) {
      return;
    }

    int entryIndexForMsgId(int id) {
      final entries = _memoTimelineEntries;
      for (var i = 0; i < entries.length; i++) {
        if (entries[i].msgIds.contains(id)) {
          return i;
        }
      }
      return -1;
    }

    final entries = _memoTimelineEntries;
    final targetEntryIdx = entryIndexForMsgId(targetId);
    final fallbackReverseIdx = targetEntryIdx >= 0
        ? (entries.length - 1 - targetEntryIdx)
        : (messages.length - 1 - msgIndex);
    final initialPos = _scrollController.position;
    final initialEst = (fallbackReverseIdx * 84.0).clamp(
      0.0,
      initialPos.maxScrollExtent,
    );
    _scrollController.jumpTo(initialEst);

    void converge(int step) {
      if (!mounted || gen != _jumpGeneration || !_scrollController.hasClients) {
        return;
      }
      final retryCtx = _mountedMessageContexts[targetId];
      if (retryCtx != null && retryCtx.mounted) {
        Scrollable.ensureVisible(
          retryCtx,
          alignment: alignment,
          duration: animDur,
          curve: Curves.easeOutCubic,
        );
        return;
      }
      if (step >= 4 || targetEntryIdx < 0) {
        return;
      }
      final pos = _scrollController.position;
      var heightSum = 0.0;
      var heightCount = 0;
      int? closestEntryIdx;
      BuildContext? closestCtx;
      for (final entry in _mountedMessageContexts.entries) {
        final ctx = entry.value;
        if (!ctx.mounted) {
          continue;
        }
        final ro = ctx.findRenderObject();
        if (ro is! RenderBox || !ro.hasSize) {
          continue;
        }
        heightSum += ro.size.height;
        heightCount++;
        final ei = entryIndexForMsgId(entry.key);
        if (ei >= 0 &&
            (closestEntryIdx == null ||
                (ei - targetEntryIdx).abs() <
                    (closestEntryIdx - targetEntryIdx).abs())) {
          closestEntryIdx = ei;
          closestCtx = ctx;
        }
      }
      final avgHeight = heightCount > 0 ? (heightSum / heightCount) : 96.0;
      if (closestEntryIdx != null && closestCtx != null) {
        final ro = closestCtx.findRenderObject();
        if (ro is RenderBox && ro.hasSize) {
          final viewport = RenderAbstractViewport.maybeOf(ro);
          if (viewport != null) {
            final reveal = viewport.getOffsetToReveal(ro, alignment).offset;
            // In reverse:true list, older entries (smaller index) sit at larger offsets.
            final est = (reveal + (closestEntryIdx - targetEntryIdx) * avgHeight)
                .clamp(0.0, pos.maxScrollExtent);
            if ((est - pos.pixels).abs() > 1.0) {
              _scrollController.jumpTo(est);
            }
          }
        }
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => converge(step + 1));
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => converge(0));
  }

  void _stepSearchMatch(
    List<ChatMessage> messages,
    List<_SearchMatchEntry> matches,
    int delta,
  ) {
    if (matches.isEmpty) {
      return;
    }
    final nextCursor = (_matchCursor + delta + matches.length) % matches.length;
    final target = matches[nextCursor];
    if (target.localIndex != null) {
      _setState(() => _matchCursor = nextCursor);
      _jumpToMessageIndex(messages, target.localIndex!);
    } else {
      _pendingJumpMsgId = target.message.msgId;
      widget.store.jumpToMessage(
        widget.store.activePeerId,
        target.message.msgId,
      );
      _setState(() {
        _matchCursor = nextCursor;
        _searchJumpListOpen = true;
      });
    }
  }

  void _selectJumpListEntry(
    List<ChatMessage> messages,
    List<_SearchMatchEntry> matches,
    int index,
  ) {
    if (index < 0 || index >= matches.length) {
      return;
    }
    final entry = matches[index];
    _setState(() {
      _matchCursor = index;
      _searchJumpListOpen = false;
    });
    if (entry.localIndex != null) {
      _jumpToMessageIndex(messages, entry.localIndex!);
      return;
    }
    _pendingJumpMsgId = entry.message.msgId;
    widget.store.jumpToMessage(
      widget.store.activePeerId,
      entry.message.msgId,
    );
  }

  void _runInChatSearch(
    String value,
    ChatStore store,
    List<ChatMessage> messages,
  ) {
    final hasFilters = _searchFromPeerId != 0 ||
        _searchMinDate != 0 ||
        _searchMaxDate != 0;
    if (hasFilters) {
      store.searchChatMessagesEx(
        store.activePeerId,
        value,
        fromPeerId: _searchFromPeerId,
        minDate: _searchMinDate,
        maxDate: _searchMaxDate,
      );
    } else {
      store.setInChatSearchQuery(value);
    }
    final nextMatches = _collectMergedMatches(
      messages,
      store.chatSearchResults,
      value,
    );
    _setState(() {
      _matchCursor = 0;
      if (value.trim().isEmpty && !hasFilters) {
        _searchJumpListOpen = false;
      }
    });
    if (nextMatches.isNotEmpty && nextMatches.first.localIndex != null) {
      final targetPeerId = store.activePeerId;
      final targetTopicId = store.activeTopicRootId;
      final targetMsgId = nextMatches.first.message.msgId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            widget.store.activePeerId != targetPeerId ||
            widget.store.activeTopicRootId != targetTopicId) {
          return;
        }
        final latestMessages = widget.store.visibleMessages;
        final idx = latestMessages.indexWhere((m) => m.msgId == targetMsgId);
        if (idx >= 0) {
          _jumpToMessageIndex(latestMessages, idx);
        }
      });
    }
  }

  void _onSearchQueryChanged(
    String value,
    ChatStore store,
    List<ChatMessage> messages,
  ) {
    _searchDebounceTimer?.cancel();
    if (value.trim().isEmpty) {
      _runInChatSearch(value, store, store.visibleMessages);
      return;
    }
    final targetPeerId = store.activePeerId;
    final targetTopicId = store.activeTopicRootId;
    _searchDebounceTimer = Timer(const Duration(milliseconds: 250), () {
      if (!mounted ||
          widget.store.activePeerId != targetPeerId ||
          widget.store.activeTopicRootId != targetTopicId) {
        return;
      }
      _runInChatSearch(value, widget.store, widget.store.visibleMessages);
    });
  }

  Future<void> _openSearchSenderPicker(
    ChatStore store,
    List<ChatMessage> messages,
  ) async {
    final seen = <int, ({int id, String name, int colorIndex, bool hasAvatar})>{};
    for (final m in messages.reversed) {
      if (m.fromId != 0 && !seen.containsKey(m.fromId)) {
        final name = m.fromName.trim().isNotEmpty
            ? m.fromName.trim()
            : 'User ${m.fromId}';
        seen[m.fromId] = (
          id: m.fromId,
          name: name,
          colorIndex: m.fromColorIndex,
          hasAvatar: m.fromHasAvatar,
        );
      }
      if (seen.length >= 40) break;
    }
    final senders = seen.values.toList(growable: false);
    final targetPeerId = store.activePeerId;
    final targetTopicId = store.activeTopicRootId;
    final chosen = await _showSearchSenderPickerDialog(
      context,
      store,
      senders,
      _searchFromPeerId,
    );
    if (!mounted ||
        chosen == null ||
        widget.store.activePeerId != targetPeerId ||
        widget.store.activeTopicRootId != targetTopicId) {
      return;
    }
    _setState(() {
      _searchFromPeerId = chosen.id;
      _searchFromPeerName = chosen.name;
    });
    _runInChatSearch(
      _searchController.text,
      widget.store,
      widget.store.visibleMessages,
    );
  }

  Future<void> _openSearchDatePicker(
    ChatStore store,
    List<ChatMessage> messages,
  ) async {
    final targetPeerId = store.activePeerId;
    final targetTopicId = store.activeTopicRootId;
    final chosen = await _showSearchDatePickerDialog(
      context,
      store.palette,
      store.config,
      initialMinDate: _searchMinDate,
    );
    if (!mounted ||
        chosen == null ||
        widget.store.activePeerId != targetPeerId ||
        widget.store.activeTopicRootId != targetTopicId) {
      return;
    }
    _setState(() {
      _searchMinDate = chosen.minDate;
      _searchMaxDate = chosen.maxDate;
      _searchDateLabel = chosen.label;
    });
    _runInChatSearch(
      _searchController.text,
      widget.store,
      widget.store.visibleMessages,
    );
  }
}
