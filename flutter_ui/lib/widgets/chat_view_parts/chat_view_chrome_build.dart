part of '../chat_view.dart';

extension _ChatViewChromeBuild on _ChatViewState {
  Widget _buildTopChrome({
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required PeerInfo? peerInfo,
    required List<ChatMessage> messages,
    required int activeUnreadCount,
    required bool isMuted,
    required List<ChatMessage> pinnedMessages,
    required int safePinIdx,
    required ChatMessage? activePinnedMessage,
    required Uint8List? pinnedThumb,
    required List<_SearchMatchEntry> matches,
    required int serverOnlyCount,
    required bool translationEnabled,
    required String translateTargetLang,
    required bool showTranslationBar,
    required bool isSavedMessages,
  }) {
    final topChrome = SelectionContainer.disabled(
      child: _ChatHeaderChrome(
        store: store,
        palette: p,
        config: config,
        peerInfo: peerInfo,
        activeUnreadCount: activeUnreadCount,
        isMuted: isMuted,
        selectionMode: _selectionMode,
        onToggleSelectionMode: () {
          if (_selectionMode) {
            _exitSelectionMode();
          } else {
            _enterSelectionWith(null);
          }
        },
        pinnedMessage: activePinnedMessage,
        pinnedIndex: safePinIdx,
        pinnedTotal: pinnedMessages.length,
        pinnedThumb: pinnedThumb,
        onTapPinned: () => _jumpToPinned(messages, pinnedMessages),
        onOpenPinnedSheet: () {
          final peerId = store.activePeerId;
          if (peerId == 0) {
            return;
          }
          final topicId = store.activeTopicRootId;
          store.loadPinnedMessages(peerId, topicRootId: topicId);
          showPinnedMessagesSheet(
            context,
            store,
            peerId: peerId,
            fallbackPinned: pinnedMessages,
            onJumpToMessage: (m) {
              final localIdx =
                  messages.indexWhere((x) => x.msgId == m.msgId);
              if (localIdx >= 0) {
                _jumpToMessageIndex(messages, localIdx);
              } else {
                _pendingJumpMsgId = m.msgId;
                store.jumpToMessage(peerId, m.msgId);
              }
            },
            onUnpinMessage: _unregisterPinnedMessage,
            onUnpinAll: () {
              final key = (peerId: peerId, topicId: topicId);
              _setState(() {
                for (final m in pinnedMessages) {
                  _unpinnedMsgIdsByThread
                      .putIfAbsent(key, () => <int>{})
                      .add(m.msgId);
                }
                _pinnedByThread[key]?.clear();
                _activePinIndex = 0;
                _pinCacheVersion++;
              });
            },
          );
        },
        searchController: _searchController,
        searchFocus: _searchFocus,
        matchCount: matches.length,
        serverOnlyCount: serverOnlyCount,
        activeMatchIndex: matches.isEmpty ? 0 : _matchCursor + 1,
        jumpListOpen: _searchJumpListOpen,
        onToggleJumpList: () {
          if (matches.isNotEmpty) {
            _setState(() => _searchJumpListOpen = !_searchJumpListOpen);
          }
        },
        onSearchChanged: (value) =>
            _onSearchQueryChanged(value, store, messages),
        onClearSearch: () {
          _searchController.clear();
          _searchFromPeerId = 0;
          _searchFromPeerName = '';
          _searchMinDate = 0;
          _searchMaxDate = 0;
          _searchDateLabel = '';
          _onSearchQueryChanged('', store, messages);
          _searchFocus.requestFocus();
        },
        onSearchPrevious: () => _stepSearchMatch(messages, matches, 1),
        onSearchNext: () => _stepSearchMatch(messages, matches, -1),
        searchFromName: _searchFromPeerName,
        searchDateLabel: _searchDateLabel,
        onPickSearchSender: () => _openSearchSenderPicker(store, messages),
        onClearSearchSender: () {
          _setState(() {
            _searchFromPeerId = 0;
            _searchFromPeerName = '';
          });
          _runInChatSearch(_searchController.text, store, messages);
        },
        onPickSearchDate: () => _openSearchDatePicker(store, messages),
        onClearSearchDate: () {
          _setState(() {
            _searchMinDate = 0;
            _searchMaxDate = 0;
            _searchDateLabel = '';
          });
          _runInChatSearch(_searchController.text, store, messages);
        },
        isSavedMessages: isSavedMessages,
        savedSublistsOpen: _savedSublistsOpen,
        onToggleSavedSublists: () =>
            _setState(() => _savedSublistsOpen = !_savedSublistsOpen),
        onToggleTranslateBar: () {
          final peerId = store.activePeerId;
          if (peerId == 0) return;
          _setState(() => _translationBarDismissedPeers.remove(peerId));
          store.translateChat(peerId, translateTargetLang, !translationEnabled);
        },
        translationBar: showTranslationBar
            ? _ChatTranslationBar(
                key: const ValueKey<String>('chat_translation_bar'),
                palette: p,
                config: config,
                enabled: translationEnabled,
                targetLang: translateTargetLang,
                floating: config.chatHeaderStyle != ChatHeaderStyle.classicBar,
                borderless: config.chatHeaderStyle == ChatHeaderStyle.m3Minimal,
                skipBackdropBlur:
                    config.chatHeaderStyle != ChatHeaderStyle.classicBar,
                onToggle: () {
                  store.translateChat(
                    store.activePeerId,
                    translateTargetLang,
                    !translationEnabled,
                  );
                },
                onDismiss: () {
                  if (translationEnabled) {
                    store.translateChat(
                      store.activePeerId,
                      translateTargetLang,
                      false,
                    );
                  }
                  _setState(
                    () => _translationBarDismissedPeers.add(store.activePeerId),
                  );
                },
              )
            : null,
      ),
    );
    return topChrome;
  }

  Widget _buildBottomBar({
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required PeerInfo? peerInfo,
    required List<ChatMessage> messages,
    required bool isChannel,
    required bool isComposerFloating,
    required bool isMuted,
  }) {
    final replyThumb = store.replyingTo?.mediaType == 'photo'
        ? store.photoFor(
            store.replyingTo!.peerId,
            store.replyingTo!.msgId,
          )
        : null;

    final hasSavableMedia = _selectionMode &&
        _selectedMessagesInOrder(messages).any(_ChatViewState._isSavableMedia);
    final mustJoinFirst = !_selectionMode && (peerInfo?.canJoin ?? false);
    final PeerInfo? readOnlyChannel = (!_selectionMode &&
            !mustJoinFirst &&
            peerInfo != null &&
            peerInfo.peerKind == 'channel' &&
            !peerInfo.canJoin &&
            !peerInfo.canWrite)
        ? peerInfo
        : null;
    final Widget bottomBarWidget = _selectionMode
        ? _SelectionActionBar(
            palette: p,
            config: config,
            selectedCount: _selectedMsgIds.length,
            floating: isComposerFloating,
            onCopy: () => _copySelectedMessages(messages),
            onSaveMedia:
                hasSavableMedia ? () => _saveSelectedMedia(messages) : null,
            onForward: () => _forwardSelectedMessages(context, messages),
            onDelete: (btnCtx) => _deleteSelectedMessages(btnCtx, messages),
            onCancel: _exitSelectionMode,
          )
        : (mustJoinFirst
            ? _JoinPeerBottomBar(
                palette: p,
                config: config,
                isChannel: peerInfo?.peerKind == 'channel',
                floating: isComposerFloating,
                onJoin: () => store.joinPeer(store.activePeerId),
              )
            : (readOnlyChannel != null
                ? _ChannelBottomBar(
                    palette: p,
                    config: config,
                    isMuted: isMuted,
                    linkedChatId: readOnlyChannel.linkedChatId,
                    floating: isComposerFloating,
                    onToggleMute: () {
                      final pid = store.activePeerId;
                      if (pid == 0) return;
                      store.setPeerMuted(pid, !isMuted);
                      store.showToast(
                        isMuted ? 'Notifications enabled' : 'Notifications muted',
                      );
                    },
                    onDiscuss: readOnlyChannel.linkedChatId != 0
                        ? () => store.openChat(readOnlyChannel.linkedChatId)
                        : null,
                    onSendGift: () => showSendStarGiftModal(
                      context,
                      store,
                      peerId: readOnlyChannel.peerId,
                      peerTitle: readOnlyChannel.title,
                    ),
                    onSearch: store.openInChatSearch,
                  )
                : ValueListenableBuilder<VoiceRecordState>(
            valueListenable: store.voiceRecordNotifier,
            builder: (context, vr, _) => ComposerBar(
              palette: p,
              config: config,
              store: store,
              peerInfo: peerInfo,
              controller: _composerController,
              focusNode: _composerFocus,
              replyingTo: store.replyingTo,
              replyThumb: replyThumb,
              onCancelReply: () {
                store.setReplyingTo(null);
                if (_replyQuoteText.isNotEmpty) {
                  _setState(() => _replyQuoteText = '');
                }
              },
              replyQuote: store.replyingTo != null ? _replyQuoteText : '',
              onClearReplyQuote: () => _setState(() => _replyQuoteText = ''),
              disableWebPreview: _disableWebPreview,
              onToggleDisableWebPreview: (v) =>
                  _setState(() => _disableWebPreview = v),
              invertMedia: _invertMedia,
              onToggleInvertMedia: (v) => _setState(() => _invertMedia = v),
              onSend: _send,
              onSendSilent: _sendSilent,
              onScheduleSend: _scheduleSend,
              onOpenScheduled: store.activePeerId != 0
                  ? () => showScheduledMessagesModal(
                        context,
                        store,
                        store.activePeerId,
                      )
                  : null,
              onCreatePoll: store.activePeerId != 0 &&
                      peerInfo != null &&
                      (peerInfo.peerKind == 'group' ||
                          peerInfo.peerKind == 'channel')
                  ? () => showCreatePollModal(
                        context,
                        store,
                        store.activePeerId,
                        topicRootId: store.activeTopicRootId,
                      )
                  : null,
              onToast: store.showToast,
              sendWithCtrlEnter: store.coreSettings.sendWithCtrlEnter,
              editingMessage: store.editingMessage,
              onCancelEdit: () => store.setEditingMessage(null),
              onPickFile: () => store.pickFileAndSend(),
              onPasteImage: store.pasteClipboardImage,
              onToggleEmojiPicker: () {
                _setState(() => _emojiPickerOpen = !_emojiPickerOpen);
                store.setEmojiPickerOpen(_emojiPickerOpen);
              },
              emojiPickerOpen: _emojiPickerOpen,
              pendingAttachments: store.pendingAttachments,
              onRemoveAttachment: store.removePendingAttachment,
              onClearAttachments: store.clearPendingAttachments,
              onTyping: store.sendTypingSignal,
              voiceRecord: vr,
              onStartVoiceRecord: store.startVoiceRecord,
              onStopVoiceRecord: (send) => store.stopVoiceRecord(sendNow: send),
              onEditLastMessage: () => store.editLastOutgoingMessage(),
              suggestEmoji: store.coreSettings.suggestEmoji,
              stagedCustomEmojis: _customEmojiSpans
                  .map((e) => (docId: e.docId, fallback: e.fallback))
                  .toList(growable: false),
            ),
          )));

    return bottomBarWidget;
  }

  Widget _buildEmptyState(
    ChatStore store,
    ExteraPalette p,
    ExteraConfig config,
  ) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned.fill(
          child: ChatWallpaper(
            palette: p,
            showPattern: config.showWallpaperPattern &&
                store.coreSettings
                    .isAnimationEnabled(PowerSavingBits.chatBackground),
            patternIntensity: config.wallpaperPatternIntensity,
            presetId: config.wallpaperPresetId,
            customWallpaperPath: config.customWallpaperPath,
          ),
        ),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: p.serviceBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Select a chat to start messaging',
              style: TextStyle(
                color: p.serviceText,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: ExteraTokens.topBarHeight,
          child: WindowDragArea(
            bridge: store.bridge,
            child: Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: WindowCaptionControls(
                  bridge: store.bridge,
                  palette: p,
                  visible: config.showWindowButtons &&
                      !(store.infoPanelOpen && store.peerInfo != null),
                  isMaximized: store.isWindowMaximized,
                ),
              ),
            ),
          ),
        ),
        _ToastPillOverlay(
          message: store.toastMessage,
          palette: p,
          config: config,
          topOffset: ExteraTokens.topBarHeight + 12.0,
        ),
      ],
    );
  }
}
