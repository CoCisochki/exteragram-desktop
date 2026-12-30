import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/telegram_deeplinks.dart';
import '../utils/url_launcher.dart';
import 'animated_custom_emoji.dart';
import 'apple_emoji_atlas.dart';
import 'attachment_preview_dialog.dart';
import 'audio_player_bar.dart';
import 'boosts_modal.dart';
import 'bubbles/bubble_media.dart';
import 'bubbles/bubble_meta.dart';
import 'bubbles/bubble_rich_cards.dart';
import 'bubbles/inline_meta_layout.dart';
import 'chat_admin_modal.dart';
import 'chat_export_modal.dart';
import 'chat_wallpaper.dart';
import 'composer_bar.dart';
import 'create_poll_modal.dart';
import 'csd_window_frame.dart';
import 'date_separator.dart';
import 'edit_history_modal.dart';
import 'emoji_sticker_picker.dart';
import 'extera_m3_controls.dart';
import 'forum_topics_pane.dart';
import 'forward_picker_dialog.dart';
import 'gift_visual_helpers.dart';
import 'glass_surface.dart';
import 'media_viewer_dialog.dart';
import 'message_bubble.dart';
import 'message_context_menu.dart';
import 'mini_app_launcher.dart';
import 'peer_avatar.dart';
import 'peer_badges_row.dart';
import 'pinned_messages_sheet.dart';
import 'profile_modal.dart';
import 'progressive_blur_bar.dart';
import 'saved_sublists_pane.dart';
import 'scheduled_messages_modal.dart';
import 'smooth_scroll.dart';
import 'solar_icon.dart';
import 'star_gift_shop_modal.dart';
import 'topic_info_modal.dart';
import 'window_caption_controls.dart';

part 'chat_view_parts/chat_view_listeners.dart';
part 'chat_view_parts/chat_view_editing_and_formatting.dart';
part 'chat_view_parts/chat_view_send_and_actions.dart';
part 'chat_view_parts/chat_view_scroll_and_search.dart';
part 'chat_view_parts/chat_view_chrome_build.dart';
part 'chat_view_parts/chat_view_viewport_build.dart';
part 'chat_view_parts/chat_view_timeline_widgets.dart';
part 'chat_view_parts/chat_view_header_chrome.dart';
part 'chat_view_parts/chat_view_header_layouts.dart';
part 'chat_view_parts/chat_view_header_bars.dart';
part 'chat_view_parts/chat_view_overlays.dart';
part 'chat_view_parts/chat_view_album_bubble.dart';
part 'chat_view_parts/chat_view_album_tiles.dart';
part 'chat_view_parts/chat_view_selection_bars.dart';
part 'chat_view_parts/chat_view_banners.dart';
part 'chat_view_parts/chat_view_dialogs.dart';
part 'chat_view_parts/chat_view_popout_pane.dart';

class _ComposerCustomEmojiSpan {
  _ComposerCustomEmojiSpan({
    required this.offset,
    required this.length,
    required this.docId,
    required this.fallback,
  });

  int offset;
  final int length;
  final int docId;
  final String fallback;
}

class ChatView extends StatefulWidget {
  const ChatView({
    super.key,
    required this.store,
  });

  final ChatStore store;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _composerController = TextEditingController();
  final FocusNode _composerFocus = FocusNode();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final Map<int, BuildContext> _mountedMessageContexts = <int, BuildContext>{};

  final ValueNotifier<bool> _showScrollToBottom = ValueNotifier<bool>(false);
  bool _emojiPickerOpen = false;
  bool _searchJumpListOpen = false;
  bool _selectionMode = false;
  final Set<int> _selectedMsgIds = <int>{};
  final Map<({int peerId, int topicId}), List<ChatMessage>> _pinnedByThread =
      <({int peerId, int topicId}), List<ChatMessage>>{};
  final Map<({int peerId, int topicId}), Set<int>> _unpinnedMsgIdsByThread =
      <({int peerId, int topicId}), Set<int>>{};
  int _activePinIndex = 0;
  int _lastPeerId = 0;
  int _lastTopicRootId = 0;
  int _lastObservedPeerId = 0;
  int _lastObservedTopicRootId = 0;
  int? _lastEditingMsgId;
  String? _draftBeforeEdit;
  int? _pendingJumpMsgId;
  int? _highlightedMsgId;
  Timer? _highlightTimer;
  bool _attachmentPreviewOpen = false;
  int _lastPendingAttachmentCount = 0;
  final List<_ComposerCustomEmojiSpan> _customEmojiSpans =
      <_ComposerCustomEmojiSpan>[];
  String _lastTrackedComposerText = '';
  bool _suppressEntitySync = false;
  bool _lastSearchOpen = false;
  int _matchCursor = 0;
  bool _awaitingInitialHistory = false;
  Timer? _initialHistoryTimer;
  Timer? _draftSaveTimer;
  bool _suppressDraftSave = false;
  int _pendingDraftPeerId = 0;
  int _pendingDraftTopicId = 0;
  String _pendingDraftText = '';
  int _pendingDraftReplyId = 0;
  int _lastDraftSyncedPeerId = 0;
  int _lastDraftSyncedTopicId = 0;
  int _lastDraftSyncSeq = 0;

  int _pinCacheVersion = 0;
  DateTime _lastLoadNewerAt = DateTime.fromMillisecondsSinceEpoch(0);
  List<ChatMessage>? _memoMessagesRef;
  List<_TimelineEntry> _memoTimelineEntries = const <_TimelineEntry>[];
  List<ChatMessage> _memoMediaGallery = const <ChatMessage>[];
  int _memoPinnedPeerId = 0;
  int _memoPinnedTopicId = 0;
  int _memoPinnedVersion = -1;
  List<ChatMessage>? _memoPinnedMessagesRef;

  String _replyQuoteText = '';
  bool _disableWebPreview = false;
  bool _invertMedia = false;
  int _searchFromPeerId = 0;
  String _searchFromPeerName = '';
  int _searchMinDate = 0;
  int _searchMaxDate = 0;
  String _searchDateLabel = '';
  bool _savedSublistsOpen = false;
  final Set<int> _translationBarDismissedPeers = <int>{};

  List<ChatMessage>? _memoServerPinnedRef;
  List<ChatMessage> _memoPinnedMessages = const <ChatMessage>[];
  Map<String, dynamic>? _lastClipboardPastePayload;
  Map<String, dynamic>? _lastResolvedUsernamePayload;
  int _lastResolvedUsernameSeq = -1;
  bool _needsInitialUnreadScroll = false;
  int _initialScrollPeerId = 0;
  int _initialScrollTopicId = 0;
  bool _didMarkReadOnCurrentChat = false;
  bool _pendingScrollToBottom = false;
  String _lastLoadedPinnedToken = '';
  Timer? _searchDebounceTimer;
  int _jumpGeneration = 0;
  int _lastJumpCheckMessagesTick = -1;
  String _knownThreadKey = '';
  int _knownMaxMsgId = 0;
  final Set<int> _seenTransientMsgIds = <int>{};
  final Map<int, String> _activeLocalOutTexts = <int, String>{};
  final Set<int> _newlyArrivedMsgIds = <int>{};
  Timer? _arrivalCleanupTimer;
  VoidCallback? _activeSavePickerListener;
  Timer? _activeSavePickerTimeout;


  void _setState(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _composerController.addListener(_onComposerTextChanged);
    widget.store.messagesTick.addListener(_onStoreChanged);
    widget.store.composerTick.addListener(_onStoreChanged);
    widget.store.chatJumpTick.addListener(_onChatJumpTick);
    widget.store.closeEmojiPickerTick.addListener(_onCloseEmojiPickerTick);
    widget.store.jumpReadyNotifier.addListener(_onJumpReady);
    widget.store.clipboardPasteNotifier.addListener(_onClipboardPaste);
    _lastResolvedUsernamePayload = widget.store.resolvedUsernameNotifier.value;
    _lastResolvedUsernameSeq =
        (_lastResolvedUsernamePayload?['seq'] as int?) ?? -1;
    widget.store.resolvedUsernameNotifier.addListener(_onResolvedUsername);
    _lastObservedPeerId = widget.store.activePeerId;
    _lastObservedTopicRootId = widget.store.activeTopicRootId;
    _syncEditingState(widget.store);
    _maybeScheduleThreadSideEffects(widget.store);
  }

  @override
  void didUpdateWidget(covariant ChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.messagesTick.removeListener(_onStoreChanged);
      oldWidget.store.composerTick.removeListener(_onStoreChanged);
      oldWidget.store.chatJumpTick.removeListener(_onChatJumpTick);
      oldWidget.store.closeEmojiPickerTick.removeListener(_onCloseEmojiPickerTick);
      oldWidget.store.jumpReadyNotifier.removeListener(_onJumpReady);
      oldWidget.store.clipboardPasteNotifier.removeListener(_onClipboardPaste);
      oldWidget.store.resolvedUsernameNotifier
          .removeListener(_onResolvedUsername);
      widget.store.messagesTick.addListener(_onStoreChanged);
      widget.store.composerTick.addListener(_onStoreChanged);
      widget.store.chatJumpTick.addListener(_onChatJumpTick);
      widget.store.closeEmojiPickerTick.addListener(_onCloseEmojiPickerTick);
      widget.store.jumpReadyNotifier.addListener(_onJumpReady);
      widget.store.clipboardPasteNotifier.addListener(_onClipboardPaste);
      _lastResolvedUsernamePayload =
          widget.store.resolvedUsernameNotifier.value;
      _lastResolvedUsernameSeq =
          (_lastResolvedUsernamePayload?['seq'] as int?) ?? -1;
      widget.store.resolvedUsernameNotifier.addListener(_onResolvedUsername);
      _lastObservedPeerId = widget.store.activePeerId;
      _lastObservedTopicRootId = widget.store.activeTopicRootId;
      _lastLoadedPinnedToken = '';
      _syncEditingState(widget.store);
      _maybeScheduleThreadSideEffects(widget.store);
    }
  }

  @override
  void dispose() {
    _cancelSavePicker();
    widget.store.messagesTick.removeListener(_onStoreChanged);
    widget.store.composerTick.removeListener(_onStoreChanged);
    widget.store.chatJumpTick.removeListener(_onChatJumpTick);
    widget.store.closeEmojiPickerTick.removeListener(_onCloseEmojiPickerTick);
    widget.store.jumpReadyNotifier.removeListener(_onJumpReady);
    widget.store.clipboardPasteNotifier.removeListener(_onClipboardPaste);
    widget.store.resolvedUsernameNotifier.removeListener(_onResolvedUsername);
    _initialHistoryTimer?.cancel();
    _highlightTimer?.cancel();
    _searchDebounceTimer?.cancel();
    _arrivalCleanupTimer?.cancel();
    _flushPendingDraft();
    _composerController.removeListener(_onComposerTextChanged);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _showScrollToBottom.dispose();
    _composerController.dispose();
    _composerFocus.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    _mountedMessageContexts.clear();
    super.dispose();
  }

  static bool _isSavableMedia(ChatMessage msg) {
    if (msg.isService || msg.msgId == 0) {
      return false;
    }
    return msg.mediaType == 'photo' ||
        msg.mediaType == 'video' ||
        msg.mediaType == 'gif' ||
        msg.mediaType == 'voice' ||
        msg.mediaType == 'audio' ||
        msg.mediaType == 'document';
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final config = store.config;

    if (store.activePeerId != _lastPeerId ||
        store.activeTopicRootId != _lastTopicRootId) {
      _lastPeerId = store.activePeerId;
      _lastTopicRootId = store.activeTopicRootId;
      _jumpGeneration++;
      _showScrollToBottom.value = false;
      _matchCursor = 0;
      _mountedMessageContexts.clear();
      _replyQuoteText = '';
      _disableWebPreview = false;
      _invertMedia = false;
      _searchFromPeerId = 0;
      _searchFromPeerName = '';
      _searchMinDate = 0;
      _searchMaxDate = 0;
      _searchDateLabel = '';
      _savedSublistsOpen = false;
      _didMarkReadOnCurrentChat = false;
      _pendingScrollToBottom = false;
      _searchDebounceTimer?.cancel();
      _activePinIndex = 0;
      _knownThreadKey = '${store.activePeerId}:${store.activeTopicRootId}';
      _knownMaxMsgId = 0;
      _seenTransientMsgIds.clear();
      _activeLocalOutTexts.clear();
      _newlyArrivedMsgIds.clear();
      _arrivalCleanupTimer?.cancel();
      _arrivalCleanupTimer = null;
      if (store.activePeerId != 0) {
        _needsInitialUnreadScroll = true;
        _initialScrollPeerId = store.activePeerId;
        _initialScrollTopicId = store.activeTopicRootId;
      } else {
        _needsInitialUnreadScroll = false;
        _initialScrollPeerId = 0;
        _initialScrollTopicId = 0;
        _awaitingInitialHistory = false;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        if (_searchController.text.isNotEmpty) {
          _searchController.clear();
        }
      });
    }

    if (store.messages.isNotEmpty && _awaitingInitialHistory) {
      _initialHistoryTimer?.cancel();
      _awaitingInitialHistory = false;
    }

    if (store.inChatSearchOpen != _lastSearchOpen) {
      _lastSearchOpen = store.inChatSearchOpen;
      if (store.inChatSearchOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _searchFocus.requestFocus();
          }
        });
      } else {
        _searchDebounceTimer?.cancel();
        _matchCursor = 0;
        _searchJumpListOpen = false;
        _pendingJumpMsgId = null;
        _searchFromPeerId = 0;
        _searchFromPeerName = '';
        _searchMinDate = 0;
        _searchMaxDate = 0;
        _searchDateLabel = '';
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _searchController.text.isNotEmpty) {
            _searchController.clear();
          }
        });
      }
    }

    if (store.activePeerId == 0) {
      return _buildEmptyState(store, p, config);
    }

    final peerInfo = store.peerInfo;
    final messages = store.visibleMessages;
    final hiddenCount = store.hiddenFilteredCount;
    final hasFilterPill = hiddenCount > 0;
    final isGroup = peerInfo?.peerKind == 'group';
    final isChannel = peerInfo?.peerKind == 'channel';
    final hasComposerStrip = !_selectionMode &&
        (store.replyingTo != null || store.editingMessage != null);
    final isHeaderSolid =
        config.chatHeaderStyle == ChatHeaderStyle.classicBar &&
            (config.headerBlurStyle == HeaderBlurStyle.solid ||
                config.glassSurfaceStyle == GlassSurfaceStyle.solid);
    final isComposerFloating = config.composerStyle != ComposerStyle.classic;

    DialogItem? activeDialog;
    for (final d in store.dialogs) {
      if (d.peerId == store.activePeerId) {
        activeDialog = d;
        break;
      }
    }
    int activeUnreadCount = activeDialog?.unreadCount ?? 0;
    ForumTopicItem? activeForumTopic;
    if (store.activeTopicRootId != 0) {
      for (final t in store.forumTopicsFor(store.activePeerId)) {
        if (t.rootId == store.activeTopicRootId) {
          activeUnreadCount = t.unreadCount;
          activeForumTopic = t;
          break;
        }
      }
    }
    final isOpenForumTopic =
        (peerInfo?.isForum ?? false) && store.activeTopicRootId > 0;
    final isMuted = isOpenForumTopic
        ? (activeForumTopic?.isMuted ?? peerInfo?.topicIsMuted ?? false)
        : (peerInfo?.isMuted ?? activeDialog?.isMuted ?? false);

    final pinnedMessages = _resolvePinnedMessages(
      store.activePeerId,
      messages,
      topicRootId: store.activeTopicRootId,
    );
    final hasPinnedBar = pinnedMessages.isNotEmpty;
    final safePinIdx =
        hasPinnedBar ? _activePinIndex.clamp(0, pinnedMessages.length - 1) : 0;
    final activePinnedMessage = hasPinnedBar ? pinnedMessages[safePinIdx] : null;
    final pinnedThumb = activePinnedMessage == null
        ? null
        : (activePinnedMessage.mediaType == 'photo'
            ? store.photoFor(
                activePinnedMessage.peerId,
                activePinnedMessage.msgId,
              )
            : store.docThumbFor(
                activePinnedMessage.peerId,
                activePinnedMessage.msgId,
              ));

    final matches = store.inChatSearchOpen
        ? _collectMergedMatches(
            messages,
            store.chatSearchResults,
            store.inChatSearchQuery,
          )
        : const <_SearchMatchEntry>[];
    if (_matchCursor >= matches.length && matches.isNotEmpty) {
      _matchCursor = 0;
    }
    final serverOnlyCount =
        matches.where((m) => m.localIndex == null).length;

    final double headerBarBottom = switch (config.chatHeaderStyle) {
      ChatHeaderStyle.floatingPills => 12.0 + ExteraTokens.floatingPillHeight,
      ChatHeaderStyle.m3Minimal => 12.0 + 44.0,
      ChatHeaderStyle.classicBar =>
        isHeaderSolid ? 0.0 : ExteraTokens.topBarHeight,
    };
    final double pinnedExtra = hasPinnedBar
        ? (isHeaderSolid
            ? 0.0
            : (config.chatHeaderStyle == ChatHeaderStyle.classicBar
                ? 38.0
                : 56.0))
        : 0.0;
    final double searchExtra = store.inChatSearchOpen
        ? (isHeaderSolid
            ? 0.0
            : (config.chatHeaderStyle == ChatHeaderStyle.classicBar
                ? 42.0
                : 50.0))
        : 0.0;
    final translationEnabled =
        store.chatTranslationEnabledFor(store.activePeerId);
    final translateTargetLang =
        store.currentLanguageId.isNotEmpty ? store.currentLanguageId : 'en';
    final showTranslationBar = store.activePeerId != 0 &&
        (translationEnabled ||
            (store.coreSettings.translateChatEnabled &&
                !_translationBarDismissedPeers.contains(store.activePeerId) &&
                _shouldSuggestTranslation(messages, translateTargetLang)));
    final double translationExtra = showTranslationBar
        ? (isHeaderSolid
            ? 0.0
            : (config.chatHeaderStyle == ChatHeaderStyle.classicBar
                ? 38.0
                : 44.0))
        : 0.0;
    final double barsBottom =
        headerBarBottom + pinnedExtra + translationExtra + searchExtra;
    final isSavedMessages = store.activePeerId != 0 &&
        (store.activePeerId == store.session.selfId ||
            (peerInfo?.isSelf ?? false));
    final savedTagActive = isSavedMessages &&
        (store.savedTagSearchMessages.isNotEmpty ||
            store.savedTagSearchLoading);
    final displayMessages =
        savedTagActive ? store.savedTagSearchMessages : messages;
    final double savedTagExtra = savedTagActive ? 44.0 : 0.0;
    final double audioExtra = store.audioPlayerState.active ? 56.0 : 0.0;
    final double baseTopOffset = isHeaderSolid
        ? (10.0 + savedTagExtra + audioExtra)
        : (barsBottom + 8.0 + savedTagExtra + audioExtra);
    final double streamTopPadding =
        baseTopOffset + (hasFilterPill ? 38.0 : 0.0);
    final double streamBottomPadding = switch (config.composerStyle) {
      ComposerStyle.floating => hasComposerStrip ? 110.0 : 66.0,
      ComposerStyle.floatingOverBlur => hasComposerStrip ? 118.0 : 74.0,
      ComposerStyle.classic => 8.0,
    };
    final double fabBottomOffset = streamBottomPadding + 8.0;


    final topChrome = _buildTopChrome(
      store: store,
      p: p,
      config: config,
      peerInfo: peerInfo,
      messages: messages,
      activeUnreadCount: activeUnreadCount,
      isMuted: isMuted,
      pinnedMessages: pinnedMessages,
      safePinIdx: safePinIdx,
      activePinnedMessage: activePinnedMessage,
      pinnedThumb: pinnedThumb,
      matches: matches,
      serverOnlyCount: serverOnlyCount,
      translationEnabled: translationEnabled,
      translateTargetLang: translateTargetLang,
      showTranslationBar: showTranslationBar,
      isSavedMessages: isSavedMessages,
    );

    final bottomBarWidget = _buildBottomBar(
      store: store,
      p: p,
      config: config,
      peerInfo: peerInfo,
      messages: messages,
      isChannel: isChannel,
      isComposerFloating: isComposerFloating,
      isMuted: isMuted,
    );

    if (!identical(_memoMessagesRef, displayMessages)) {
      _memoMessagesRef = displayMessages;
      _memoTimelineEntries = _buildTimelineEntries(displayMessages);
      _memoMediaGallery = displayMessages
          .where(
            (m) =>
                !m.isService &&
                (m.mediaType == 'photo' || m.mediaType == 'video'),
          )
          .toList(growable: false)
        ..sort((a, b) => a.msgId.compareTo(b.msgId));

      final threadKey = '${store.activePeerId}:${store.activeTopicRootId}';
      if (_knownThreadKey != threadKey) {
        _knownThreadKey = threadKey;
        _knownMaxMsgId = 0;
        _seenTransientMsgIds.clear();
        _activeLocalOutTexts.clear();
        _newlyArrivedMsgIds.clear();
        _arrivalCleanupTimer?.cancel();
        _arrivalCleanupTimer = null;
      }
      // tdesktop assigns ClientMsgId >= 0x40000000 before server confirmation;
      // keep those out of _knownMaxMsgId so subsequent server IDs still animate.
      const kLocalMsgIdBase = 0x40000000;
      if (displayMessages.isNotEmpty) {
        final nextTransientOut = <int, String>{};
        for (final m in displayMessages) {
          if (m.isOut && (m.msgId < 0 || m.msgId >= kLocalMsgIdBase)) {
            nextTransientOut[m.msgId] = m.text.trim();
          }
        }
        var addedNew = false;
        if (_knownMaxMsgId == 0 && _seenTransientMsgIds.isEmpty) {
          var maxId = 0;
          for (final m in displayMessages) {
            if (m.msgId < 0) {
              _seenTransientMsgIds.add(m.msgId);
              _newlyArrivedMsgIds.add(m.msgId);
              addedNew = true;
            } else if (m.msgId >= kLocalMsgIdBase) {
              _seenTransientMsgIds.add(m.msgId);
            } else if (m.msgId > maxId) {
              maxId = m.msgId;
            }
          }
          _knownMaxMsgId = maxId;
        } else {
          final disappearedTransientTexts = <String, int>{};
          _activeLocalOutTexts.forEach((id, txt) {
            if (txt.isNotEmpty && !nextTransientOut.containsKey(id)) {
              disappearedTransientTexts[txt] =
                  (disappearedTransientTexts[txt] ?? 0) + 1;
            }
          });
          bool consumeDisappearedText(String trimmed) {
            if (trimmed.isEmpty) {
              return false;
            }
            final count = disappearedTransientTexts[trimmed] ?? 0;
            if (count <= 0) {
              return false;
            }
            if (count == 1) {
              disappearedTransientTexts.remove(trimmed);
            } else {
              disappearedTransientTexts[trimmed] = count - 1;
            }
            return true;
          }

          var maxId = _knownMaxMsgId;
          final startCheck = math.max(0, displayMessages.length - 8);
          for (var i = startCheck; i < displayMessages.length; i++) {
            final m = displayMessages[i];
            if (m.msgId < 0) {
              if (_seenTransientMsgIds.add(m.msgId)) {
                _newlyArrivedMsgIds.add(m.msgId);
                addedNew = true;
              }
            } else if (m.msgId >= kLocalMsgIdBase) {
              if (_seenTransientMsgIds.add(m.msgId)) {
                var replaced = false;
                if (m.isOut) {
                  final trimmed = m.text.trim();
                  final fromDisappeared = consumeDisappearedText(trimmed);
                  final fromStore = store.consumeReplacedOutgoingText(
                    store.activePeerId,
                    store.activeTopicRootId,
                    trimmed,
                  );
                  replaced = fromDisappeared || fromStore;
                }
                if (!replaced) {
                  _newlyArrivedMsgIds.add(m.msgId);
                  addedNew = true;
                }
              }
            } else if (m.msgId > _knownMaxMsgId) {
              if (m.msgId > maxId) {
                maxId = m.msgId;
              }
              var replaced = false;
              if (m.isOut) {
                final trimmed = m.text.trim();
                final fromDisappeared = consumeDisappearedText(trimmed);
                final fromStore = store.consumeReplacedOutgoingText(
                  store.activePeerId,
                  store.activeTopicRootId,
                  trimmed,
                );
                replaced = fromDisappeared || fromStore;
              }
              if (!replaced) {
                _newlyArrivedMsgIds.add(m.msgId);
                addedNew = true;
              }
            }
          }
          _knownMaxMsgId = maxId;
        }
        _activeLocalOutTexts
          ..clear()
          ..addAll(nextTransientOut);
        if (addedNew) {
          _arrivalCleanupTimer?.cancel();
          _arrivalCleanupTimer = Timer(
            const Duration(milliseconds: 400),
            () {
              _arrivalCleanupTimer = null;
              if (mounted && _knownThreadKey == threadKey) {
                _newlyArrivedMsgIds.clear();
              }
            },
          );
        }
      }
    }

    if (_needsInitialUnreadScroll &&
        _initialScrollPeerId == store.activePeerId &&
        _initialScrollTopicId == store.activeTopicRootId &&
        displayMessages.isNotEmpty) {
      _needsInitialUnreadScroll = false;
      final capturedPeerId = _initialScrollPeerId;
      final capturedTopicId = _initialScrollTopicId;
      final targetIdx = _findFirstUnreadIndex(displayMessages);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            widget.store.activePeerId != capturedPeerId ||
            widget.store.activeTopicRootId != capturedTopicId) {
          return;
        }
        if (targetIdx != null) {
          _jumpToMessageIndex(
            displayMessages,
            targetIdx,
            highlight: false,
            alignment: 0.72,
          );
        } else if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    }


    final viewportContent = _buildViewportContent(
      store: store,
      p: p,
      config: config,
      peerInfo: peerInfo,
      messages: messages,
      hiddenCount: hiddenCount,
      isGroup: isGroup,
      isChannel: isChannel,
      savedTagActive: savedTagActive,
      displayMessages: displayMessages,
      streamTopPadding: streamTopPadding,
      streamBottomPadding: streamBottomPadding,
    );

    final fabOverlay = _buildFabOverlay(
      p: p,
      config: config,
      activeUnreadCount: activeUnreadCount,
      isMuted: isMuted,
      fabBottomOffset: fabBottomOffset,
    );

    final double topStackOffset = isHeaderSolid
        ? 8.0
        : (barsBottom + 8.0);
    final double filterPillTopOffset =
        topStackOffset + savedTagExtra + audioExtra;
    final double toastTopOffset =
        filterPillTopOffset + (hasFilterPill ? 38.0 : 0.0);
    final double jumpListTopOffset =
        isHeaderSolid ? 6.0 : (barsBottom + 6.0);

    return ChatViewActionScope(
      onMessagePinned: _registerPinnedMessage,
      onMessageUnpinned: _unregisterPinnedMessage,
      isMessagePinned: _isMessagePinned,
      onSelectMessage: _enterSelectionWith,
      onQuoteMessage: (msg, quote) {
        store.setReplyingTo(msg);
        setState(() => _replyQuoteText = quote);
        _composerFocus.requestFocus();
      },
      child: Focus(
        onKeyEvent: (_, event) {
          if (_selectionMode &&
              event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            _exitSelectionMode();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Positioned.fill(
              child: RepaintBoundary(
                child: Builder(
                  builder: (_) {
                    final wp = _resolveWallpaperForPeer(
                      config,
                      store.coreSettings,
                      store.activePeerId,
                    );
                    return ChatWallpaper(
                      palette: p,
                      showPattern: wp.showPattern,
                      patternIntensity: wp.intensity,
                      presetId: wp.presetId,
                      customWallpaperPath: wp.customPath,
                    );
                  },
                ),
              ),
            ),
            Column(
              children: <Widget>[
                if (isHeaderSolid) topChrome,
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.hardEdge,
                    children: <Widget>[
                      Positioned.fill(child: viewportContent),
                      if (!isHeaderSolid)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: topChrome,
                        ),
                      Positioned(
                        top: topStackOffset,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          ignoring:
                              !savedTagActive && !store.audioPlayerState.active,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              if (savedTagActive) ...<Widget>[
                                _SavedTagFilterBanner(
                                  palette: p,
                                  config: config,
                                  count: store.savedTagSearchMessages.length,
                                  loading: store.savedTagSearchLoading,
                                  onClear: store.clearSavedTagSearch,
                                ),
                                if (store.audioPlayerState.active)
                                  const SizedBox(height: 6),
                              ],
                              AnimatedSize(
                                duration: ExteraMotion.duration(
                                  context,
                                  ExteraSprings.smoothDuration,
                                ),
                                curve: ExteraSprings.smooth,
                                alignment: Alignment.topCenter,
                                child: ClipRect(
                                  child: AnimatedSwitcher(
                                    duration: ExteraMotion.duration(
                                      context,
                                      ExteraSprings.smoothDuration,
                                    ),
                                    reverseDuration: ExteraMotion.duration(
                                      context,
                                      ExteraSprings.dismissDuration,
                                    ),
                                    switchInCurve: Curves.easeOutCubic,
                                    switchOutCurve: Curves.easeOutCubic,
                                    transitionBuilder: (child, animation) {
                                      return FadeTransition(
                                        opacity: animation,
                                        child: SlideTransition(
                                          position: Tween<Offset>(
                                            begin: const Offset(0, -0.18),
                                            end: Offset.zero,
                                          ).animate(animation),
                                          child: child,
                                        ),
                                      );
                                    },
                                    child: store.audioPlayerState.active
                                        ? AudioPlayerBar(
                                            key: const ValueKey<String>(
                                              'chat_audio_player_bar',
                                            ),
                                            store: store,
                                            palette: p,
                                            config: config,
                                          )
                                        : const SizedBox(
                                            key: ValueKey<String>(
                                              'chat_audio_player_bar_empty',
                                            ),
                                            width: double.infinity,
                                            height: 0,
                                          ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      ..._buildFloatingOverlays(
                        store: store,
                        p: p,
                        config: config,
                        messages: messages,
                        hiddenCount: hiddenCount,
                        hasFilterPill: hasFilterPill,
                        isComposerFloating: isComposerFloating,
                        matches: matches,
                        serverOnlyCount: serverOnlyCount,
                        streamBottomPadding: streamBottomPadding,
                        bottomBarWidget: bottomBarWidget,
                        fabOverlay: fabOverlay,
                        filterPillTopOffset: filterPillTopOffset,
                        toastTopOffset: toastTopOffset,
                        jumpListTopOffset: jumpListTopOffset,
                      ),
                    ],
                  ),
                ),
                if (!isComposerFloating) bottomBarWidget,
              ],
            ),
            ..._buildRootOverlays(
              store: store,
              p: p,
              config: config,
              isSavedMessages: isSavedMessages,
            ),
          ],
        ),
      ),
    );
  }
}
