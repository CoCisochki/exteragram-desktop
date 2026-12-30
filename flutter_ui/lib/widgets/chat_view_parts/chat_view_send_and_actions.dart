part of '../chat_view.dart';

extension _ChatViewSendAndActions on _ChatViewState {
  void _send() {
    var text = _composerController.text;
    final hasCustom =
        _customEmojiSpans.isNotEmpty && widget.store.editingMessage == null;
    if (!hasCustom && widget.store.coreSettings.replaceEmoji && text.isNotEmpty) {
      text = _applyEmoticonReplacements(text);
    }
    if (widget.store.pendingAttachments.isNotEmpty &&
        widget.store.editingMessage == null) {
      _setState(() => _attachmentPreviewOpen = true);
      return;
    }
    if (text.trim().isEmpty) {
      return;
    }
    _draftBeforeEdit = null;
    _lastEditingMsgId = null;
    final editing = widget.store.editingMessage;
    final parsed = _parseComposerFormatting(text, _customEmojiSpans);
    final finalText = parsed.text.trim().isNotEmpty ? parsed.text : text;
    _customEmojiSpans.clear();
    if (editing != null) {
      widget.store.editMessageWithEntities(
        editing.peerId,
        editing.msgId,
        finalText,
        parsed.entities,
      );
    } else {
      final useEx = _disableWebPreview ||
          _invertMedia ||
          _replyQuoteText.isNotEmpty;
      if (useEx) {
        widget.store.sendTextExWithEntities(
          widget.store.activePeerId,
          finalText,
          parsed.entities,
          replyToMsgId: widget.store.replyingTo?.msgId ?? 0,
          topicRootId: widget.store.activeTopicRootId,
          quoteText: _replyQuoteText,
          disableWebPagePreview: _disableWebPreview,
          invertMedia: _invertMedia,
        );
        _replyQuoteText = '';
        _disableWebPreview = false;
        _invertMedia = false;
      } else if (parsed.entities.isNotEmpty && parsed.text.trim().isNotEmpty) {
        widget.store.sendTextWithEntities(finalText, parsed.entities);
      } else {
        widget.store.sendText(text);
      }
    }
    _draftSaveTimer?.cancel();
    _suppressDraftSave = true;
    _suppressEntitySync = true;
    _composerController.clear();
    _lastTrackedComposerText = '';
    _suppressEntitySync = false;
    _suppressDraftSave = false;
    if (editing == null) {
      widget.store.saveDraft(
        widget.store.activePeerId,
        '',
        topicRootId: widget.store.activeTopicRootId,
      );
    }
    _composerFocus.requestFocus();
  }

  Future<void> _scheduleSend() async {
    if (widget.store.editingMessage != null) {
      widget.store.showToast('Finish editing before scheduling');
      return;
    }
    final text = _composerController.text;
    final peerId = widget.store.activePeerId;
    if (text.trim().isEmpty || peerId == 0) {
      return;
    }
    final isUser = widget.store.peerInfo?.peerKind == 'user';
    final scheduledAt = await showScheduleDatePicker(
      context,
      widget.store.palette,
      widget.store.config,
      allowWhenOnline: isUser,
      fontFamily: ExteraTypography.fontFamily(widget.store.config.fontMode),
    );
    if (!mounted || scheduledAt == null) {
      return;
    }
    final parsed = _parseComposerFormatting(text, _customEmojiSpans);
    final finalText = parsed.text.trim().isNotEmpty ? parsed.text : text.trim();
    _customEmojiSpans.clear();
    if (_disableWebPreview ||
        _invertMedia ||
        _replyQuoteText.isNotEmpty ||
        parsed.entities.isNotEmpty) {
      widget.store.sendTextExWithEntities(
        peerId,
        finalText,
        parsed.entities,
        replyToMsgId: widget.store.replyingTo?.msgId ?? 0,
        topicRootId: widget.store.activeTopicRootId,
        quoteText: _replyQuoteText,
        scheduleDate: scheduledAt,
        disableWebPagePreview: _disableWebPreview,
        invertMedia: _invertMedia,
      );
      _replyQuoteText = '';
      _disableWebPreview = false;
      _invertMedia = false;
    } else {
      widget.store.sendScheduledText(
        peerId,
        finalText,
        scheduledAt,
        replyToMsgId: widget.store.replyingTo?.msgId ?? 0,
        topicRootId: widget.store.activeTopicRootId,
      );
    }
    _draftSaveTimer?.cancel();
    _suppressDraftSave = true;
    _composerController.clear();
    _suppressDraftSave = false;
    widget.store.saveDraft(
      peerId,
      '',
      topicRootId: widget.store.activeTopicRootId,
    );
    widget.store.setReplyingTo(null);
    widget.store.showToast('Message scheduled');
  }

  void _sendSilent() {
    final store = widget.store;
    final raw = _composerController.text;
    if (raw.trim().isNotEmpty &&
        store.editingMessage == null &&
        store.pendingAttachments.isEmpty) {
      final parsed = _parseComposerFormatting(raw, _customEmojiSpans);
      final finalText = parsed.text.trim().isNotEmpty ? parsed.text : raw;
      _customEmojiSpans.clear();
      store.sendTextExWithEntities(
        store.activePeerId,
        finalText,
        parsed.entities,
        replyToMsgId: store.replyingTo?.msgId ?? 0,
        topicRootId: store.activeTopicRootId,
        quoteText: _replyQuoteText,
        silent: true,
        disableWebPagePreview: _disableWebPreview,
        invertMedia: _invertMedia,
      );
      _replyQuoteText = '';
      _disableWebPreview = false;
      _invertMedia = false;
      _draftSaveTimer?.cancel();
      _suppressDraftSave = true;
      _suppressEntitySync = true;
      _composerController.clear();
      _lastTrackedComposerText = '';
      _suppressEntitySync = false;
      _suppressDraftSave = false;
      store.saveDraft(
        store.activePeerId,
        '',
        topicRootId: store.activeTopicRootId,
      );
      _composerFocus.requestFocus();
      store.showToast('Sent without sound');
      return;
    }
    final hasAttachments = store.pendingAttachments.isNotEmpty &&
        store.editingMessage == null;
    if (hasAttachments) {
      final peerId = store.activePeerId;
      final cleanPaths = store.pendingAttachments
          .map((path) => path.trim())
          .where((path) => path.isNotEmpty)
          .toList(growable: false);
      if (peerId == 0 || cleanPaths.isEmpty) {
        return;
      }
      final parsed = _parseComposerFormatting(raw, _customEmojiSpans);
      final finalCaption = parsed.text.trim().isNotEmpty ? parsed.text : raw;
      _customEmojiSpans.clear();
      final replyToMsgId = store.replyingTo?.msgId ?? 0;
      final topicRootId = store.activeTopicRootId;
      final imgPattern =
          RegExp(r'\.(jpe?g|png|webp|bmp)$', caseSensitive: false);
      final photoPaths = <String>[];
      final docPaths = <String>[];
      for (final path in cleanPaths) {
        if (imgPattern.hasMatch(path)) {
          photoPaths.add(path);
        } else {
          docPaths.add(path);
        }
      }
      String encodePaths(List<String> chunk) {
        if (!chunk.any((p) => p.contains(','))) {
          return chunk.join(',');
        }
        String escapeJson(String s) => s
            .replaceAll(r'\', r'\\')
            .replaceAll('"', r'\"')
            .replaceAll('\n', r'\n')
            .replaceAll('\r', r'\r')
            .replaceAll('\t', r'\t');
        return '[${chunk.map((p) => '"${escapeJson(p)}"').join(',')}]';
      }

      var captionSent = false;
      void dispatchSilent(List<String> group, {required bool asDocument}) {
        for (var start = 0; start < group.length; start += 10) {
          final end =
              (start + 10) < group.length ? (start + 10) : group.length;
          final chunk = group.sublist(start, end);
          store.sendMediaAdvanced(
            peerId,
            encodePaths(chunk),
            caption: captionSent ? '' : finalCaption,
            asDocument: asDocument,
            silent: true,
            replyToMsgId: replyToMsgId,
            topicRootId: topicRootId,
          );
          captionSent = true;
        }
      }

      if (imgPattern.hasMatch(cleanPaths.first)) {
        dispatchSilent(photoPaths, asDocument: false);
        dispatchSilent(docPaths, asDocument: true);
      } else {
        dispatchSilent(docPaths, asDocument: true);
        dispatchSilent(photoPaths, asDocument: false);
      }
      store.clearPendingAttachments(deleteTempFiles: false);
      _replyQuoteText = '';
      _disableWebPreview = false;
      _invertMedia = false;
      _draftSaveTimer?.cancel();
      _suppressDraftSave = true;
      _suppressEntitySync = true;
      _composerController.clear();
      _lastTrackedComposerText = '';
      _suppressEntitySync = false;
      _suppressDraftSave = false;
      store.saveDraft(
        peerId,
        '',
        topicRootId: topicRootId,
      );
      _composerFocus.requestFocus();
      store.showToast('Sent without sound');
      return;
    }
    if (raw.trim().isEmpty) {
      return;
    }
    _send();
  }

  bool _isMessagePinned(ChatMessage msg) {
    final peerId = msg.peerId;
    final topicId = widget.store.activeTopicRootId;
    final key = (peerId: peerId, topicId: topicId);
    if (peerId == 0 || msg.msgId <= 0) {
      return false;
    }
    if (topicId != 0 && msg.topicRootId != 0 && msg.topicRootId != topicId) {
      return false;
    }
    if ((_unpinnedMsgIdsByThread[key]?.contains(msg.msgId) ?? false)) {
      return false;
    }
    if (_pinnedByThread[key]?.any((m) => m.msgId == msg.msgId) ?? false) {
      return true;
    }
    return widget.store
        .pinnedMessagesFor(peerId, topicRootId: topicId)
        .any((m) =>
            m.msgId == msg.msgId &&
            (topicId == 0 || m.topicRootId == 0 || m.topicRootId == topicId));
  }

  void _executeDoubleTapAction(ChatMessage msg) {
    if (_selectionMode) {
      return;
    }
    if (msg.isService && msg.mediaType != 'gift') {
      return;
    }
    final config = widget.store.config;
    switch (config.doubleTapAction) {
      case DoubleTapAction.reply:
        widget.store.setReplyingTo(msg);
        _composerFocus.requestFocus();
        break;
      case DoubleTapAction.copy:
        if (msg.text.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: msg.text));
          widget.store.showToast('Copied to clipboard');
        }
        break;
      case DoubleTapAction.delete:
        unawaited(showDeleteMessageConfirmDialog(context, widget.store, msg));
        break;
      case DoubleTapAction.reactions:
        final avail = widget.store.availableReactionsFor(msg.peerId);
        if (avail.loaded && avail.allowedType == 'none') {
          break;
        }
        final token = avail.defaultReactionCustomId != 0
            ? 'custom:${avail.defaultReactionCustomId}'
            : (avail.defaultReaction.isNotEmpty ? avail.defaultReaction : '👍');
        widget.store.toggleReaction(msg, token);
        break;
    }
  }

  void _registerPinnedMessage(ChatMessage msg) {
    final peerId = msg.peerId;
    if (peerId == 0 || msg.msgId <= 0) {
      return;
    }
    final topicId = msg.topicRootId != 0
        ? msg.topicRootId
        : widget.store.activeTopicRootId;
    final key = (peerId: peerId, topicId: topicId);
    _setState(() {
      _unpinnedMsgIdsByThread[key]?.remove(msg.msgId);
      final list = _pinnedByThread.putIfAbsent(key, () => <ChatMessage>[]);
      list.removeWhere((m) => m.msgId == msg.msgId);
      list.insert(0, msg);
      _activePinIndex = 0;
      _pinCacheVersion++;
    });
  }

  List<ChatMessage> _resolvePinnedMessages(
    int peerId,
    List<ChatMessage> messages, {
    int topicRootId = 0,
  }) {
    if (peerId == 0) {
      return const <ChatMessage>[];
    }
    final serverPins = widget.store.pinnedMessagesFor(
      peerId,
      topicRootId: topicRootId,
    );
    if (identical(_memoPinnedMessagesRef, messages) &&
        identical(_memoServerPinnedRef, serverPins) &&
        _memoPinnedPeerId == peerId &&
        _memoPinnedTopicId == topicRootId &&
        _memoPinnedVersion == _pinCacheVersion) {
      return _memoPinnedMessages;
    }
    final key = (peerId: peerId, topicId: topicRootId);
    final unpinned = _unpinnedMsgIdsByThread[key] ?? const <int>{};
    final byId = <int, ChatMessage>{};
    for (final m in messages) {
      if (!m.isService && (topicRootId == 0 || m.topicRootId == topicRootId)) {
        byId[m.msgId] = m;
      }
    }

    final result = <ChatMessage>[];
    final seen = <int>{};

    final tracked = _pinnedByThread[key] ?? const <ChatMessage>[];
    for (final m in tracked) {
      if ((topicRootId == 0 || m.topicRootId == 0 || m.topicRootId == topicRootId) &&
          !unpinned.contains(m.msgId) &&
          seen.add(m.msgId)) {
        result.add(byId[m.msgId] ?? m);
      }
    }

    for (final m in serverPins) {
      if ((topicRootId == 0 || m.topicRootId == 0 || m.topicRootId == topicRootId) &&
          !unpinned.contains(m.msgId) &&
          seen.add(m.msgId)) {
        result.add(byId[m.msgId] ?? m);
      }
    }

    for (var i = messages.length - 1; i >= 0; i--) {
      final m = messages[i];
      if (!m.isService || m.replyToMsgId <= 0) {
        continue;
      }
      if (topicRootId != 0 && m.topicRootId != topicRootId) {
        continue;
      }
      if (!m.text.toLowerCase().contains('pinned')) {
        continue;
      }
      final target = byId[m.replyToMsgId];
      if (target != null &&
          !unpinned.contains(target.msgId) &&
          seen.add(target.msgId)) {
        result.add(target);
      }
    }
    _memoPinnedPeerId = peerId;
    _memoPinnedTopicId = topicRootId;
    _memoPinnedVersion = _pinCacheVersion;
    _memoPinnedMessagesRef = messages;
    _memoServerPinnedRef = serverPins;
    _memoPinnedMessages = result;
    return result;
  }

  void _unregisterPinnedMessage(ChatMessage msg) {
    final topicId = msg.topicRootId != 0
        ? msg.topicRootId
        : widget.store.activeTopicRootId;
    final key = (peerId: msg.peerId, topicId: topicId);
    _setState(() {
      _unpinnedMsgIdsByThread
          .putIfAbsent(key, () => <int>{})
          .add(msg.msgId);
      _pinnedByThread[key]?.removeWhere((m) => m.msgId == msg.msgId);
      _activePinIndex = 0;
      _pinCacheVersion++;
    });
  }

  void _jumpToPinned(
    List<ChatMessage> messages,
    List<ChatMessage> pinnedList,
  ) {
    if (pinnedList.isEmpty) {
      return;
    }
    final safeIdx = _activePinIndex.clamp(0, pinnedList.length - 1);
    final target = pinnedList[safeIdx];
    final localIdx = messages.indexWhere((m) => m.msgId == target.msgId);
    if (localIdx >= 0) {
      _jumpToMessageIndex(messages, localIdx);
    } else {
      _pendingJumpMsgId = target.msgId;
      widget.store.jumpToMessage(widget.store.activePeerId, target.msgId);
    }
    if (pinnedList.length > 1) {
      _setState(() {
        _activePinIndex = (safeIdx + 1) % pinnedList.length;
      });
    }
  }

  void _enterSelectionWith(ChatMessage? msg) {
    _setState(() {
      _selectionMode = true;
      _emojiPickerOpen = false;
      if (msg != null && !msg.isService) {
        _selectedMsgIds.add(msg.msgId);
      }
    });
  }

  void _toggleEntrySelection(List<int> msgIds) {
    _setState(() {
      final allSelected = msgIds.every(_selectedMsgIds.contains);
      if (allSelected) {
        _selectedMsgIds.removeAll(msgIds);
      } else {
        _selectedMsgIds.addAll(msgIds);
      }
      if (_selectedMsgIds.isEmpty) {
        _selectionMode = false;
      }
    });
  }

  void _exitSelectionMode() {
    if (!_selectionMode && _selectedMsgIds.isEmpty) {
      return;
    }
    _setState(() {
      _selectionMode = false;
      _selectedMsgIds.clear();
    });
  }

  List<ChatMessage> _selectedMessagesInOrder(List<ChatMessage> messages) {
    if (_selectedMsgIds.isEmpty) {
      return const <ChatMessage>[];
    }
    return messages
        .where((m) => !m.isService && _selectedMsgIds.contains(m.msgId))
        .toList(growable: false);
  }

  void _cancelSavePicker() {
    final listener = _activeSavePickerListener;
    if (listener != null) {
      widget.store.savePathPickedNotifier.removeListener(listener);
      _activeSavePickerListener = null;
    }
    _activeSavePickerTimeout?.cancel();
    _activeSavePickerTimeout = null;
  }

  void _saveSelectedMedia(List<ChatMessage> messages) {
    final store = widget.store;
    final peerId = store.activePeerId;
    if (peerId == 0) {
      return;
    }
    final mediaMsgIds = _selectedMessagesInOrder(messages)
        .where(_ChatViewState._isSavableMedia)
        .map((m) => m.msgId)
        .toList(growable: false);
    if (mediaMsgIds.isEmpty) {
      return;
    }
    _cancelSavePicker();
    final reqId = DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;
    late final VoidCallback listener;
    listener = () {
      final payload = store.savePathPickedNotifier.value;
      if (payload == null) {
        return;
      }
      final pickedId = (payload['requestId'] as num?)?.toInt() ?? -1;
      if (pickedId != reqId) {
        return;
      }
      _cancelSavePicker();
      final destPath = (payload['path'] as String? ?? '').trim();
      if (destPath.isEmpty) {
        return;
      }
      final destDir = Directory(destPath).existsSync()
          ? destPath
          : (File(destPath).parent.path.isNotEmpty
              ? File(destPath).parent.path
              : (Platform.environment['HOME'] ??
                  Platform.environment['USERPROFILE'] ??
                  Directory.systemTemp.path));
      if (destDir.isEmpty) {
        return;
      }
      store.saveMediaBatch(peerId, mediaMsgIds, destDir);
      store.showToast(
        mediaMsgIds.length == 1
            ? 'Saving 1 media file…'
            : 'Saving ${mediaMsgIds.length} media files…',
      );
      if (mounted) {
        _exitSelectionMode();
      }
    };
    _activeSavePickerListener = listener;
    _activeSavePickerTimeout = Timer(const Duration(minutes: 5), () {
      _cancelSavePicker();
    });
    store.savePathPickedNotifier.addListener(listener);
    store.pickSavePath(
      reqId,
      suggestedName: mediaMsgIds.length == 1
          ? 'media_${mediaMsgIds.first}'
          : 'selected_media',
    );
  }

  void _copySelectedMessages(List<ChatMessage> messages) {
    final selected = _selectedMessagesInOrder(messages);
    final parts = selected
        .where((m) => m.text.trim().isNotEmpty)
        .map((m) => m.text)
        .toList(growable: false);
    if (parts.isEmpty) {
      widget.store.showToast('No text in selected messages');
      return;
    }
    Clipboard.setData(ClipboardData(text: parts.join('\n\n')));
    widget.store.showToast(
      parts.length == 1
          ? 'Copied 1 message'
          : 'Copied ${parts.length} messages',
    );
    _exitSelectionMode();
  }

  Future<void> _forwardSelectedMessages(
    BuildContext context,
    List<ChatMessage> messages,
  ) async {
    final selected = _selectedMessagesInOrder(messages);
    if (selected.isEmpty) {
      return;
    }
    await showForwardPickerDialog(
      context,
      widget.store,
      selected.first,
      extraMessages: selected.length > 1 ? selected : null,
      onForwarded: _exitSelectionMode,
    );
  }

  Future<void> _deleteSelectedMessages(
    BuildContext buttonContext,
    List<ChatMessage> messages,
  ) async {
    final selected = _selectedMessagesInOrder(messages);
    if (selected.isEmpty) {
      return;
    }
    final peerInfo = widget.store.peerInfo;
    final isPrivateUserChat = peerInfo != null &&
        peerInfo.peerId == widget.store.activePeerId &&
        peerInfo.peerKind == 'user';
    final isSavedMessages =
        widget.store.activePeerId == widget.store.session.selfId;
    final canDeleteAll = !isSavedMessages &&
        selected.every((m) => m.isOut || isPrivateUserChat);

    final renderObj = buttonContext.findRenderObject();
    final anchor = renderObj is RenderBox
        ? renderObj.localToGlobal(Offset(renderObj.size.width, -96))
        : const Offset(320, 420);
    final p = widget.store.palette;
    final config = widget.store.config;
    final choice = await showExteraGlassMenu<String>(
      context: buttonContext,
      anchorGlobal: anchor,
      palette: p,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: ExteraTypography.fontFamily(config.fontMode),
      width: 224.0,
      options: <({String value, String label, bool selected, String? icon})>[
        const (
          value: 'me',
          label: 'Delete for me',
          selected: false,
          icon: 'delete',
        ),
        if (canDeleteAll)
          const (
            value: 'all',
            label: 'Delete for everyone',
            selected: false,
            icon: 'delete',
          ),
      ],
    );
    if (!mounted || choice == null) {
      return;
    }
    final revoke = choice == 'all';
    for (final m in selected) {
      widget.store.deleteMessage(m, revoke: revoke);
    }
    widget.store.showToast(
      selected.length == 1
          ? 'Deleted 1 message'
          : 'Deleted ${selected.length} messages',
    );
    _exitSelectionMode();
  }
}
