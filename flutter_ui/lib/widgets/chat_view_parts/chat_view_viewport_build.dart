part of '../chat_view.dart';

extension _ChatViewViewportBuild on _ChatViewState {
  Widget _buildViewportContent({
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required PeerInfo? peerInfo,
    required List<ChatMessage> messages,
    required int hiddenCount,
    required bool isGroup,
    required bool isChannel,
    required bool savedTagActive,
    required List<ChatMessage> displayMessages,
    required double streamTopPadding,
    required double streamBottomPadding,
  }) {
    final mediaGallery = _memoMediaGallery;
    List<ChatMessage> albumGalleryFor(List<ChatMessage> albumMsgs) {
      if (mediaGallery.isEmpty) {
        return List<ChatMessage>.of(albumMsgs)
          ..sort((a, b) => a.msgId.compareTo(b.msgId));
      }
      final seen = <int>{for (final m in mediaGallery) m.msgId};
      final missing = albumMsgs.where((m) => !seen.contains(m.msgId)).toList();
      if (missing.isEmpty) {
        return mediaGallery;
      }
      return <ChatMessage>[...mediaGallery, ...missing]
        ..sort((a, b) => a.msgId.compareTo(b.msgId));
    }

    final Widget viewportContent;
    if (displayMessages.isEmpty) {
      if (_awaitingInitialHistory ||
          peerInfo == null ||
          (savedTagActive && store.savedTagSearchLoading)) {
        viewportContent = Center(
          child: ExteraM3Loader(
            color: p.accent,
            size: 32,
            enabled: config.newLoadingStyle,
          ),
        );
      } else {
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        viewportContent = Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: p.serviceBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              hiddenCount > 0
                  ? 'All messages hidden by filter'
                  : 'No messages here yet',
              style: TextStyle(
                color: p.serviceText,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        );
      }
    } else {
      final entries = _memoTimelineEntries;
      final showTopLoader = store.hasMoreOlder;
      final firstUnreadMsgIdx = _findFirstUnreadIndex(displayMessages);
      final firstUnreadId = firstUnreadMsgIdx != null
          ? displayMessages[firstUnreadMsgIdx].msgId
          : 0;
      int? firstUnreadEntryIndex;
      if (firstUnreadId > 0) {
        for (var ei = 0; ei < entries.length; ei++) {
          if (entries[ei].msgIds.any((id) => id >= firstUnreadId)) {
            firstUnreadEntryIndex = ei;
            break;
          }
        }
      }
      Map<String, int>? entryKeyToBuilderIndex;
      viewportContent = RepaintBoundary(
        child: NotificationListener<UserScrollNotification>(
          onNotification: (notification) {
            if (widget.store.config.hideKeyboardOnScroll &&
                notification.direction != ScrollDirection.idle &&
                _composerFocus.hasFocus) {
              _composerFocus.unfocus();
            }
            return false;
          },
          child: SmoothWheelScroll(
            controller: _scrollController,
            child: ListView.builder(
            controller: _scrollController,
            reverse: true,
            cacheExtent: PerformanceController.instance.policy.isPotato
                ? 250.0
                : 600.0,
            clipBehavior: Clip.hardEdge,
            padding: EdgeInsets.fromLTRB(
              12,
              streamTopPadding,
              12,
              streamBottomPadding,
            ),
            itemCount: entries.length + (showTopLoader ? 1 : 0),
            findChildIndexCallback: (Key key) {
              if (key is! ValueKey<String>) {
                return null;
              }
              if (showTopLoader && key.value == '__top_loader__') {
                return entries.length;
              }
              entryKeyToBuilderIndex ??= <String, int>{
                for (var i = 0; i < entries.length; i++)
                  '${entries[i].first.peerId}_${entries[i].first.msgId}':
                      entries.length - 1 - i,
              };
              return entryKeyToBuilderIndex![key.value];
            },
            itemBuilder: (context, index) {
            if (showTopLoader && index == entries.length) {
              return Padding(
                key: const ValueKey<String>('__top_loader__'),
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Center(
                  child: ExteraM3Loader(
                    color: p.accent,
                    size: 32,
                    enabled: config.newLoadingStyle,
                  ),
                ),
              );
            }

            final entryIndex = entries.length - 1 - index;
            final entry = entries[entryIndex];
            final olderEntry = entryIndex > 0 ? entries[entryIndex - 1] : null;
            final newerEntry = entryIndex + 1 < entries.length
                ? entries[entryIndex + 1]
                : null;

            final isFirstInGroup = olderEntry == null ||
                !_sameGroup(olderEntry.last, entry.first);
            final isLastInGroup = newerEntry == null ||
                !_sameGroup(entry.last, newerEntry.first);
            final showDateBefore = olderEntry == null ||
                !_isSameDay(olderEntry.first.date, entry.first.date);

            final Widget bubbleWidget;
            if (entry.isAlbum) {
              final albumMsgs = entry.album!;
              bubbleWidget = _AlbumBubble(
                album: albumMsgs,
                isFirstInGroup: isFirstInGroup,
                isLastInGroup: isLastInGroup,
                isGroup: isGroup,
                isChannel: isChannel,
                palette: p,
                store: store,
                searchHighlight:
                    store.inChatSearchOpen ? store.inChatSearchQuery : '',
                selectionMode: _selectionMode,
                selectedMsgIds: _selectedMsgIds,
                onToggleSelectItem: (id) => _toggleEntrySelection(<int>[id]),
                onReply: (targetMsg) {
                  store.setReplyingTo(targetMsg);
                  _composerFocus.requestFocus();
                },
                onJumpToReply: (replyMsgId) {
                  final idx =
                      messages.indexWhere((m) => m.msgId == replyMsgId);
                  if (idx >= 0) {
                    _jumpToMessageIndex(messages, idx);
                  } else {
                    _pendingJumpMsgId = replyMsgId;
                    store.jumpToMessage(store.activePeerId, replyMsgId);
                  }
                },
                onSwitchInline: _handleSwitchInline,
                onOpenTile: (tileMsg) {
                  showMediaViewerDialog(
                    context,
                    store,
                    initialMessage: tileMsg,
                    galleryMessages: albumGalleryFor(albumMsgs),
                  );
                },
              );
            } else {
              final msg = entry.message!;
              bubbleWidget = MessageBubble(
                key: ValueKey<String>('msg_${msg.peerId}_${msg.msgId}'),
                message: msg,
                isFirstInGroup: isFirstInGroup,
                isLastInGroup: isLastInGroup,
                isGroup: isGroup,
                isChannel: isChannel,
                palette: p,
                store: store,
                searchHighlight:
                    store.inChatSearchOpen ? store.inChatSearchQuery : '',
                onReply: () {
                  store.setReplyingTo(msg);
                  _composerFocus.requestFocus();
                },
                onJumpToReply: (replyMsgId) {
                  final idx =
                      messages.indexWhere((m) => m.msgId == replyMsgId);
                  if (idx >= 0) {
                    _jumpToMessageIndex(messages, idx);
                  } else {
                    _pendingJumpMsgId = replyMsgId;
                    store.jumpToMessage(store.activePeerId, replyMsgId);
                  }
                },
                onSwitchInline: _handleSwitchInline,
                onOpenPhoto: () {
                  showMediaViewerDialog(
                    context,
                    store,
                    initialMessage: msg,
                    galleryMessages: mediaGallery,
                  );
                },
              );
            }

            final selectableBubble = (_selectionMode && !entry.first.isService)
                ? _SelectableMessageWrapper(
                    palette: p,
                    selected: entry.msgIds.every(_selectedMsgIds.contains),
                    onTap: () => _toggleEntrySelection(entry.msgIds),
                    child: bubbleWidget,
                  )
                : (!_selectionMode &&
                        (!entry.first.isService ||
                            entry.first.mediaType == 'gift'))
                    ? _DoubleClickRowWrapper(
                        onDoubleTap: () =>
                            _executeDoubleTapAction(entry.first),
                        child: bubbleWidget,
                      )
                    : bubbleWidget;

            final isHighlighted = _highlightedMsgId != null &&
                entry.msgIds.contains(_highlightedMsgId);
            final highlightedBubble = isHighlighted
                ? AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: selectableBubble,
                  )
                : selectableBubble;

            final itemColumn = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (showDateBefore)
                  DateSeparator(
                    unixSec: entry.first.date,
                    palette: p,
                  ),
                if (firstUnreadEntryIndex == entryIndex)
                  _UnreadMessagesDivider(
                    palette: p,
                    config: config,
                  ),
                highlightedBubble,
              ],
            );

            final animateAppear = _newlyArrivedMsgIds.isNotEmpty &&
                entry.msgIds.any(_newlyArrivedMsgIds.contains) &&
                ExteraMotion.animationsEnabled(context);

            final entryIds = entry.msgIds;
            final constrained = RepaintBoundary(
              child: _NewMessageAppear(
                key: ValueKey<String>(
                  'appear_${entry.first.peerId}_${entry.first.msgId}',
                ),
                animate: animateAppear,
                isOut: entry.first.isOut,
                onComplete: animateAppear
                    ? () => _newlyArrivedMsgIds.removeAll(entryIds)
                    : null,
                child: itemColumn,
              ),
            );

            return _TrackedMessageSlot(
              key: ValueKey<String>(
                '${entry.first.peerId}_${entry.first.msgId}',
              ),
              msgIds: entry.msgIds,
              onMount: (id, ctx) => _mountedMessageContexts[id] = ctx,
              onUnmount: (id) => _mountedMessageContexts.remove(id),
              child: constrained,
            );
          },
        ),
        ),
        ),
      );
    }
    return viewportContent;
  }

  Widget _buildFabOverlay({
    required ExteraPalette p,
    required ExteraConfig config,
    required int activeUnreadCount,
    required bool isMuted,
    required double fabBottomOffset,
  }) {
    if (config.hideFloatingButton) {
      return const SizedBox.shrink();
    }
    final Widget fabOverlay = Positioned(
      right: 18,
      bottom: fabBottomOffset,
      child: ValueListenableBuilder<bool>(
        valueListenable: _showScrollToBottom,
        builder: (context, showBtn, _) {
          return IgnorePointer(
            ignoring: !showBtn,
            child: AnimatedSwitcher(
              duration: ExteraMotion.duration(
                context,
                ExteraSprings.snappyDuration,
              ),
              reverseDuration: ExteraMotion.duration(
                context,
                ExteraSprings.dismissDuration,
              ),
              switchInCurve: Curves.linear,
              switchOutCurve: Curves.linear,
              transitionBuilder: (child, animation) {
                final spring = CurvedAnimation(
                  parent: animation,
                  curve: ExteraSprings.snappy,
                  reverseCurve: Curves.easeIn,
                );
                return FadeTransition(
                  opacity: CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                    reverseCurve: Curves.easeIn,
                  ),
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.72, end: 1.0).animate(spring),
                    child: child,
                  ),
                );
              },
              child: showBtn
                  ? SelectionContainer.disabled(
                      key: const ValueKey<String>('scroll_fab_visible'),
                      child: _ScrollToBottomButton(
                        palette: p,
                        config: config,
                        unreadCount: activeUnreadCount,
                        isMuted: isMuted,
                        onTap: _scrollToBottom,
                      ),
                    )
                  : const SizedBox.shrink(
                      key: ValueKey<String>('scroll_fab_hidden'),
                    ),
            ),
          );
        },
      ),
    );
    return fabOverlay;
  }

  List<Widget> _buildFloatingOverlays({
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required List<ChatMessage> messages,
    required int hiddenCount,
    required bool hasFilterPill,
    required bool isComposerFloating,
    required List<_SearchMatchEntry> matches,
    required int serverOnlyCount,
    required double streamBottomPadding,
    required Widget bottomBarWidget,
    required Widget fabOverlay,
    required double filterPillTopOffset,
    required double toastTopOffset,
    required double jumpListTopOffset,
  }) {
    return <Widget>[
                      if (hasFilterPill)
                        _FilteredMessagesPillOverlay(
                          hiddenCount: hiddenCount,
                          showingFiltered: store.showFilteredMessages,
                          palette: p,
                          config: config,
                          topOffset: filterPillTopOffset,
                          onToggle: store.toggleShowFilteredMessages,
                        ),
                      if (store.inChatSearchOpen &&
                          _searchJumpListOpen &&
                          matches.isNotEmpty)
                        Positioned(
                          top: jumpListTopOffset,
                          right: 14,
                          child: SelectionContainer.disabled(
                            child: _SearchJumpListOverlay(
                              palette: p,
                              config: config,
                              matches: matches,
                              activeIndex: _matchCursor,
                              serverOnlyCount: serverOnlyCount,
                              onSelect: (idx) =>
                                  _selectJumpListEntry(messages, matches, idx),
                              onClose: () =>
                                  _setState(() => _searchJumpListOpen = false),
                            ),
                          ),
                        ),
                      _ToastPillOverlay(
                        message: store.toastMessage,
                        palette: p,
                        config: config,
                        topOffset: toastTopOffset,
                      ),
                      fabOverlay,
                      if (_emojiPickerOpen && !_selectionMode)
                        Positioned(
                          right: 20,
                          bottom: streamBottomPadding + 6,
                          child: SelectionContainer.disabled(
                            child: EmojiStickerPicker(
                              palette: p,
                              config: config,
                              store: store,
                              onEmojiSelected: _insertEmoji,
                              onCustomEmojiSelected: _insertCustomEmoji,
                              onClose: () {
                                _setState(() => _emojiPickerOpen = false);
                                store.setEmojiPickerOpen(false);
                              },
                            ),
                          ),
                        ),
                      if (isComposerFloating)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: bottomBarWidget,
                        ),
                      if (store.dragHoverActive)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: Container(
                              color: p.windowBg.withValues(alpha: 0.56),
                              alignment: Alignment.center,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 28,
                                  vertical: 22,
                                ),
                                decoration: BoxDecoration(
                                  color: p.cardBg.withValues(alpha: 0.94),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: p.accent,
                                    width: 1.5,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    SolarIcon(
                                      'attach',
                                      size: 32,
                                      color: p.accent,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Drop files to attach',
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: ExteraTypography.fontFamily(
                                          config.fontMode,
                                        ),
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
    ];
  }

  List<Widget> _buildRootOverlays({
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required bool isSavedMessages,
  }) {
    return <Widget>[
            if (_savedSublistsOpen &&
                isSavedMessages &&
                store.activeSavedSublistPeerId == 0)
              Positioned.fill(
                child: SavedSublistsPane(
                  store: store,
                  onClose: () => _setState(() => _savedSublistsOpen = false),
                ),
              ),
            if (_attachmentPreviewOpen && store.pendingAttachments.isNotEmpty)
              Positioned.fill(
                child: AttachmentPreviewDialog(
                  palette: p,
                  config: config,
                  store: store,
                  paths: store.pendingAttachments,
                  onRemove: (idx) {
                    store.removePendingAttachment(idx);
                    if (store.pendingAttachments.isEmpty && mounted) {
                      _setState(() => _attachmentPreviewOpen = false);
                    }
                  },
                  onSent: () {
                    if (mounted) {
                      _setState(() => _attachmentPreviewOpen = false);
                    }
                    _composerFocus.requestFocus();
                  },
                  onSend: (caption, compress) {
                    _setState(() => _attachmentPreviewOpen = false);
                    store.sendPendingAttachments(
                      caption: caption,
                      compressImages: compress,
                    );
                    _composerFocus.requestFocus();
                  },
                  onCancel: () {
                    _setState(() => _attachmentPreviewOpen = false);
                    store.clearPendingAttachments();
                    _composerFocus.requestFocus();
                  },
                ),
              ),
    ];
  }
}
