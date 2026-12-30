part of '../chat_view.dart';

extension _ChatViewListeners on _ChatViewState {
  void _onResolvedUsername() {
    if (!mounted) {
      return;
    }
    final payload = widget.store.resolvedUsernameNotifier.value;
    if (payload == null || identical(payload, _lastResolvedUsernamePayload)) {
      return;
    }
    final seq = (payload['seq'] as int?) ?? -1;
    if (seq >= 0 && seq == _lastResolvedUsernameSeq) {
      return;
    }
    _lastResolvedUsernamePayload = payload;
    _lastResolvedUsernameSeq = seq;
    final peerId = parseUint64Id(payload['peerId']);
    if (peerId == 0) {
      final uname = (payload['username'] as String? ?? '').trim();
      final err = (payload['error'] as String? ?? '').trim();
      final errUpper = err.toUpperCase();
      final isPlainNotFound = err.isEmpty ||
          errUpper == 'PEER_NOT_FOUND' ||
          errUpper == 'USERNAME_NOT_OCCUPIED';
      widget.store.showToast(
        isPlainNotFound
            ? (uname.isNotEmpty ? '@$uname not found' : 'Username not found')
            : err,
      );
      return;
    }
    final isUser = payload['isUser'] == true || payload['peerKind'] == 'user';
    if (isUser) {
      showPeerProfileModal(context, widget.store, peerId: peerId);
    } else {
      widget.store.openChat(peerId);
    }
  }

  void _onClipboardPaste() {
    if (!mounted) {
      return;
    }
    final payload = widget.store.clipboardPasteNotifier.value;
    if (payload == null || identical(payload, _lastClipboardPastePayload)) {
      return;
    }
    _lastClipboardPastePayload = payload;
    final kind = (payload['kind'] as String? ?? '').toLowerCase();
    final rawPaths = payload['paths'] as List<dynamic>? ?? const <dynamic>[];
    final paths = rawPaths
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .toList(growable: false);
    if ((kind == 'files' || kind == 'image') && paths.isNotEmpty) {
      final currentText = _composerController.text.trim();
      if (currentText.isNotEmpty) {
        final rawJoined = paths.join('\n').trim();
        final uriJoined = paths.map((p) => Uri.file(p).toString()).join('\n');
        final matchesPath = currentText == rawJoined ||
            currentText == uriJoined ||
            (paths.length == 1 &&
                (currentText == paths.first.trim() ||
                    currentText == Uri.file(paths.first).toString()));
        if (matchesPath) {
          _suppressEntitySync = true;
          _composerController.clear();
          _lastTrackedComposerText = '';
          _suppressEntitySync = false;
        }
      }
      widget.store.addPendingAttachments(paths);
      _setState(() => _attachmentPreviewOpen = true);
    } else if (kind == 'none' && _composerFocus.hasFocus) {
      unawaited(_pastePlainTextFallback());
    }
  }

  Future<void> _pastePlainTextFallback() async {
    final targetPeerId = widget.store.activePeerId;
    final targetTopicId = widget.store.activeTopicRootId;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (!mounted ||
        text == null ||
        text.isEmpty ||
        widget.store.activePeerId != targetPeerId ||
        widget.store.activeTopicRootId != targetTopicId) {
      return;
    }
    final value = _composerController.value;
    final sel = value.selection;
    final start = sel.isValid
        ? math.min(sel.start, sel.end).clamp(0, value.text.length).toInt()
        : value.text.length;
    final end = sel.isValid
        ? math.max(sel.start, sel.end).clamp(0, value.text.length).toInt()
        : value.text.length;
    _composerController.value = TextEditingValue(
      text: value.text.replaceRange(start, end, text),
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  void _onJumpReady() {
    if (!mounted) {
      return;
    }
    final ev = widget.store.jumpReadyNotifier.value;
    if (ev.peerId != widget.store.activePeerId || ev.msgId <= 0) {
      return;
    }
    final messages = widget.store.visibleMessages;
    final idx = messages.indexWhere((m) => m.msgId == ev.msgId);
    if (idx >= 0) {
      _pendingJumpMsgId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _jumpToMessageIndex(widget.store.visibleMessages, idx);
        }
      });
    } else {
      _pendingJumpMsgId = ev.msgId;
    }
  }

  void _onCloseEmojiPickerTick() {
    if (_emojiPickerOpen && mounted) {
      _setState(() {
        _emojiPickerOpen = false;
      });
      widget.store.setEmojiPickerOpen(false);
    }
  }

  void _flushPendingDraft() {
    if (_draftSaveTimer == null || !_draftSaveTimer!.isActive) {
      _draftSaveTimer = null;
      return;
    }
    _draftSaveTimer!.cancel();
    _draftSaveTimer = null;
    if (_pendingDraftPeerId != 0) {
      final pid = _pendingDraftPeerId;
      final tid = _pendingDraftTopicId;
      final txt = _pendingDraftText;
      final rid = _pendingDraftReplyId;
      _pendingDraftPeerId = 0;
      widget.store.saveDraft(pid, txt, replyToMsgId: rid, topicRootId: tid);
    }
  }

  void _onComposerTextChanged() {
    final text = _composerController.text;
    if (!_suppressEntitySync && text != _lastTrackedComposerText) {
      if (_customEmojiSpans.isNotEmpty) {
        final oldText = _lastTrackedComposerText;
        var prefix = 0;
        final minLen = math.min(oldText.length, text.length);
        while (prefix < minLen &&
            oldText.codeUnitAt(prefix) == text.codeUnitAt(prefix)) {
          prefix++;
        }
        var oldSuffix = oldText.length;
        var newSuffix = text.length;
        while (oldSuffix > prefix &&
            newSuffix > prefix &&
            oldText.codeUnitAt(oldSuffix - 1) ==
                text.codeUnitAt(newSuffix - 1)) {
          oldSuffix--;
          newSuffix--;
        }
        final delta = newSuffix - oldSuffix;
        for (var i = _customEmojiSpans.length - 1; i >= 0; i--) {
          final span = _customEmojiSpans[i];
          final spanEnd = span.offset + span.length;
          if (spanEnd <= prefix) {
            continue;
          }
          if (span.offset >= oldSuffix) {
            span.offset += delta;
          } else {
            _customEmojiSpans.removeAt(i);
          }
        }
      }
      _lastTrackedComposerText = text;
    }
    if (_suppressDraftSave || widget.store.editingMessage != null) {
      return;
    }
    final peerId = widget.store.activePeerId;
    final topicId = widget.store.activeTopicRootId;
    if (peerId == 0) {
      return;
    }
    _draftSaveTimer?.cancel();
    final replyId = widget.store.replyingTo?.msgId ?? 0;
    _pendingDraftPeerId = peerId;
    _pendingDraftTopicId = topicId;
    _pendingDraftText = text;
    _pendingDraftReplyId = replyId;
    _draftSaveTimer = Timer(const Duration(milliseconds: 500), () {
      _draftSaveTimer = null;
      _pendingDraftPeerId = 0;
      if (mounted &&
          widget.store.activePeerId == peerId &&
          widget.store.activeTopicRootId == topicId) {
        widget.store.saveDraft(
          peerId,
          text,
          replyToMsgId: replyId,
          topicRootId: topicId,
        );
      }
    });
  }

  void _onChatJumpTick() {
    if (!mounted || widget.store.activePeerId == 0 || _needsInitialUnreadScroll) {
      return;
    }
    final store = widget.store;
    final peerId = store.activePeerId;
    final isSavedMessages =
        peerId != 0 && peerId == store.session.selfId;
    final savedTagActive = isSavedMessages &&
        (store.savedTagSearchMessages.isNotEmpty ||
            store.savedTagSearchLoading);
    final displayMessages =
        savedTagActive ? store.savedTagSearchMessages : store.visibleMessages;
    if (displayMessages.isEmpty) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.store.activePeerId != peerId) {
        return;
      }
      _jumpToFirstUnread(displayMessages, animate: true);
    });
  }

  void _onStoreChanged() {
    final store = widget.store;
    final pendingCount = store.pendingAttachments.length;
    if (pendingCount > _lastPendingAttachmentCount && pendingCount > 0) {
      if (mounted) {
        _setState(() => _attachmentPreviewOpen = true);
      } else {
        _attachmentPreviewOpen = true;
      }
    } else if (pendingCount == 0 && _attachmentPreviewOpen) {
      if (mounted) {
        _setState(() => _attachmentPreviewOpen = false);
      } else {
        _attachmentPreviewOpen = false;
      }
    }
    _lastPendingAttachmentCount = pendingCount;

    if (store.activePeerId != _lastObservedPeerId ||
        store.activeTopicRootId != _lastObservedTopicRootId) {
      _flushPendingDraft();
      _lastObservedPeerId = store.activePeerId;
      _lastObservedTopicRootId = store.activeTopicRootId;
      _pendingScrollToBottom = false;
      _searchDebounceTimer?.cancel();
      _activePinIndex = 0;
      _customEmojiSpans.clear();
      _highlightedMsgId = null;
      _highlightTimer?.cancel();
      if (_lastEditingMsgId != null) {
        final restored = _draftBeforeEdit ?? '';
        _draftBeforeEdit = null;
        _lastEditingMsgId = null;
        _suppressDraftSave = true;
        _suppressEntitySync = true;
        _composerController.value = TextEditingValue(
          text: restored,
          selection: TextSelection.collapsed(offset: restored.length),
        );
        _lastTrackedComposerText = restored;
        _suppressEntitySync = false;
        _suppressDraftSave = false;
      }
      if (_emojiPickerOpen ||
          _searchJumpListOpen ||
          _pendingJumpMsgId != null ||
          _selectionMode ||
          _selectedMsgIds.isNotEmpty) {
        if (mounted) {
          _setState(() {
            _emojiPickerOpen = false;
            widget.store.setEmojiPickerOpen(false);
            _searchJumpListOpen = false;
            _pendingJumpMsgId = null;
            _selectionMode = false;
            _selectedMsgIds.clear();
          });
        }
      }
    }

    _maybeScheduleThreadSideEffects(store);

    if (_pendingScrollToBottom && !store.hasMoreNewer && store.activePeerId != 0) {
      _pendingScrollToBottom = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.store.hasMoreNewer) {
          _scrollToBottom();
        }
      });
    }

    _syncEditingState(store);

    if (store.activePeerId != 0 &&
        store.editingMessage == null &&
        (_lastDraftSyncedPeerId != store.activePeerId ||
            _lastDraftSyncedTopicId != store.activeTopicRootId ||
            _lastDraftSyncSeq != store.draftSyncSeq)) {
      final peerOrTopicChanged = _lastDraftSyncedPeerId != store.activePeerId ||
          _lastDraftSyncedTopicId != store.activeTopicRootId;
      if (peerOrTopicChanged) {
        _flushPendingDraft();
      }
      if (store.draftPendingForActiveThread) {
        return;
      }
      if (!peerOrTopicChanged &&
          _draftSaveTimer != null &&
          _pendingDraftPeerId == store.activePeerId &&
          _pendingDraftTopicId == store.activeTopicRootId) {
        _lastDraftSyncSeq = store.draftSyncSeq;
        return;
      }
      _lastDraftSyncedPeerId = store.activePeerId;
      _lastDraftSyncedTopicId = store.activeTopicRootId;
      _lastDraftSyncSeq = store.draftSyncSeq;
      if (peerOrTopicChanged || _composerController.text.isEmpty) {
        _draftSaveTimer?.cancel();
        _draftSaveTimer = null;
        _pendingDraftPeerId = 0;
        _suppressDraftSave = true;
        _suppressEntitySync = true;
        final draft = store.activeDraftText;
        _customEmojiSpans.clear();
        _composerController.value = TextEditingValue(
          text: draft,
          selection: TextSelection.collapsed(offset: draft.length),
        );
        _lastTrackedComposerText = draft;
        _suppressEntitySync = false;
        _suppressDraftSave = false;
        final draftReplyId = store.activeDraftReplyId;
        if (draftReplyId > 0 && store.replyingTo == null) {
          final targetPeerId = store.activePeerId;
          final targetTopicId = store.activeTopicRootId;
          ChatMessage? match;
          for (final m in store.visibleMessages) {
            if (m.msgId == draftReplyId) {
              match = m;
              break;
            }
          }
          if (match != null) {
            final replyTarget = match;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted &&
                  widget.store.activePeerId == targetPeerId &&
                  widget.store.activeTopicRootId == targetTopicId &&
                  widget.store.replyingTo == null) {
                widget.store.setReplyingTo(replyTarget);
              }
            });
          }
        }
      }
    }

    if (_pendingJumpMsgId != null &&
        _lastJumpCheckMessagesTick != store.messagesTick.value) {
      _lastJumpCheckMessagesTick = store.messagesTick.value;
      final targetId = _pendingJumpMsgId!;
      final idx = store.visibleMessages.indexWhere((m) => m.msgId == targetId);
      if (idx >= 0) {
        _pendingJumpMsgId = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _jumpToMessageIndex(widget.store.visibleMessages, idx);
          }
        });
      }
    }
  }

  void _maybeScheduleThreadSideEffects(ChatStore store) {
    final peerId = store.activePeerId;
    final topicId = store.activeTopicRootId;
    if (peerId == 0) {
      _lastLoadedPinnedToken = '';
      _initialHistoryTimer?.cancel();
      _awaitingInitialHistory = false;
      return;
    }
    final token = '$peerId:$topicId';
    if (token == _lastLoadedPinnedToken) {
      return;
    }
    _lastLoadedPinnedToken = token;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          widget.store.activePeerId != peerId ||
          widget.store.activeTopicRootId != topicId ||
          _lastLoadedPinnedToken != token) {
        return;
      }
      widget.store.loadPinnedMessages(peerId, topicRootId: topicId);
      if (widget.store.messages.isEmpty) {
        _startInitialHistoryWindow();
      }
    });
  }

  void _startInitialHistoryWindow() {
    _initialHistoryTimer?.cancel();
    _awaitingInitialHistory = true;
    _initialHistoryTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted && _awaitingInitialHistory) {
        _setState(() => _awaitingInitialHistory = false);
      }
    });
  }

  int _activeDialogUnreadCount(ChatStore store) {
    final pid = store.activePeerId;
    if (pid == 0) {
      return 0;
    }
    for (final d in store.dialogs) {
      if (d.peerId == pid) {
        return d.unreadCount;
      }
    }
    return 0;
  }

  void _onScroll() {
    if (!_scrollController.hasClients) {
      return;
    }
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 260) {
      widget.store.loadOlderMessages();
    }
    if (pos.pixels <= 160 && widget.store.hasMoreNewer) {
      final now = DateTime.now();
      if (now.difference(_lastLoadNewerAt).inMilliseconds >= 250) {
        _lastLoadNewerAt = now;
        widget.store.loadNewerMessages();
      }
    }
    final suppressRead = widget.store.config.ayuGhostEnabled &&
        widget.store.config.ayuDontReadMessages;
    if (!suppressRead &&
        pos.pixels <= 48 &&
        !widget.store.hasMoreNewer &&
        !_didMarkReadOnCurrentChat &&
        widget.store.activePeerId != 0) {
      if (widget.store.activeTopicRootId != 0) {
        _didMarkReadOnCurrentChat = true;
        widget.store.markTopicRead(
          widget.store.activePeerId,
          widget.store.activeTopicRootId,
        );
      } else if (_activeDialogUnreadCount(widget.store) > 0 ||
          widget.store.readInboxMaxId > 0) {
        _didMarkReadOnCurrentChat = true;
        widget.store.markActiveChatRead();
      }
    }
    final showBtn = pos.pixels > 200 || widget.store.hasMoreNewer;
    if (showBtn != _showScrollToBottom.value) {
      _showScrollToBottom.value = showBtn;
    }
  }

  void _handleSwitchInline(String query) {
    final trimmed = query.trim();
    final botUsername = widget.store.peerInfo?.username.trim() ?? '';
    final inserted = botUsername.isNotEmpty
        ? '@$botUsername ${trimmed.isNotEmpty ? '$trimmed ' : ''}'
        : trimmed;
    _customEmojiSpans.clear();
    if (widget.store.editingMessage != null) {
      _draftBeforeEdit = null;
      _lastEditingMsgId = null;
      widget.store.setEditingMessage(null);
    }
    _suppressEntitySync = true;
    _composerController.value = TextEditingValue(
      text: inserted,
      selection: TextSelection.collapsed(offset: inserted.length),
    );
    _lastTrackedComposerText = inserted;
    _suppressEntitySync = false;
    _composerFocus.requestFocus();
  }
}
