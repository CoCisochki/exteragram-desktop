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

  static final RegExp _kStripTranslateNoise = RegExp(
    r'https?://\S+|www\.\S+|@[a-zA-Z0-9_]+|[0-9]+|[\s\p{P}\p{S}]+',
    unicode: true,
  );

  static String _targetScriptForLang(String lang) {
    final code = lang.trim().toLowerCase().split(RegExp(r'[-_]')).first;
    switch (code) {
      case 'ru':
      case 'uk':
      case 'be':
      case 'bg':
      case 'sr':
      case 'mk':
      case 'kk':
      case 'ky':
      case 'tg':
        return 'cyrillic';
      case 'ar':
      case 'fa':
      case 'ur':
        return 'arabic';
      case 'el':
        return 'greek';
      case 'he':
      case 'iw':
        return 'hebrew';
      case 'zh':
      case 'ja':
      case 'ko':
        return 'cjk';
      default:
        return 'latin';
    }
  }

  static bool _shouldSuggestTranslation(
    List<ChatMessage> messages,
    String targetLang,
  ) {
    final targetScript = _targetScriptForLang(targetLang);
    int targetLetters = 0;
    int foreignLetters = 0;
    int sampled = 0;

    for (var i = messages.length - 1; i >= 0 && sampled < 20; i--) {
      final m = messages[i];
      if (m.isOut || m.isService || m.text.isEmpty) {
        continue;
      }
      sampled++;
      final cleaned = m.text.replaceAll(_kStripTranslateNoise, '');
      for (final rune in cleaned.runes) {
        String? script;
        if ((rune >= 0x0041 && rune <= 0x005A) ||
            (rune >= 0x0061 && rune <= 0x007A) ||
            (rune >= 0x00C0 && rune <= 0x024F) ||
            (rune >= 0x1E00 && rune <= 0x1EFF)) {
          script = 'latin';
        } else if ((rune >= 0x0400 && rune <= 0x04FF) ||
            (rune >= 0x0500 && rune <= 0x052F)) {
          script = 'cyrillic';
        } else if ((rune >= 0x0600 && rune <= 0x06FF) ||
            (rune >= 0x0750 && rune <= 0x077F) ||
            (rune >= 0x08A0 && rune <= 0x08FF)) {
          script = 'arabic';
        } else if (rune >= 0x0370 && rune <= 0x03FF) {
          script = 'greek';
        } else if (rune >= 0x0590 && rune <= 0x05FF) {
          script = 'hebrew';
        } else if ((rune >= 0x4E00 && rune <= 0x9FFF) ||
            (rune >= 0x3400 && rune <= 0x4DBF) ||
            (rune >= 0x3040 && rune <= 0x30FF) ||
            (rune >= 0xAC00 && rune <= 0xD7AF)) {
          script = 'cjk';
        }
        if (script == null) {
          continue;
        }
        if (script == targetScript) {
          targetLetters++;
        } else {
          foreignLetters++;
        }
      }
    }
    return foreignLetters >= 4 && foreignLetters > targetLetters;
  }
  List<ChatMessage>? _memoServerPinnedRef;
  List<ChatMessage> _memoPinnedMessages = const <ChatMessage>[];
  Map<String, dynamic>? _lastClipboardPastePayload;
  Map<String, dynamic>? _lastResolvedUsernamePayload;
  int _lastResolvedUsernameSeq = -1;
  bool _needsInitialUnreadScroll = false;
  int _initialScrollPeerId = 0;
  int _initialScrollTopicId = 0;
  bool _didMarkReadOnCurrentChat = false;
  int _jumpGeneration = 0;
  int _lastJumpCheckMessagesTick = -1;
  String _knownThreadKey = '';
  int _knownMaxMsgId = 0;
  final Set<int> _newlyArrivedMsgIds = <int>{};
  VoidCallback? _activeSavePickerListener;
  Timer? _activeSavePickerTimeout;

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
  }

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
      setState(() => _attachmentPreviewOpen = true);
    }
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
      setState(() {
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
      _syncEditingState(widget.store);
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

  void _onChatJumpTick() {
    if (!mounted || widget.store.activePeerId == 0 || _needsInitialUnreadScroll) {
      return;
    }
    final store = widget.store;
    final isSavedMessages =
        store.activePeerId != 0 && store.activePeerId == store.session.selfId;
    final savedTagActive = isSavedMessages &&
        (store.savedTagSearchMessages.isNotEmpty ||
            store.savedTagSearchLoading);
    final displayMessages =
        savedTagActive ? store.savedTagSearchMessages : store.visibleMessages;
    if (displayMessages.isEmpty) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.store.activePeerId != store.activePeerId) {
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
        setState(() => _attachmentPreviewOpen = true);
      } else {
        _attachmentPreviewOpen = true;
      }
    } else if (pendingCount == 0 && _attachmentPreviewOpen) {
      if (mounted) {
        setState(() => _attachmentPreviewOpen = false);
      } else {
        _attachmentPreviewOpen = false;
      }
    }
    _lastPendingAttachmentCount = pendingCount;

    if (store.activePeerId != _lastObservedPeerId ||
        store.activeTopicRootId != _lastObservedTopicRootId) {
      _lastObservedPeerId = store.activePeerId;
      _lastObservedTopicRootId = store.activeTopicRootId;
      _customEmojiSpans.clear();
      _highlightedMsgId = null;
      _highlightTimer?.cancel();
      if (_lastEditingMsgId != null) {
        final restored = _draftBeforeEdit ?? '';
        _draftBeforeEdit = null;
        _lastEditingMsgId = null;
        _composerController.value = TextEditingValue(
          text: restored,
          selection: TextSelection.collapsed(offset: restored.length),
        );
      }
      if (_emojiPickerOpen ||
          _searchJumpListOpen ||
          _pendingJumpMsgId != null ||
          _selectionMode ||
          _selectedMsgIds.isNotEmpty) {
        if (mounted) {
          setState(() {
            _emojiPickerOpen = false;
            widget.store.setEmojiPickerOpen(false);
            _searchJumpListOpen = false;
            _pendingJumpMsgId = null;
            _selectionMode = false;
            _selectedMsgIds.clear();
            _activePinIndex = 0;
          });
        }
      }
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
      _lastDraftSyncedPeerId = store.activePeerId;
      _lastDraftSyncedTopicId = store.activeTopicRootId;
      _lastDraftSyncSeq = store.draftSyncSeq;
      if (peerOrTopicChanged || _composerController.text.isEmpty) {
        _draftSaveTimer?.cancel();
        _pendingDraftPeerId = 0;
        _suppressDraftSave = true;
        final draft = store.activeDraftText;
        _composerController.value = TextEditingValue(
          text: draft,
          selection: TextSelection.collapsed(offset: draft.length),
        );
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

  static ({
    String text,
    List<_ComposerCustomEmojiSpan> customSpans,
  }) _hydrateEditingMessage(ChatMessage editing) {
    var cur = editing.text;
    final spans = <_ComposerCustomEmojiSpan>[];
    for (final e in editing.entities) {
      if (e.type == 'custom_emoji') {
        final docId = parseUint64Id(e.data);
        final start = e.offset.clamp(0, cur.length);
        final end = (e.offset + e.length).clamp(start, cur.length);
        if (docId != 0 && end > start) {
          spans.add(
            _ComposerCustomEmojiSpan(
              offset: start,
              length: end - start,
              docId: docId,
              fallback: cur.substring(start, end),
            ),
          );
        }
      }
    }

    void shiftCustomSpans(int pos, int delta) {
      for (final s in spans) {
        if (s.offset >= pos) {
          s.offset += delta;
        }
      }
    }

    final edits = <({
      int offset,
      int length,
      String prefix,
      String suffix,
      bool quote,
      bool collapsedQuote,
    })>[];
    for (final e in editing.entities) {
      final start = e.offset.clamp(0, cur.length);
      final end = (e.offset + e.length).clamp(start, cur.length);
      if (end <= start) {
        continue;
      }
      final len = end - start;
      switch (e.type) {
        case 'bold':
          edits.add((
            offset: start,
            length: len,
            prefix: '**',
            suffix: '**',
            quote: false,
            collapsedQuote: false,
          ));
          break;
        case 'italic':
          edits.add((
            offset: start,
            length: len,
            prefix: '__',
            suffix: '__',
            quote: false,
            collapsedQuote: false,
          ));
          break;
        case 'underline':
          edits.add((
            offset: start,
            length: len,
            prefix: '<u>',
            suffix: '</u>',
            quote: false,
            collapsedQuote: false,
          ));
          break;
        case 'strike':
          edits.add((
            offset: start,
            length: len,
            prefix: '~~',
            suffix: '~~',
            quote: false,
            collapsedQuote: false,
          ));
          break;
        case 'spoiler':
          edits.add((
            offset: start,
            length: len,
            prefix: '||',
            suffix: '||',
            quote: false,
            collapsedQuote: false,
          ));
          break;
        case 'code':
          edits.add((
            offset: start,
            length: len,
            prefix: '`',
            suffix: '`',
            quote: false,
            collapsedQuote: false,
          ));
          break;
        case 'pre':
          final lang = e.data.trim();
          edits.add((
            offset: start,
            length: len,
            prefix: lang.isNotEmpty ? '```$lang\n' : '```\n',
            suffix: '\n```',
            quote: false,
            collapsedQuote: false,
          ));
          break;
        case 'custom_url':
        case 'text_url':
          if (e.data.isNotEmpty) {
            edits.add((
              offset: start,
              length: len,
              prefix: '[',
              suffix: '](${e.data})',
              quote: false,
              collapsedQuote: false,
            ));
          }
          break;
        case 'blockquote':
        case 'expandable_blockquote':
          edits.add((
            offset: start,
            length: len,
            prefix: '',
            suffix: '',
            quote: true,
            collapsedQuote: e.type == 'expandable_blockquote' ||
                e.data == '1' ||
                e.data == 'collapsed',
          ));
          break;
      }
    }

    // Apply inner spans before outer spans when end offsets tie so outer markers
    // never shift subsequent inner edits out of alignment, and shift any
    // remaining unapplied edits whenever text is inserted.
    edits.sort((a, b) {
      final byEnd = (b.offset + b.length).compareTo(a.offset + a.length);
      if (byEnd != 0) {
        return byEnd;
      }
      return b.offset.compareTo(a.offset);
    });

    void shiftRemainingEdits(int fromIndex, int pos, int delta) {
      if (delta == 0) {
        return;
      }
      for (var j = fromIndex + 1; j < edits.length; j++) {
        final e = edits[j];
        var nextOffset = e.offset;
        var nextEnd = e.offset + e.length;
        if (nextOffset >= pos) {
          nextOffset += delta;
        }
        if (nextEnd >= pos) {
          nextEnd += delta;
        }
        if (nextOffset != e.offset || nextEnd != e.offset + e.length) {
          edits[j] = (
            offset: nextOffset,
            length: (nextEnd - nextOffset).clamp(0, cur.length + delta),
            prefix: e.prefix,
            suffix: e.suffix,
            quote: e.quote,
            collapsedQuote: e.collapsedQuote,
          );
        }
      }
    }

    for (var idx = 0; idx < edits.length; idx++) {
      final ed = edits[idx];
      final start = ed.offset.clamp(0, cur.length);
      final end = (ed.offset + ed.length).clamp(start, cur.length);
      if (ed.quote) {
        final marker = ed.collapsedQuote ? '>** ' : '> ';
        final sub = cur.substring(start, end);
        final lines = sub.split('\n');
        final outBuf = StringBuffer();
        var runningOffset = start;
        for (var i = 0; i < lines.length; i++) {
          if (i > 0) {
            outBuf.write('\n');
            runningOffset += 1;
          }
          outBuf.write(marker);
          shiftCustomSpans(runningOffset, marker.length);
          shiftRemainingEdits(idx, runningOffset, marker.length);
          runningOffset += marker.length + lines[i].length;
          outBuf.write(lines[i]);
        }
        final repl = outBuf.toString();
        cur = cur.replaceRange(start, end, repl);
      } else {
        if (ed.suffix.isNotEmpty) {
          cur = cur.replaceRange(end, end, ed.suffix);
          shiftCustomSpans(end, ed.suffix.length);
          shiftRemainingEdits(idx, end, ed.suffix.length);
        }
        if (ed.prefix.isNotEmpty) {
          cur = cur.replaceRange(start, start, ed.prefix);
          shiftCustomSpans(start, ed.prefix.length);
          shiftRemainingEdits(idx, start, ed.prefix.length);
        }
      }
    }
    return (text: cur, customSpans: spans);
  }

  void _syncEditingState(ChatStore store) {
    final editing = store.editingMessage;
    final nextEditId = editing?.msgId;
    if (nextEditId == _lastEditingMsgId) {
      return;
    }
    _customEmojiSpans.clear();
    if (editing != null) {
      if (_lastEditingMsgId == null) {
        _draftBeforeEdit = _composerController.text;
      }
      _lastEditingMsgId = editing.msgId;
      final hydrated = _hydrateEditingMessage(editing);
      _customEmojiSpans.addAll(hydrated.customSpans);
      _suppressEntitySync = true;
      _composerController.value = TextEditingValue(
        text: hydrated.text,
        selection: TextSelection.collapsed(offset: hydrated.text.length),
      );
      _lastTrackedComposerText = hydrated.text;
      _suppressEntitySync = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _composerFocus.requestFocus();
        }
      });
    } else {
      final restored = _draftBeforeEdit ?? '';
      _draftBeforeEdit = null;
      _lastEditingMsgId = null;
      _suppressEntitySync = true;
      _composerController.value = TextEditingValue(
        text: restored,
        selection: TextSelection.collapsed(offset: restored.length),
      );
      _lastTrackedComposerText = restored;
      _suppressEntitySync = false;
    }
  }

  void _insertCustomEmoji(int docId, String fallbackEmoji) {
    final insert = fallbackEmoji.isNotEmpty ? fallbackEmoji : '✨';
    final value = _composerController.value;
    final text = value.text;
    final sel = value.selection;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final delta = insert.length - (end - start);
    for (var i = _customEmojiSpans.length - 1; i >= 0; i--) {
      final span = _customEmojiSpans[i];
      final spanEnd = span.offset + span.length;
      if (spanEnd <= start) {
        continue;
      }
      if (span.offset >= end) {
        span.offset += delta;
      } else {
        _customEmojiSpans.removeAt(i);
      }
    }
    _customEmojiSpans.add(
      _ComposerCustomEmojiSpan(
        offset: start,
        length: insert.length,
        docId: docId,
        fallback: insert,
      ),
    );
    _customEmojiSpans.sort((a, b) => a.offset.compareTo(b.offset));
    final nextText = text.replaceRange(start, end, insert);
    final nextOffset = start + insert.length;
    _suppressEntitySync = true;
    _composerController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
    _lastTrackedComposerText = nextText;
    _suppressEntitySync = false;
    _composerFocus.requestFocus();
  }

  void _insertEmoji(String emoji) {
    final value = _composerController.value;
    final text = value.text;
    final sel = value.selection;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final nextText = text.replaceRange(start, end, emoji);
    final nextOffset = start + emoji.length;
    _composerController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
    _composerFocus.requestFocus();
  }

  void _startInitialHistoryWindow() {
    _initialHistoryTimer?.cancel();
    _awaitingInitialHistory = true;
    _initialHistoryTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted && _awaitingInitialHistory) {
        setState(() => _awaitingInitialHistory = false);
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
    if (pos.pixels <= 48 &&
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
    _composerController.value = TextEditingValue(
      text: inserted,
      selection: TextSelection.collapsed(offset: inserted.length),
    );
    _composerFocus.requestFocus();
  }

  static String _applyEmoticonReplacements(String input) {
    return input
        .replaceAllMapped(RegExp(r'(^|\s):\)(?=\s|$)'), (m) => '${m[1]}😊')
        .replaceAllMapped(RegExp(r'(^|\s):\((?=\s|$)'), (m) => '${m[1]}😞')
        .replaceAllMapped(RegExp(r'(^|\s):D(?=\s|$)'), (m) => '${m[1]}😄')
        .replaceAllMapped(RegExp(r'(^|\s);\)(?=\s|$)'), (m) => '${m[1]}😉')
        .replaceAllMapped(RegExp(r'(^|\s)<3(?=\s|$)'), (m) => '${m[1]}❤️')
        .replaceAllMapped(RegExp(r'(^|\s):P(?=\s|$)'), (m) => '${m[1]}😛');
  }

  static ({String text, List<Map<String, dynamic>> entities})
      _parseComposerFormatting(
    String raw,
    List<_ComposerCustomEmojiSpan> customSpans,
  ) {
    var cur = raw;
    final spans = <_ComposerCustomEmojiSpan>[
      for (final ce in customSpans)
        _ComposerCustomEmojiSpan(
          offset: ce.offset,
          length: ce.length,
          docId: ce.docId,
          fallback: ce.fallback,
        ),
    ];
    final mutEntities = <({
      String type,
      int start,
      int end,
      String data,
      bool atomic,
    })>[];

    String deleteRange(int delStart, int delLen) {
      if (delLen <= 0 || delStart < 0 || delStart >= cur.length) {
        return cur;
      }
      final delEnd = (delStart + delLen).clamp(delStart, cur.length);
      final actualLen = delEnd - delStart;
      cur = cur.replaceRange(delStart, delEnd, '');
      for (var i = 0; i < mutEntities.length; i++) {
        final e = mutEntities[i];
        var s = e.start;
        var end = e.end;
        if (end <= delStart) {
          continue;
        }
        if (s >= delEnd) {
          s -= actualLen;
          end -= actualLen;
        } else {
          if (s > delStart) {
            s = delStart;
          }
          if (end >= delEnd) {
            end -= actualLen;
          } else if (end > delStart) {
            end = delStart;
          }
        }
        mutEntities[i] = (
          type: e.type,
          start: s,
          end: end,
          data: e.data,
          atomic: e.atomic,
        );
      }
      for (final ce in spans) {
        if (ce.offset >= delEnd) {
          ce.offset -= actualLen;
        } else if (ce.offset > delStart) {
          ce.offset = delStart;
        }
      }
      return cur;
    }

    bool inAtomic(int start, int end) {
      for (final e in mutEntities) {
        if (e.atomic && start < e.end && end > e.start) {
          return true;
        }
      }
      return false;
    }

    // 1. Fenced code blocks (```lang\n...\n```) — atomic so inner markdown stays literal.
    final preRe = RegExp(r'```([a-zA-Z0-9_+-]*)[ \t]*\n?([\s\S]*?)\n?```');
    while (true) {
      RegExpMatch? match;
      for (final m in preRe.allMatches(cur)) {
        if (!inAtomic(m.start, m.end)) {
          match = m;
          break;
        }
      }
      if (match == null) {
        break;
      }
      final lang = (match.group(1) ?? '').trim();
      final body = match.group(2) ?? '';
      if (body.isEmpty) {
        break;
      }
      final fullStart = match.start;
      final fullEnd = match.end;
      final bodyStart = cur.indexOf(body, fullStart + 3);
      if (bodyStart < 0) {
        break;
      }
      final bodyEnd = bodyStart + body.length;
      mutEntities.add((
        type: 'pre',
        start: bodyStart,
        end: bodyEnd,
        data: lang,
        atomic: true,
      ));
      deleteRange(bodyEnd, fullEnd - bodyEnd);
      deleteRange(fullStart, bodyStart - fullStart);
    }

    // 2. Inline code (`...`) — atomic.
    final codeRe = RegExp(r'`([^`\n]+)`');
    while (true) {
      RegExpMatch? match;
      for (final m in codeRe.allMatches(cur)) {
        if (!inAtomic(m.start, m.end)) {
          match = m;
          break;
        }
      }
      if (match == null) {
        break;
      }
      final mStart = match.start;
      final mEnd = match.end;
      mutEntities.add((
        type: 'code',
        start: mStart + 1,
        end: mEnd - 1,
        data: '',
        atomic: true,
      ));
      deleteRange(mEnd - 1, 1);
      deleteRange(mStart, 1);
    }

    // 3. Contiguous blockquote groups (`>** ` collapsed or `> ` standard).
    final quoteBlockRe = RegExp(
      r'(?:^>\*\* [^\n]*(?:\n>\*\* [^\n]*)*)|(?:^> [^\n]*(?:\n> [^\n]*)*)',
      multiLine: true,
    );
    while (true) {
      RegExpMatch? match;
      for (final m in quoteBlockRe.allMatches(cur)) {
        if (!inAtomic(m.start, m.end)) {
          match = m;
          break;
        }
      }
      if (match == null) {
        break;
      }
      final blkStart = match.start;
      var blkEnd = match.end;
      final blockText = cur.substring(blkStart, blkEnd);
      final isCollapsed = blockText.startsWith('>** ');
      final marker = isCollapsed ? '>** ' : '> ';
      final quoteEntityIdx = mutEntities.length;
      mutEntities.add((
        type: 'blockquote',
        start: blkStart,
        end: blkEnd,
        data: isCollapsed ? '1' : '',
        atomic: false,
      ));
      // Strip prefixes from bottom line up so earlier offsets stay valid.
      final lines = blockText.split('\n');
      final lineOffsets = <int>[];
      var pos = blkStart;
      for (final line in lines) {
        lineOffsets.add(pos);
        pos += line.length + 1;
      }
      for (var i = lineOffsets.length - 1; i >= 0; i--) {
        if (cur.substring(lineOffsets[i]).startsWith(marker)) {
          deleteRange(lineOffsets[i], marker.length);
          blkEnd -= marker.length;
        }
      }
      final q = mutEntities[quoteEntityIdx];
      mutEntities[quoteEntityIdx] = (
        type: q.type,
        start: blkStart,
        end: blkEnd,
        data: q.data,
        atomic: false,
      );
    }

    // 4. Custom links ([label](url)), allowing tg://, t.me/, mailto:, http(s)://, tonsite://.
    final linkRe = RegExp(
      r'\[([^\]]+)\]\(((?:https?:\/\/|tg:\/\/|tc:\/\/|tonsite:\/\/|mailto:|t\.me\/|telegram\.me\/)[^\s)]+)\)',
    );
    while (true) {
      RegExpMatch? match;
      for (final m in linkRe.allMatches(cur)) {
        if (!inAtomic(m.start, m.end)) {
          match = m;
          break;
        }
      }
      if (match == null) {
        break;
      }
      final label = match.group(1)!;
      final url = match.group(2)!;
      final labelStart = match.start + 1;
      final labelEnd = labelStart + label.length;
      mutEntities.add((
        type: 'custom_url',
        start: labelStart,
        end: labelEnd,
        data: url,
        atomic: false,
      ));
      deleteRange(labelEnd, match.end - labelEnd);
      deleteRange(match.start, 1);
    }

    // 5. Nestable inline wrappers (applied repeatedly so **__text__** and ||**text**|| stack cleanly).
    final inlineRules = <({
      RegExp re,
      String type,
      int openLen,
      int closeLen,
    })>[
      (
        re: RegExp(r'\*\*(.+?)\*\*', dotAll: true),
        type: 'bold',
        openLen: 2,
        closeLen: 2,
      ),
      (
        re: RegExp(r'__(.+?)__', dotAll: true),
        type: 'italic',
        openLen: 2,
        closeLen: 2,
      ),
      (
        re: RegExp(r'~~(.+?)~~', dotAll: true),
        type: 'strike',
        openLen: 2,
        closeLen: 2,
      ),
      (
        re: RegExp(r'\|\|(.+?)\|\|', dotAll: true),
        type: 'spoiler',
        openLen: 2,
        closeLen: 2,
      ),
      (
        re: RegExp(r'<u>(.*?)</u>', dotAll: true),
        type: 'underline',
        openLen: 3,
        closeLen: 4,
      ),
    ];

    var changed = true;
    var guard = 0;
    while (changed && guard++ < 64) {
      changed = false;
      for (final rule in inlineRules) {
        for (final m in rule.re.allMatches(cur)) {
          if (inAtomic(m.start, m.end)) {
            continue;
          }
          final contentLen = m.end - m.start - rule.openLen - rule.closeLen;
          if (contentLen <= 0) {
            continue;
          }
          mutEntities.add((
            type: rule.type,
            start: m.start + rule.openLen,
            end: m.end - rule.closeLen,
            data: '',
            atomic: false,
          ));
          deleteRange(m.end - rule.closeLen, rule.closeLen);
          deleteRange(m.start, rule.openLen);
          changed = true;
          break;
        }
        if (changed) {
          break;
        }
      }
    }

    final entities = <Map<String, dynamic>>[];
    for (final e in mutEntities) {
      final len = e.end - e.start;
      if (e.start >= 0 && len > 0 && e.end <= cur.length) {
        entities.add(<String, dynamic>{
          'type': e.type,
          'offset': e.start,
          'length': len,
          'data': e.data,
        });
      }
    }
    for (final ce in spans) {
      if (ce.offset >= 0 && ce.length > 0 && ce.offset + ce.length <= cur.length) {
        entities.add(<String, dynamic>{
          'type': 'custom_emoji',
          'offset': ce.offset,
          'length': ce.length,
          'data': '${ce.docId}',
        });
      }
    }
    entities.sort((a, b) {
      final c = (a['offset'] as int).compareTo(b['offset'] as int);
      return c != 0 ? c : (b['length'] as int).compareTo(a['length'] as int);
    });
    return (text: cur, entities: entities);
  }

  void _send() {
    var text = _composerController.text;
    final hasCustom =
        _customEmojiSpans.isNotEmpty && widget.store.editingMessage == null;
    if (!hasCustom && widget.store.coreSettings.replaceEmoji && text.isNotEmpty) {
      text = _applyEmoticonReplacements(text);
    }
    if (widget.store.pendingAttachments.isNotEmpty &&
        widget.store.editingMessage == null) {
      setState(() => _attachmentPreviewOpen = true);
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
    widget.store.saveDraft(
      widget.store.activePeerId,
      '',
      topicRootId: widget.store.activeTopicRootId,
    );
    _composerFocus.requestFocus();
  }

  Future<void> _scheduleSend() async {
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
    if (raw.trim().isNotEmpty && store.editingMessage == null) {
      final parsed = _parseComposerFormatting(raw, _customEmojiSpans);
      if (_disableWebPreview ||
          _invertMedia ||
          _replyQuoteText.isNotEmpty ||
          parsed.entities.isNotEmpty) {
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
    }
    final wasSilent = store.coreSettings.sendSilentByDefault;
    if (!wasSilent) {
      store.setCoreBool('sendSilentByDefault', true);
    }
    _send();
    if (!wasSilent) {
      store.setCoreBool('sendSilentByDefault', false);
    }
    store.showToast('Sent without sound');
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
        final def = widget.store.activeAvailableReactions.defaultReaction;
        widget.store.toggleReaction(msg, def.isNotEmpty ? def : '👍');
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
    setState(() {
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
    setState(() {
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
      setState(() {
        _activePinIndex = (safeIdx + 1) % pinnedList.length;
      });
    }
  }

  void _enterSelectionWith(ChatMessage? msg) {
    setState(() {
      _selectionMode = true;
      _emojiPickerOpen = false;
      if (msg != null && !msg.isService) {
        _selectedMsgIds.add(msg.msgId);
      }
    });
  }

  void _toggleEntrySelection(List<int> msgIds) {
    setState(() {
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
    setState(() {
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
        .where(_isSavableMedia)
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
              : (Platform.environment['HOME'] ?? '/tmp'));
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
    if (mounted && _selectionMode) {
      _exitSelectionMode();
    }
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

  void _scrollToBottom() {
    if (widget.store.hasMoreNewer) {
      widget.store.jumpToLatest();
    }
    if (!_didMarkReadOnCurrentChat && widget.store.activePeerId != 0) {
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
        if (!m.isService && m.msgId >= explicitUnreadId) {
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
    setState(() => _highlightedMsgId = msgId);
    _highlightTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted && _highlightedMsgId == msgId) {
        setState(() => _highlightedMsgId = null);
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
      setState(() => _matchCursor = nextCursor);
      _jumpToMessageIndex(messages, target.localIndex!);
    } else {
      _pendingJumpMsgId = target.message.msgId;
      widget.store.jumpToMessage(
        widget.store.activePeerId,
        target.message.msgId,
      );
      setState(() {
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
    setState(() {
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
    setState(() {
      _matchCursor = 0;
      if (value.trim().isEmpty && !hasFilters) {
        _searchJumpListOpen = false;
      }
    });
    if (nextMatches.isNotEmpty && nextMatches.first.localIndex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _jumpToMessageIndex(messages, nextMatches.first.localIndex!);
        }
      });
    }
  }

  void _onSearchQueryChanged(
    String value,
    ChatStore store,
    List<ChatMessage> messages,
  ) {
    _runInChatSearch(value, store, messages);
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
    final chosen = await _showSearchSenderPickerDialog(
      context,
      store,
      senders,
      _searchFromPeerId,
    );
    if (!mounted || chosen == null) return;
    setState(() {
      _searchFromPeerId = chosen.id;
      _searchFromPeerName = chosen.name;
    });
    _runInChatSearch(_searchController.text, store, messages);
  }

  Future<void> _openSearchDatePicker(
    ChatStore store,
    List<ChatMessage> messages,
  ) async {
    final chosen = await _showSearchDatePickerDialog(
      context,
      store.palette,
      store.config,
      initialMinDate: _searchMinDate,
    );
    if (!mounted || chosen == null) return;
    setState(() {
      _searchMinDate = chosen.minDate;
      _searchMaxDate = chosen.maxDate;
      _searchDateLabel = chosen.label;
    });
    _runInChatSearch(_searchController.text, store, messages);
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
      _knownThreadKey = '${store.activePeerId}:${store.activeTopicRootId}';
      _knownMaxMsgId = 0;
      _newlyArrivedMsgIds.clear();
      if (store.activePeerId != 0) {
        _needsInitialUnreadScroll = true;
        _initialScrollPeerId = store.activePeerId;
        _initialScrollTopicId = store.activeTopicRootId;
        store.loadPinnedMessages(
          store.activePeerId,
          topicRootId: store.activeTopicRootId,
        );
        _startInitialHistoryWindow();
      } else {
        _needsInitialUnreadScroll = false;
        _initialScrollPeerId = 0;
        _initialScrollTopicId = 0;
        _initialHistoryTimer?.cancel();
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
              setState(() {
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
            setState(() => _searchJumpListOpen = !_searchJumpListOpen);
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
          setState(() {
            _searchFromPeerId = 0;
            _searchFromPeerName = '';
          });
          _runInChatSearch(_searchController.text, store, messages);
        },
        onPickSearchDate: () => _openSearchDatePicker(store, messages),
        onClearSearchDate: () {
          setState(() {
            _searchMinDate = 0;
            _searchMaxDate = 0;
            _searchDateLabel = '';
          });
          _runInChatSearch(_searchController.text, store, messages);
        },
        isSavedMessages: isSavedMessages,
        savedSublistsOpen: _savedSublistsOpen,
        onToggleSavedSublists: () =>
            setState(() => _savedSublistsOpen = !_savedSublistsOpen),
        onToggleTranslateBar: () {
          final peerId = store.activePeerId;
          if (peerId == 0) return;
          setState(() => _translationBarDismissedPeers.remove(peerId));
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
                  setState(
                    () => _translationBarDismissedPeers.add(store.activePeerId),
                  );
                },
              )
            : null,
      ),
    );

    final replyThumb = store.replyingTo?.mediaType == 'photo'
        ? store.photoFor(
            store.replyingTo!.peerId,
            store.replyingTo!.msgId,
          )
        : null;

    final hasSavableMedia = _selectionMode &&
        _selectedMessagesInOrder(messages).any(_isSavableMedia);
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
                  setState(() => _replyQuoteText = '');
                }
              },
              replyQuote: store.replyingTo != null ? _replyQuoteText : '',
              onClearReplyQuote: () => setState(() => _replyQuoteText = ''),
              disableWebPreview: _disableWebPreview,
              onToggleDisableWebPreview: (v) =>
                  setState(() => _disableWebPreview = v),
              invertMedia: _invertMedia,
              onToggleInvertMedia: (v) => setState(() => _invertMedia = v),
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
              onCreatePoll: store.activePeerId != 0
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
                setState(() => _emojiPickerOpen = !_emojiPickerOpen);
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
        _newlyArrivedMsgIds.clear();
      }
      if (displayMessages.isNotEmpty) {
        var maxId = _knownMaxMsgId;
        if (_knownMaxMsgId == 0) {
          for (final m in displayMessages) {
            if (m.msgId > maxId) {
              maxId = m.msgId;
            }
          }
          _knownMaxMsgId = maxId;
        } else {
          final startCheck = math.max(0, displayMessages.length - 4);
          for (var i = startCheck; i < displayMessages.length; i++) {
            final m = displayMessages[i];
            if (m.msgId > _knownMaxMsgId) {
              _newlyArrivedMsgIds.add(m.msgId);
              if (m.msgId > maxId) {
                maxId = m.msgId;
              }
            }
          }
          _knownMaxMsgId = maxId;
          if (_newlyArrivedMsgIds.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _newlyArrivedMsgIds.clear();
            });
          }
        }
      }
    }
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
            clipBehavior: Clip.hardEdge,
            padding: EdgeInsets.fromLTRB(
              12,
              streamTopPadding,
              12,
              streamBottomPadding,
            ),
            itemCount: entries.length + (showTopLoader ? 1 : 0),
            itemBuilder: (context, index) {
            if (showTopLoader && index == entries.length) {
              return Padding(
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

            final constrained = RepaintBoundary(
              child: _NewMessageAppear(
                key: ValueKey<String>('appear_${entry.first.msgId}'),
                animate: animateAppear,
                child: itemColumn,
              ),
            );

            return _TrackedMessageSlot(
              key: ValueKey<int>(entry.first.msgId),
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
                                  switchOutCurve: Curves.easeIn,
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
                            ],
                          ),
                        ),
                      ),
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
                                  setState(() => _searchJumpListOpen = false),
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
                                setState(() => _emojiPickerOpen = false);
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
                    ],
                  ),
                ),
                if (!isComposerFloating) bottomBarWidget,
              ],
            ),
            if (_savedSublistsOpen &&
                isSavedMessages &&
                store.activeSavedSublistPeerId == 0)
              Positioned.fill(
                child: SavedSublistsPane(
                  store: store,
                  onClose: () => setState(() => _savedSublistsOpen = false),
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
                      setState(() => _attachmentPreviewOpen = false);
                    }
                  },
                  onSent: () {
                    if (mounted) {
                      setState(() => _attachmentPreviewOpen = false);
                    }
                    _composerFocus.requestFocus();
                  },
                  onSend: (caption, compress) {
                    setState(() => _attachmentPreviewOpen = false);
                    store.sendPendingAttachments(
                      caption: caption,
                      compressImages: compress,
                    );
                    _composerFocus.requestFocus();
                  },
                  onCancel: () {
                    setState(() => _attachmentPreviewOpen = false);
                    store.clearPendingAttachments();
                    _composerFocus.requestFocus();
                  },
                ),
              ),
          ],
        ),
      ),
    );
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

class _SearchMatchEntry {
  const _SearchMatchEntry({
    required this.message,
    required this.localIndex,
  });

  final ChatMessage message;
  final int? localIndex;
}

class _TimelineEntry {
  const _TimelineEntry.single(this.message) : album = null;
  const _TimelineEntry.album(List<ChatMessage> this.album) : message = null;

  final ChatMessage? message;
  final List<ChatMessage>? album;

  bool get isAlbum => album != null;
  ChatMessage get first => album != null ? album!.first : message!;
  ChatMessage get last => album != null ? album!.last : message!;
  List<int> get msgIds => album != null
      ? album!.map((m) => m.msgId).toList(growable: false)
      : <int>[message!.msgId];
}

class _TrackedMessageSlot extends StatefulWidget {
  const _TrackedMessageSlot({
    super.key,
    required this.msgIds,
    required this.onMount,
    required this.onUnmount,
    required this.child,
  });

  final List<int> msgIds;
  final void Function(int msgId, BuildContext context) onMount;
  final void Function(int msgId) onUnmount;
  final Widget child;

  @override
  State<_TrackedMessageSlot> createState() => _TrackedMessageSlotState();
}

class _TrackedMessageSlotState extends State<_TrackedMessageSlot> {
  void _register(List<int> ids) {
    for (final id in ids) {
      widget.onMount(id, context);
    }
  }

  void _unregister(List<int> ids) {
    for (final id in ids) {
      widget.onUnmount(id);
    }
  }

  @override
  void initState() {
    super.initState();
    _register(widget.msgIds);
  }

  @override
  void didUpdateWidget(covariant _TrackedMessageSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _unregister(oldWidget.msgIds);
    _register(widget.msgIds);
  }

  @override
  void dispose() {
    _unregister(widget.msgIds);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

class _NewMessageAppear extends StatefulWidget {
  const _NewMessageAppear({
    super.key,
    required this.animate,
    required this.child,
  });

  final bool animate;
  final Widget child;

  @override
  State<_NewMessageAppear> createState() => _NewMessageAppearState();
}

class _NewMessageAppearState extends State<_NewMessageAppear>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 190),
      value: widget.animate ? 0.0 : 1.0,
    );
    _opacity = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOutCubic,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.14),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: Curves.easeOutCubic,
      ),
    );
    if (widget.animate) {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animate) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

class _ChatHeaderChrome extends StatelessWidget {
  const _ChatHeaderChrome({
    required this.store,
    required this.palette,
    required this.config,
    required this.peerInfo,
    required this.activeUnreadCount,
    required this.isMuted,
    required this.selectionMode,
    required this.onToggleSelectionMode,
    required this.pinnedMessage,
    required this.pinnedIndex,
    required this.pinnedTotal,
    required this.pinnedThumb,
    required this.onTapPinned,
    required this.onOpenPinnedSheet,
    required this.searchController,
    required this.searchFocus,
    required this.matchCount,
    required this.serverOnlyCount,
    required this.activeMatchIndex,
    required this.jumpListOpen,
    required this.onToggleJumpList,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSearchPrevious,
    required this.onSearchNext,
    this.searchFromName = '',
    this.searchDateLabel = '',
    this.onPickSearchSender,
    this.onClearSearchSender,
    this.onPickSearchDate,
    this.onClearSearchDate,
    this.isSavedMessages = false,
    this.savedSublistsOpen = false,
    this.onToggleSavedSublists,
    this.onToggleTranslateBar,
    this.translationBar,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final PeerInfo? peerInfo;
  final int activeUnreadCount;
  final bool isMuted;
  final bool selectionMode;
  final VoidCallback onToggleSelectionMode;
  final ChatMessage? pinnedMessage;
  final int pinnedIndex;
  final int pinnedTotal;
  final Uint8List? pinnedThumb;
  final VoidCallback onTapPinned;
  final VoidCallback onOpenPinnedSheet;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final int matchCount;
  final int serverOnlyCount;
  final int activeMatchIndex;
  final bool jumpListOpen;
  final VoidCallback onToggleJumpList;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onSearchPrevious;
  final VoidCallback onSearchNext;
  final String searchFromName;
  final String searchDateLabel;
  final VoidCallback? onPickSearchSender;
  final VoidCallback? onClearSearchSender;
  final VoidCallback? onPickSearchDate;
  final VoidCallback? onClearSearchDate;
  final bool isSavedMessages;
  final bool savedSublistsOpen;
  final VoidCallback? onToggleSavedSublists;
  final VoidCallback? onToggleTranslateBar;
  final Widget? translationBar;

  bool _isSavedPeer(PeerInfo? info) {
    if (info != null && info.isSelf) {
      return true;
    }
    final pid = info?.peerId ?? store.activePeerId;
    return isSavedMessages ||
        (pid != 0 && store.session.selfId != 0 && pid == store.session.selfId);
  }

  Widget _buildHeaderAvatar(PeerInfo info, double size) {
    if (_isSavedPeer(info)) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: palette.accent,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: SolarIcon(
          'saved',
          size: size * 0.52,
          color: Colors.white,
        ),
      );
    }
    return TickerMode(
      enabled: store.coreSettings
          .isAnimationEnabled(PowerSavingBits.chatUserpics),
      child: PeerAvatar(
        size: size,
        colorIndex: info.colorIndex,
        initials: info.initials,
        avatarCorners: config.avatarCorners,
        store: store,
        peerId: info.peerId,
        hasAvatar: info.hasAvatar,
      ),
    );
  }

  void _onHeaderIdentityTap(BuildContext context, int peerId) {
    final info = peerInfo;
    if (_isSavedPeer(info)) {
      if (store.activeSavedSublistPeerId == 0 &&
          onToggleSavedSublists != null) {
        onToggleSavedSublists!();
        return;
      }
      if (peerId != 0) {
        showPeerProfileModal(context, store, peerId: peerId);
      }
      return;
    }
    if (info != null && info.isForum && store.activeTopicRootId > 0) {
      showTopicInfoModal(
        context,
        store,
        peerId: peerId,
        topicRootId: store.activeTopicRootId,
      );
      return;
    }
    if (store.activeTopicRootId != 0) {
      if (!store.infoPanelOpen) {
        store.toggleInfoPanel();
      }
      return;
    }
    showPeerProfileModal(context, store, peerId: peerId);
  }

  ForumTopicItem? _findActiveForumTopic(PeerInfo info) {
    if (!info.isForum || store.activeTopicRootId <= 0) {
      return null;
    }
    for (final t in store.forumTopicsFor(info.peerId)) {
      if (t.rootId == store.activeTopicRootId) {
        return t;
      }
    }
    return null;
  }

  Widget _buildHeaderTitleRow(
    BuildContext context,
    PeerInfo info,
    TextStyle titleStyle,
    bool isMuted, {
    bool centerRow = false,
  }) {
    final isOpenTopic = info.isForum && store.activeTopicRootId > 0;
    if (isOpenTopic) {
      final topic = _findActiveForumTopic(info);
      final topicTitle = (topic?.title.isNotEmpty ?? false)
          ? topic!.title
          : (store.activeTopicTitle.isNotEmpty
              ? store.activeTopicTitle
              : (info.topicTitle.isNotEmpty
                  ? info.topicTitle
                  : 'Topic #${store.activeTopicRootId}'));
      final topicIconId = (topic?.iconId ?? 0) != 0
          ? topic!.iconId
          : info.topicIconId;
      final topicColorId = topic?.colorId ??
          (store.activeTopicColorId != 0
              ? store.activeTopicColorId
              : info.topicColorId);
      final isGeneral =
          (topic?.isGeneral ?? false) || store.activeTopicRootId == 1;
      final iconColor = forumTopicColorFor(topicColorId);
      final topicIcon = topicIconId != 0
          ? AnimatedCustomEmoji(
              store: store,
              docId: topicIconId,
              size: 18,
              animate: store.coreSettings
                  .isAnimationEnabled(PowerSavingBits.emojiStatus),
              fallbackWidget: isGeneral
                  ? SolarIcon('hashtag', size: 17, color: palette.textSecondary)
                  : SolarIcon('chat', size: 17, color: iconColor),
            )
          : (isGeneral
              ? SolarIcon('hashtag', size: 17, color: palette.textSecondary)
              : Container(
                  width: 19,
                  height: 19,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon('hashtag', size: 12, color: iconColor),
                ));
      return Row(
        mainAxisSize: centerRow ? MainAxisSize.min : MainAxisSize.max,
        children: <Widget>[
          topicIcon,
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: buildAppleEmojiSpans(topicTitle, style: titleStyle),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isMuted) ...<Widget>[
            const SizedBox(width: 5),
            SolarIcon(
              'list_mute',
              size: 13,
              color: palette.iconSecondary,
            ),
          ],
          if (config.ayuGhostEnabled) _buildGhostBadge(),
        ],
      );
    }
    var savedSublistTitle = '';
    if (store.activeSavedSublistPeerId != 0) {
      for (final s in store.savedSublists) {
        if (s.peerId == store.activeSavedSublistPeerId) {
          savedSublistTitle = s.title;
          break;
        }
      }
    }
    final isSaved = _isSavedPeer(info);
    final baseTitle = isSaved ? 'Saved Messages' : info.title;
    final titleText = store.activeTopicRootId > 0
        ? '$baseTitle  ·  Comments'
        : (store.activeSavedSublistPeerId != 0
            ? (savedSublistTitle.isNotEmpty
                ? '$baseTitle  ·  $savedSublistTitle'
                : baseTitle)
            : baseTitle);
    return Row(
      mainAxisSize: centerRow ? MainAxisSize.min : MainAxisSize.max,
      children: <Widget>[
        Flexible(
          child: Text.rich(
            TextSpan(
              children: buildAppleEmojiSpans(titleText, style: titleStyle),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (!isSaved)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: TickerMode(
              enabled: store.coreSettings
                  .isAnimationEnabled(PowerSavingBits.emojiStatus),
              child: PeerBadgesRow(
                store: store,
                peerId: info.peerId,
                peerTitle: info.title,
                size: 15,
                isVerified: info.isVerified,
                isPremium: info.isPremium,
                isScam: info.isScam,
                isFake: info.isFake,
                isChannel: info.peerKind == 'channel',
                emojiStatusDocId: info.emojiStatusDocId,
                color: palette.accent,
                onTapExteraBadge: () => showExteraBadgePerksModal(
                  context,
                  store,
                  peerId: info.peerId,
                  peerTitle: info.title,
                  isChannel: info.peerKind == 'channel',
                ),
              ),
            ),
          ),
        if (isMuted) ...<Widget>[
          const SizedBox(width: 4),
          SolarIcon(
            'list_mute',
            size: 13,
            color: palette.iconSecondary,
          ),
        ],
        if (config.ayuGhostEnabled) _buildGhostBadge(),
      ],
    );
  }

  String _formatSubtitleCounts(String text) {
    return text.replaceAllMapped(
      RegExp(r'\b(\d{4,})\b(?=\s+(?:subscribers?|members?|online)\b)'),
      (m) {
        final raw = m.group(1)!;
        final val = int.tryParse(raw);
        return val != null ? formatGroupedInt(val) : raw;
      },
    );
  }

  ({String text, bool isAccent, bool isTyping}) _resolveSubtitle(PeerInfo info) {
    if (info.isForum && store.activeTopicRootId > 0) {
      final topic = _findActiveForumTopic(info);
      final count = (info.topicRootId == store.activeTopicRootId &&
              info.topicMessagesCount >= 0)
          ? info.topicMessagesCount
          : (topic?.messagesCount ?? -1);
      final label = count >= 0
          ? '${formatGroupedInt(count)} ${count == 1 ? 'message' : 'messages'}'
          : 'Topic';
      return (text: label, isAccent: false, isTyping: false);
    }
    if (_isSavedPeer(info)) {
      final subText = store.activeSavedSublistPeerId != 0
          ? 'Saved Messages'
          : (savedSublistsOpen
              ? 'tap to view as messages'
              : 'tap to view as chats');
      return (text: subText, isAccent: false, isTyping: false);
    }
    final typing = store.typingFor(info.peerId);
    if (typing.isNotEmpty) {
      return (text: typing, isAccent: true, isTyping: true);
    }
    final onlineText = store.onlineTextFor(info.peerId);
    final isOnline = store.isPeerOnline(
      info.peerId,
      fallback: info.isOnline,
    );
    final rawSub = onlineText.isNotEmpty
        ? onlineText
        : (isOnline && info.peerKind == 'user'
            ? 'online'
            : (info.subtitle.isNotEmpty
                ? info.subtitle
                : (info.membersCount > 0 &&
                        (info.peerKind == 'channel' || info.peerKind == 'group')
                    ? '${info.membersCount} ${info.peerKind == 'channel' ? (info.membersCount == 1 ? 'subscriber' : 'subscribers') : (info.membersCount == 1 ? 'member' : 'members')}'
                    : (info.username.isNotEmpty ? '@${info.username}' : ''))));
    final resolved = _formatSubtitleCounts(rawSub);
    final displayText = (config.ayuStreamerMode &&
            (resolved.startsWith('@') || resolved.startsWith('+')))
        ? store.redactForStreamer(resolved, fallback: 'Streamer Mode')
        : resolved;
    final isAccent = displayText.toLowerCase() == 'online' ||
        (isOnline && info.peerKind == 'user');
    return (text: displayText, isAccent: isAccent, isTyping: false);
  }

  Widget _buildGhostBadge() {
    return Padding(
      padding: const EdgeInsets.only(left: 5),
      child: Tooltip(
        message: 'Ghost Mode active',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: palette.accentSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: SolarIcon(
            'ghost',
            size: 13,
            color: palette.accent,
          ),
        ),
      ),
    );
  }

  bool get _showCaptionControls =>
      config.showWindowButtons &&
      !(store.infoPanelOpen && store.peerInfo != null);

  Future<void> _openHeaderMenu(BuildContext buttonContext) async {
    final renderObject = buttonContext.findRenderObject();
    if (renderObject is! RenderBox) {
      return;
    }
    final anchorGlobal = renderObject.localToGlobal(
      Offset(renderObject.size.width, renderObject.size.height),
    );
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final info = peerInfo;
    final peerId = info?.peerId ?? store.activePeerId;
    final peerTitle =
        (info?.title ?? '').trim().isNotEmpty ? info!.title : 'Chat';
    final isUser = info?.peerKind == 'user';
    final isChannelOrGroup =
        info?.peerKind == 'channel' || info?.peerKind == 'group';
    final isSaved = _isSavedPeer(info);
    final hasSearchQuery =
        store.inChatSearchOpen && searchController.text.trim().isNotEmpty;

    final selected = await showExteraGlassMenu<String>(
      context: buttonContext,
      anchorGlobal: anchorGlobal,
      palette: palette,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: fontFamily,
      width: 232.0,
      options: <({String value, String label, bool selected, String? icon})>[
        (
          value: 'search',
          label: store.inChatSearchOpen ? 'Close Search' : 'Search Messages',
          selected: store.inChatSearchOpen,
          icon: 'search',
        ),
        if (hasSearchQuery)
          const (
            value: 'clear_search',
            label: 'Clear Search',
            selected: false,
            icon: 'clear',
          ),
        if (peerId != 0 && !isSaved)
          (
            value: 'view_profile',
            label: isUser ? 'View Profile' : 'Peer Info',
            selected: false,
            icon: isUser ? 'profile' : 'info',
          ),
        if (peerId != 0 && (info?.isForum ?? false))
          const (
            value: 'view_topics',
            label: 'View Topics',
            selected: false,
            icon: 'all_chats',
          ),
        if (peerId != 0 && isChannelOrGroup)
          (
            value: 'manage_chat',
            label: info?.peerKind == 'channel'
                ? 'Manage Channel'
                : 'Manage Group',
            selected: false,
            icon: 'edit',
          ),
        if (peerId != 0)
          (
            value: 'toggle_mute',
            label: isMuted ? 'Unmute Notifications' : 'Mute Notifications',
            selected: false,
            icon: isMuted ? 'unmute' : 'mute',
          ),
        if (peerId != 0 && (config.ayuGhostEnabled || activeUnreadCount > 0))
          const (
            value: 'mark_read',
            label: 'Mark as Read',
            selected: false,
            icon: 'check_double',
          ),
        if (peerId != 0 && isUser && !isSaved) ...const <({
          String value,
          String label,
          bool selected,
          String? icon,
        })>[
          (
            value: 'voice_call',
            label: 'Voice Call',
            selected: false,
            icon: 'calls',
          ),
          (
            value: 'video_call',
            label: 'Video Call',
            selected: false,
            icon: 'video',
          ),
        ],
        if (peerId != 0 && onToggleTranslateBar != null)
          (
            value: 'translate_chat',
            label: store.chatTranslationEnabledFor(peerId)
                ? 'Show Original Chat'
                : 'Translate Chat',
            selected: store.chatTranslationEnabledFor(peerId),
            icon: 'translate',
          ),
        if (isSaved && onToggleSavedSublists != null)
          (
            value: 'saved_sublists',
            label: savedSublistsOpen ? 'View as Messages' : 'View as Chats',
            selected: savedSublistsOpen,
            icon: 'contacts',
          ),
        (
          value: 'select_messages',
          label: selectionMode ? 'Cancel Selection' : 'Select Messages',
          selected: selectionMode,
          icon: 'check',
        ),
        if (peerId != 0 && isChannelOrGroup)
          const (
            value: 'boosts',
            label: 'Boosts',
            selected: false,
            icon: 'settings_premium',
          ),
        if (peerId != 0)
          const (
            value: 'set_wallpaper',
            label: 'Set Chat Wallpaper',
            selected: false,
            icon: 'palette',
          ),
        if (peerId != 0)
          const (
            value: 'export_chat',
            label: 'Export Chat',
            selected: false,
            icon: 'download',
          ),
      ],
    );

    if (!buttonContext.mounted || selected == null) {
      return;
    }
    switch (selected) {
      case 'search':
        store.toggleInChatSearch();
        break;
      case 'clear_search':
        onClearSearch();
        break;
      case 'view_profile':
        if (peerId != 0) {
          showPeerProfileModal(buttonContext, store, peerId: peerId);
        }
        break;
      case 'view_topics':
        if (peerId != 0) {
          store.openForumPane(peerId);
        }
        break;
      case 'manage_chat':
        if (peerId != 0) {
          showChatAdminModal(buttonContext, store, peerId);
        }
        break;
      case 'toggle_mute':
        if (peerId != 0) {
          store.setPeerMuted(peerId, !isMuted);
          store.showToast(
            isMuted ? 'Notifications enabled' : 'Notifications muted',
          );
        }
        break;
      case 'mark_read':
        if (peerId != 0) {
          store.markPeerReadExplicit(peerId);
        }
        break;
      case 'voice_call':
        if (peerId != 0) {
          store.startCall(peerId, video: false);
        }
        break;
      case 'video_call':
        if (peerId != 0) {
          store.startCall(peerId, video: true);
        }
        break;
      case 'select_messages':
        onToggleSelectionMode();
        break;
      case 'translate_chat':
        onToggleTranslateBar?.call();
        break;
      case 'saved_sublists':
        onToggleSavedSublists?.call();
        break;
      case 'boosts':
        if (peerId != 0) {
          showBoostsModal(buttonContext, store, peerId);
        }
        break;
      case 'set_wallpaper':
        if (peerId != 0) {
          _showPerChatWallpaperDialog(buttonContext, store, peerId, peerTitle);
        }
        break;
      case 'export_chat':
        if (peerId != 0) {
          showChatExportModal(buttonContext, store, peerId, peerTitle);
        }
        break;
    }
  }

  Widget _buildPeerIdentity(
    BuildContext context, {
    required PeerInfo info,
    required double avatarSize,
    required bool compact,
    required VoidCallback onTapAvatar,
    required VoidCallback onTapTitle,
  }) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final showHeaderAvatar = config.showChatHeaderAvatar &&
        !(info.isForum && store.activeTopicRootId > 0);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showHeaderAvatar) ...<Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapAvatar,
              child: _buildHeaderAvatar(info, avatarSize),
            ),
          ),
          SizedBox(width: compact ? 9 : 10),
        ],
        Flexible(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapTitle,
              child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: config.centerTitle
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: <Widget>[
              _buildHeaderTitleRow(
                context,
                info,
                TextStyle(
                  color: p.textPrimary,
                  fontSize: compact ? 14 : 14.5,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
                isMuted,
                centerRow: true,
              ),
              ValueListenableBuilder<String>(
                valueListenable: store.typingNotifier(info.peerId),
                builder: (context, _, __) {
                  return ValueListenableBuilder<
                      ({bool isOnline, String onlineText})>(
                    valueListenable: store.onlineNotifier(info.peerId),
                    builder: (context, _, __) {
                      final sub = _resolveSubtitle(info);
                      if (sub.text.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (sub.isTyping) ...<Widget>[
                              ExteraTypingDots(
                                color: p.accent,
                                size: 3.6,
                                spacing: 2.2,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Flexible(
                              child: Text(
                                sub.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: sub.isAccent
                                      ? p.accent
                                      : p.textSecondary,
                                  fontSize: 12,
                                  height: 1.15,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionIcons({required bool roundButtons}) {
    final p = palette;
    final isSaved = _isSavedPeer(peerInfo);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (isSaved && onToggleSavedSublists != null) ...<Widget>[
          _HeaderIconButton(
            tooltip: savedSublistsOpen ? 'View as Messages' : 'View as Chats',
            icon: 'contacts',
            active: savedSublistsOpen,
            round: roundButtons,
            palette: p,
            onTap: onToggleSavedSublists!,
          ),
          const SizedBox(width: 2),
        ],
        _HeaderIconButton(
          tooltip: 'Search messages',
          icon: 'search',
          active: store.inChatSearchOpen,
          round: roundButtons,
          palette: p,
          onTap: store.toggleInChatSearch,
        ),
        const SizedBox(width: 2),
        _HeaderIconButton(
          tooltip: 'Chat info',
          icon: 'sidebar',
          active: store.infoPanelOpen,
          round: roundButtons,
          palette: p,
          onTap: store.toggleInfoPanel,
        ),
        const SizedBox(width: 2),
        Builder(
          builder: (btnCtx) => _HeaderIconButton(
            tooltip: 'More options',
            icon: 'more',
            active: false,
            round: roundButtons,
            palette: p,
            onTap: () => _openHeaderMenu(btnCtx),
          ),
        ),
        if (_showCaptionControls) ...<Widget>[
          Container(
            width: 1,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            color: p.divider.withValues(alpha: p.isDark ? 0.5 : 0.8),
          ),
          WindowCaptionControls(
            bridge: store.bridge,
            palette: p,
            visible: true,
            isMaximized: store.isWindowMaximized,
          ),
        ],
      ],
    );
  }

  Widget _buildFloatingPillsHeader(BuildContext context) {
    final p = palette;
    final info = peerInfo;
    final hasPin = pinnedMessage != null;
    final showBack =
        store.activeTopicRootId != 0 || store.activeSavedSublistPeerId != 0;
    final fadeHeight = 100.0 +
        (hasPin ? 56.0 : 0.0) +
        (translationBar != null ? 42.0 : 0.0) +
        (store.inChatSearchOpen ? 50.0 : 0.0);

    return Stack(
      children: <Widget>[
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: GlassProgressiveFade(
            palette: p,
            height: fadeHeight,
            isBottom: false,
            surfaceStyle: config.glassSurfaceStyle,
          ),
        ),
        Positioned.fill(
          child: WindowDragArea(
            bridge: store.bridge,
            child: const SizedBox.expand(),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: info == null
                        ? const SizedBox(height: ExteraTokens.floatingPillHeight)
                        : Align(
                            alignment: Alignment.centerLeft,
                            child: GlassSurface(
                              palette: p,
                              baseColor: p.headerBg,
                              surfaceStyle: config.glassSurfaceStyle,
                              outlineStyle: config.glassOutlineStyle,
                              borderRadius: BorderRadius.circular(23),
                              height: ExteraTokens.floatingPillHeight,
                              skipBackdropBlur: true,
                              padding: EdgeInsets.only(
                                left: showBack
                                    ? 4
                                    : ((config.showChatHeaderAvatar &&
                                            !(info.isForum &&
                                                store.activeTopicRootId > 0))
                                        ? 7
                                        : 16),
                                right: 16,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (showBack) ...<Widget>[
                                    _HeaderIconButton(
                                      tooltip: 'Back',
                                      icon: 'back',
                                      active: false,
                                      round: true,
                                      palette: p,
                                      onTap: () {
                                        if (store.activeSavedSublistPeerId !=
                                            0) {
                                          store.clearSavedSublistFilter();
                                          store.openSavedMessages();
                                        } else {
                                          store.navigateBack();
                                        }
                                      },
                                    ),
                                    const SizedBox(width: 2),
                                  ],
                                  Flexible(
                                    child: _buildPeerIdentity(
                                      context,
                                      info: info,
                                      avatarSize: 32,
                                      compact: false,
                                      onTapAvatar: () => _onHeaderIdentityTap(
                                        context,
                                        info.peerId,
                                      ),
                                      onTapTitle: () => _onHeaderIdentityTap(
                                        context,
                                        info.peerId,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  GlassSurface(
                    palette: p,
                    baseColor: p.headerBg,
                    surfaceStyle: config.glassSurfaceStyle,
                    outlineStyle: config.glassOutlineStyle,
                    borderRadius: BorderRadius.circular(23),
                    height: ExteraTokens.floatingPillHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    skipBackdropBlur: true,
                    child: _buildActionIcons(roundButtons: true),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: ExteraMotion.duration(
                context,
                ExteraSprings.smoothDuration,
              ),
              curve: ExteraSprings.smooth,
              alignment: Alignment.topCenter,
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
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, -0.15),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: pinnedMessage != null
                    ? Padding(
                        key: const ValueKey<String>('pinned_floating'),
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                        child: _PinnedMessageBar(
                          store: store,
                          palette: p,
                          config: config,
                          message: pinnedMessage!,
                          activeIndex: pinnedIndex,
                          totalCount: pinnedTotal,
                          thumbBytes: pinnedThumb,
                          floating: true,
                          borderless: false,
                          skipBackdropBlur: true,
                          onTap: onTapPinned,
                          onOpenSheet: onOpenPinnedSheet,
                        ),
                      )
                    : const SizedBox(
                        key: ValueKey<String>('pinned_floating_empty'),
                        width: double.infinity,
                        height: 0,
                      ),
              ),
            ),
            if (translationBar != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: translationBar!,
              ),
            if (store.inChatSearchOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: _InChatSearchBar(
                  palette: p,
                  config: config,
                  controller: searchController,
                  focusNode: searchFocus,
                  matchCount: matchCount,
                  serverOnlyCount: serverOnlyCount,
                  activeMatchIndex: activeMatchIndex,
                  jumpListOpen: jumpListOpen,
                  floating: true,
                  borderless: false,
                  skipBackdropBlur: true,
                  onToggleJumpList: onToggleJumpList,
                  onChanged: onSearchChanged,
                  onClear: onClearSearch,
                  onPrevious: onSearchPrevious,
                  onNext: onSearchNext,
                  onClose: store.toggleInChatSearch,
                  fromName: searchFromName,
                  dateLabel: searchDateLabel,
                  onPickSender: onPickSearchSender,
                  onClearSender: onClearSearchSender,
                  onPickDate: onPickSearchDate,
                  onClearDate: onClearSearchDate,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildM3MinimalHeader(BuildContext context) {
    final p = palette;
    final info = peerInfo;
    final hasPin = pinnedMessage != null;
    final showBack =
        store.activeTopicRootId != 0 || store.activeSavedSublistPeerId != 0;
    final fadeHeight = 100.0 +
        (hasPin ? 56.0 : 0.0) +
        (translationBar != null ? 42.0 : 0.0) +
        (store.inChatSearchOpen ? 50.0 : 0.0);

    return Stack(
      children: <Widget>[
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: GlassProgressiveFade(
            palette: p,
            height: fadeHeight,
            isBottom: false,
            surfaceStyle: config.glassSurfaceStyle,
          ),
        ),
        Positioned.fill(
          child: WindowDragArea(
            bridge: store.bridge,
            child: const SizedBox.expand(),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: info == null
                        ? const SizedBox(height: 44)
                        : Center(
                            child: GlassSurface(
                              palette: p,
                              baseColor: p.headerBg,
                              surfaceStyle: config.glassSurfaceStyle,
                              outlineStyle: GlassOutlineStyle.hidden,
                              shadows: const <BoxShadow>[],
                              borderRadius: BorderRadius.circular(22),
                              height: 44,
                              skipBackdropBlur: true,
                              padding: EdgeInsets.only(
                                left: showBack
                                    ? 4
                                    : ((config.showChatHeaderAvatar &&
                                            !(info.isForum &&
                                                store.activeTopicRootId > 0))
                                        ? 7
                                        : 16),
                                right: 16,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (showBack) ...<Widget>[
                                    _HeaderIconButton(
                                      tooltip: 'Back',
                                      icon: 'back',
                                      active: false,
                                      round: true,
                                      palette: p,
                                      onTap: () {
                                        if (store.activeSavedSublistPeerId !=
                                            0) {
                                          store.clearSavedSublistFilter();
                                          store.openSavedMessages();
                                        } else {
                                          store.navigateBack();
                                        }
                                      },
                                    ),
                                    const SizedBox(width: 2),
                                  ],
                                  Flexible(
                                    child: _buildPeerIdentity(
                                      context,
                                      info: info,
                                      avatarSize: 30,
                                      compact: true,
                                      onTapAvatar: () => _onHeaderIdentityTap(
                                        context,
                                        info.peerId,
                                      ),
                                      onTapTitle: () => _onHeaderIdentityTap(
                                        context,
                                        info.peerId,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  GlassSurface(
                    palette: p,
                    baseColor: p.headerBg,
                    surfaceStyle: config.glassSurfaceStyle,
                    outlineStyle: GlassOutlineStyle.hidden,
                    shadows: const <BoxShadow>[],
                    borderRadius: BorderRadius.circular(22),
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    skipBackdropBlur: true,
                    child: _buildActionIcons(roundButtons: true),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: ExteraMotion.duration(
                context,
                ExteraSprings.smoothDuration,
              ),
              curve: ExteraSprings.smooth,
              alignment: Alignment.topCenter,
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
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, -0.15),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: pinnedMessage != null
                    ? Padding(
                        key: const ValueKey<String>('pinned_m3'),
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                        child: _PinnedMessageBar(
                          store: store,
                          palette: p,
                          config: config,
                          message: pinnedMessage!,
                          activeIndex: pinnedIndex,
                          totalCount: pinnedTotal,
                          thumbBytes: pinnedThumb,
                          floating: true,
                          borderless: true,
                          skipBackdropBlur: true,
                          onTap: onTapPinned,
                          onOpenSheet: onOpenPinnedSheet,
                        ),
                      )
                    : const SizedBox(
                        key: ValueKey<String>('pinned_m3_empty'),
                        width: double.infinity,
                        height: 0,
                      ),
              ),
            ),
            if (translationBar != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: translationBar!,
              ),
            if (store.inChatSearchOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: _InChatSearchBar(
                  palette: p,
                  config: config,
                  controller: searchController,
                  focusNode: searchFocus,
                  matchCount: matchCount,
                  serverOnlyCount: serverOnlyCount,
                  activeMatchIndex: activeMatchIndex,
                  jumpListOpen: jumpListOpen,
                  floating: true,
                  borderless: true,
                  skipBackdropBlur: true,
                  onToggleJumpList: onToggleJumpList,
                  onChanged: onSearchChanged,
                  onClear: onClearSearch,
                  onPrevious: onSearchPrevious,
                  onNext: onSearchNext,
                  onClose: store.toggleInChatSearch,
                  fromName: searchFromName,
                  dateLabel: searchDateLabel,
                  onPickSender: onPickSearchSender,
                  onClearSender: onClearSearchSender,
                  onPickDate: onPickSearchDate,
                  onClearDate: onClearSearchDate,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildClassicBarHeader(BuildContext context) {
    final p = palette;
    final info = peerInfo;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final showBack =
        store.activeTopicRootId != 0 || store.activeSavedSublistPeerId != 0;

    final rowContent = WindowDragArea(
      bridge: store.bridge,
      child: Padding(
        padding: EdgeInsets.only(
          left: showBack ? 8 : 17,
          right: 12,
        ),
        child: Row(
          children: <Widget>[
            if (showBack) ...<Widget>[
              _HeaderIconButton(
                tooltip: 'Back',
                icon: 'back',
                active: false,
                round: false,
                palette: p,
                onTap: () {
                  if (store.activeSavedSublistPeerId != 0) {
                    store.clearSavedSublistFilter();
                    store.openSavedMessages();
                  } else {
                    store.navigateBack();
                  }
                },
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: info == null
                  ? const SizedBox.expand()
                  : Row(
                      children: <Widget>[
                        if (config.showChatHeaderAvatar &&
                            !(info.isForum &&
                                store.activeTopicRootId > 0)) ...<Widget>[
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _onHeaderIdentityTap(
                                context,
                                info.peerId,
                              ),
                              child: _buildHeaderAvatar(info, 36),
                            ),
                          ),
                          const SizedBox(width: 11),
                        ],
                        Expanded(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _onHeaderIdentityTap(
                                context,
                                info.peerId,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: config.centerTitle
                                    ? CrossAxisAlignment.center
                                    : CrossAxisAlignment.start,
                                children: <Widget>[
                                  _buildHeaderTitleRow(
                                    context,
                                    info,
                                    TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                    isMuted,
                                    centerRow: config.centerTitle,
                                  ),
                                  ValueListenableBuilder<String>(
                                    valueListenable:
                                        store.typingNotifier(info.peerId),
                                    builder: (context, _, __) {
                                      return ValueListenableBuilder<
                                          ({bool isOnline, String onlineText})>(
                                        valueListenable:
                                            store.onlineNotifier(info.peerId),
                                        builder: (context, _, __) {
                                          final sub = _resolveSubtitle(info);
                                          if (sub.text.isEmpty) {
                                            return const SizedBox.shrink();
                                          }
                                          return Padding(
                                            padding:
                                                const EdgeInsets.only(top: 1),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                if (sub.isTyping) ...<Widget>[
                                                  ExteraTypingDots(
                                                    color: p.accent,
                                                    size: 3.6,
                                                    spacing: 2.2,
                                                  ),
                                                  const SizedBox(width: 5),
                                                ],
                                                Flexible(
                                                  child: Text(
                                                    sub.text,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: sub.isAccent
                                                          ? p.accent
                                                          : p.textSecondary,
                                                      fontSize: 12,
                                                      fontFamily: fontFamily,
                                                      fontFamilyFallback:
                                                          ExteraTypography
                                                              .fallbackChain,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            _buildActionIcons(roundButtons: false),
          ],
        ),
      ),
    );

    final isSolid = config.headerBlurStyle == HeaderBlurStyle.solid ||
        config.glassSurfaceStyle == GlassSurfaceStyle.solid;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        isSolid
            ? Container(
                height: ExteraTokens.topBarHeight,
                decoration: BoxDecoration(
                  color: p.headerBg,
                  border: config.dividerStyle == DividerStyle.line
                      ? Border(
                          bottom: BorderSide(color: p.divider, width: 1.0),
                        )
                      : null,
                ),
                child: rowContent,
              )
            : ProgressiveBlurBar(
                palette: p,
                height: ExteraTokens.topBarHeight,
                style: config.headerBlurStyle,
                outlineStyle: GlassOutlineStyle.hidden,
                dividerStyle: config.dividerStyle,
                child: rowContent,
              ),
        AnimatedSize(
          duration: ExteraMotion.duration(
            context,
            ExteraSprings.smoothDuration,
          ),
          curve: ExteraSprings.smooth,
          alignment: Alignment.topCenter,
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
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -0.15),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: pinnedMessage != null
                ? _PinnedMessageBar(
                    key: const ValueKey<String>('pinned_classic'),
                    store: store,
                    palette: p,
                    config: config,
                    message: pinnedMessage!,
                    activeIndex: pinnedIndex,
                    totalCount: pinnedTotal,
                    thumbBytes: pinnedThumb,
                    floating: false,
                    borderless: false,
                    onTap: onTapPinned,
                    onOpenSheet: onOpenPinnedSheet,
                  )
                : const SizedBox(
                    key: ValueKey<String>('pinned_classic_empty'),
                    width: double.infinity,
                    height: 0,
                  ),
          ),
        ),
        if (translationBar != null) translationBar!,
        if (store.inChatSearchOpen)
          _InChatSearchBar(
            palette: p,
            config: config,
            controller: searchController,
            focusNode: searchFocus,
            matchCount: matchCount,
            serverOnlyCount: serverOnlyCount,
            activeMatchIndex: activeMatchIndex,
            jumpListOpen: jumpListOpen,
            floating: false,
            borderless: false,
            onToggleJumpList: onToggleJumpList,
            onChanged: onSearchChanged,
            onClear: onClearSearch,
            onPrevious: onSearchPrevious,
            onNext: onSearchNext,
            onClose: store.toggleInChatSearch,
            fromName: searchFromName,
            dateLabel: searchDateLabel,
            onPickSender: onPickSearchSender,
            onClearSender: onClearSearchSender,
            onPickDate: onPickSearchDate,
            onClearDate: onClearSearchDate,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    switch (config.chatHeaderStyle) {
      case ChatHeaderStyle.floatingPills:
        return _buildFloatingPillsHeader(context);
      case ChatHeaderStyle.m3Minimal:
        return _buildM3MinimalHeader(context);
      case ChatHeaderStyle.classicBar:
        return _buildClassicBarHeader(context);
    }
  }
}

class _ReactivePinnedThumb extends StatelessWidget {
  const _ReactivePinnedThumb({
    required this.store,
    required this.message,
    required this.fallbackBytes,
  });

  final ChatStore store;
  final ChatMessage message;
  final Uint8List? fallbackBytes;

  @override
  Widget build(BuildContext context) {
    final isPhoto = message.mediaType == 'photo';
    final hasThumbMedia = isPhoto ||
        message.mediaType == 'video' ||
        message.mediaType == 'gif' ||
        message.mediaType == 'video_note';
    if (!hasThumbMedia) {
      if (fallbackBytes == null) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(right: 9),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.memory(
            fallbackBytes!,
            width: 26,
            height: 26,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
        ),
      );
    }
    final listenable = isPhoto
        ? store.photoNotifier(message.peerId, message.msgId)
        : store.docThumbNotifier(message.peerId, message.msgId);
    return ValueListenableBuilder<int>(
      valueListenable: listenable,
      builder: (context, _, __) {
        final resolved = (isPhoto
                ? store.photoFor(message.peerId, message.msgId)
                : store.docThumbFor(message.peerId, message.msgId)) ??
            fallbackBytes;
        if (resolved == null) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(right: 9),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.memory(
              resolved,
              width: 26,
              height: 26,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          ),
        );
      },
    );
  }
}

class _PinnedMessageBar extends StatefulWidget {
  const _PinnedMessageBar({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.message,
    required this.activeIndex,
    required this.totalCount,
    required this.thumbBytes,
    required this.floating,
    required this.borderless,
    required this.onTap,
    required this.onOpenSheet,
    this.skipBackdropBlur = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatMessage message;
  final int activeIndex;
  final int totalCount;
  final Uint8List? thumbBytes;
  final bool floating;
  final bool borderless;
  final VoidCallback onTap;
  final VoidCallback onOpenSheet;
  final bool skipBackdropBlur;

  @override
  State<_PinnedMessageBar> createState() => _PinnedMessageBarState();
}

class _PinnedMessageBarState extends State<_PinnedMessageBar> {
  bool _hovered = false;

  String _resolveSnippet(ChatMessage msg) {
    final trimmed = msg.text.replaceAll('\n', ' ').trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    if (msg.mediaLabel.isNotEmpty) {
      return msg.mediaLabel;
    }
    return switch (msg.mediaType) {
      'photo' => 'Photo',
      'video' => 'Video',
      'gif' => 'GIF',
      'voice' => 'Voice message',
      'audio' => 'Audio',
      'document' => msg.fileName.isNotEmpty ? msg.fileName : 'File',
      'sticker' ||
      'sticker_webp' ||
      'sticker_tgs' ||
      'sticker_webm' =>
        'Sticker',
      _ => 'Message',
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final snippet = _resolveSnippet(widget.message);
    final barCount = widget.totalCount.clamp(1, 4);
    final activeBar = widget.activeIndex % barCount;
    final title = widget.totalCount > 1
        ? 'Pinned Message #${widget.activeIndex + 1}'
        : 'Pinned Message';

    final content = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 3,
              height: 24,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  for (var i = 0; i < barCount; i++)
                    Expanded(
                      child: Container(
                        width: 2.5,
                        margin: EdgeInsets.only(top: i == 0 ? 0 : 2),
                        decoration: BoxDecoration(
                          color: i == activeBar
                              ? p.accent
                              : p.textMuted.withValues(alpha: 0.36),
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 9),
            _ReactivePinnedThumb(
              store: widget.store,
              message: widget.message,
              fallbackBytes: widget.thumbBytes,
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.12,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  Builder(
                    builder: (context) {
                      final rawSingle = widget.message.text.replaceAll('\n', ' ');
                      final trimmedLeft = rawSingle.trimLeft();
                      final leadingTrim = rawSingle.length - trimmedLeft.length;
                      final snippetEntities = widget.message.text
                              .replaceAll('\n', ' ')
                              .trim()
                              .isNotEmpty
                          ? widget.message.entities
                              .map(
                                (e) => MessageEntity(
                                  type: e.type,
                                  offset: e.offset - leadingTrim,
                                  length: e.length,
                                  data: e.data,
                                ),
                              )
                              .where((e) => e.offset >= 0 && e.length > 0)
                              .toList(growable: false)
                          : const <MessageEntity>[];
                      final snippetStyle = TextStyle(
                        color: _hovered ? p.textPrimary : p.textSecondary,
                        fontSize: 11.5,
                        height: 1.15,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      );
                      return Text.rich(
                        TextSpan(
                          children: buildRichPreviewSpans(
                            store: widget.store,
                            text: snippet,
                            entities: snippetEntities,
                            style: snippetStyle,
                            animate: widget.store.coreSettings
                                .isAnimationEnabled(PowerSavingBits.emojiChat),
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            _HeaderIconButton(
              tooltip: 'Pinned messages (${widget.totalCount})',
              icon: 'pinned_list',
              active: false,
              round: widget.floating,
              palette: p,
              onTap: widget.onOpenSheet,
            ),
          ],
        ),
      ),
    );

    if (widget.floating) {
      final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
          ? GlassSurfaceStyle.frosted
          : config.glassSurfaceStyle;
      return GlassSurface(
        palette: p,
        baseColor: p.headerBg,
        surfaceStyle: surfaceStyle,
        outlineStyle: widget.borderless
            ? GlassOutlineStyle.hidden
            : config.glassOutlineStyle,
        shadows: widget.borderless
            ? const <BoxShadow>[]
            : <BoxShadow>[
                BoxShadow(
                  color: p.isDark
                      ? const Color(0x24000000)
                      : const Color(0x12000000),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
        borderRadius: BorderRadius.circular(16),
        height: 38,
        padding: const EdgeInsets.only(left: 12, right: 4),
        skipBackdropBlur: widget.skipBackdropBlur,
        child: content,
      );
    }

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: p.headerBg,
        border: config.dividerStyle == DividerStyle.line
            ? Border(bottom: BorderSide(color: p.divider, width: 1.0))
            : null,
      ),
      padding: const EdgeInsets.only(left: 14, right: 8),
      child: content,
    );
  }
}

class _InChatSearchBar extends StatelessWidget {
  const _InChatSearchBar({
    required this.palette,
    required this.config,
    required this.controller,
    required this.focusNode,
    required this.matchCount,
    required this.serverOnlyCount,
    required this.activeMatchIndex,
    required this.jumpListOpen,
    required this.floating,
    required this.borderless,
    required this.onToggleJumpList,
    required this.onChanged,
    required this.onClear,
    required this.onPrevious,
    required this.onNext,
    required this.onClose,
    this.fromName = '',
    this.dateLabel = '',
    this.onPickSender,
    this.onClearSender,
    this.onPickDate,
    this.onClearDate,
    this.skipBackdropBlur = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final TextEditingController controller;
  final FocusNode focusNode;
  final int matchCount;
  final int serverOnlyCount;
  final int activeMatchIndex;
  final bool jumpListOpen;
  final bool floating;
  final bool borderless;
  final VoidCallback onToggleJumpList;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onClose;
  final String fromName;
  final String dateLabel;
  final VoidCallback? onPickSender;
  final VoidCallback? onClearSender;
  final VoidCallback? onPickDate;
  final VoidCallback? onClearDate;
  final bool skipBackdropBlur;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final row = ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final hasQuery = value.text.trim().isNotEmpty ||
            fromName.isNotEmpty ||
            dateLabel.isNotEmpty;
        final countLabel = matchCount > 0
            ? '$activeMatchIndex / $matchCount'
            : '0 / 0';
        return Row(
          children: <Widget>[
            SolarIcon('search', size: 16, color: p.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Focus(
                onKeyEvent: (_, event) {
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.escape) {
                    onClose();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  onSubmitted: (_) => onPrevious(),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                  cursorColor: p.accent,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'Search in chat',
                    hintStyle: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.5,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ),
            ),
            if (onPickSender != null) ...<Widget>[
              const SizedBox(width: 6),
              _SearchFilterChip(
                palette: p,
                fontFamily: fontFamily,
                icon: 'profile',
                label: fromName.isNotEmpty ? fromName : 'From',
                active: fromName.isNotEmpty,
                onTap: onPickSender!,
                onClear: fromName.isNotEmpty ? onClearSender : null,
              ),
            ],
            if (onPickDate != null) ...<Widget>[
              const SizedBox(width: 5),
              _SearchFilterChip(
                palette: p,
                fontFamily: fontFamily,
                icon: 'history',
                label: dateLabel.isNotEmpty ? dateLabel : 'Date',
                active: dateLabel.isNotEmpty,
                onTap: onPickDate!,
                onClear: dateLabel.isNotEmpty ? onClearDate : null,
              ),
            ],
            const SizedBox(width: 4),
            if (hasQuery) ...<Widget>[
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Tooltip(
                  message: 'Clear search',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onClear,
                    child: Container(
                      width: 24,
                      height: 24,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: p.hoverRow,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'clear',
                        size: 13,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              MouseRegion(
                cursor: matchCount > 0
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: matchCount > 0 ? onToggleJumpList : null,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: jumpListOpen
                          ? p.accentSoft
                          : (serverOnlyCount > 0
                              ? p.accentSoft.withValues(alpha: 0.6)
                              : Colors.transparent),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          countLabel,
                          style: TextStyle(
                            color: matchCount > 0
                                ? p.textPrimary
                                : p.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (serverOnlyCount > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Text(
                            '+$serverOnlyCount server',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            _SearchStepButton(
              tooltip: 'Older match',
              palette: p,
              enabled: matchCount > 0,
              rotateUp: true,
              onTap: onPrevious,
            ),
            _SearchStepButton(
              tooltip: 'Newer match',
              palette: p,
              enabled: matchCount > 0,
              rotateUp: false,
              onTap: onNext,
            ),
            const SizedBox(width: 2),
            _HeaderIconButton(
              tooltip: 'Close search',
              icon: 'close',
              active: false,
              round: floating,
              palette: p,
              onTap: onClose,
            ),
          ],
        );
      },
    );

    if (floating) {
      return GlassSurface(
        palette: p,
        baseColor: p.headerBg,
        surfaceStyle: config.glassSurfaceStyle,
        outlineStyle:
            borderless ? GlassOutlineStyle.hidden : config.glassOutlineStyle,
        shadows: borderless ? const <BoxShadow>[] : null,
        borderRadius: BorderRadius.circular(21),
        height: 42,
        padding: const EdgeInsets.only(left: 14, right: 6),
        skipBackdropBlur: skipBackdropBlur,
        child: row,
      );
    }

    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: p.headerBg,
        border: config.dividerStyle == DividerStyle.line
            ? Border(bottom: BorderSide(color: p.divider, width: 1.0))
            : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: row,
    );
  }
}

class _SearchStepButton extends StatefulWidget {
  const _SearchStepButton({
    required this.tooltip,
    required this.palette,
    required this.enabled,
    required this.rotateUp,
    required this.onTap,
  });

  final String tooltip;
  final ExteraPalette palette;
  final bool enabled;
  final bool rotateUp;
  final VoidCallback onTap;

  @override
  State<_SearchStepButton> createState() => _SearchStepButtonState();
}

class _SearchStepButtonState extends State<_SearchStepButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final iconWidget = SolarIcon(
      'arrow_down',
      size: 16,
      color: widget.enabled
          ? (_hovered ? p.textPrimary : p.textSecondary)
          : p.textMuted.withValues(alpha: 0.45),
    );

    return MouseRegion(
      cursor:
          widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color:
                  widget.enabled && _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: widget.rotateUp
                ? Transform.rotate(angle: math.pi, child: iconWidget)
                : iconWidget,
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.round,
    required this.palette,
    required this.onTap,
  });

  final String tooltip;
  final String icon;
  final bool active;
  final bool round;
  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: widget.active
                  ? p.accentSoft
                  : (_hovered ? p.hoverRow : Colors.transparent),
              borderRadius: BorderRadius.circular(widget.round ? 17 : 10),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 19,
              color: widget.active
                  ? p.accent
                  : (_hovered
                      ? p.textPrimary
                      : Color.lerp(p.textPrimary, p.textSecondary, 0.32)!),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScrollToBottomButton extends StatefulWidget {
  const _ScrollToBottomButton({
    required this.palette,
    required this.config,
    required this.unreadCount,
    required this.isMuted,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final int unreadCount;
  final bool isMuted;
  final VoidCallback onTap;

  @override
  State<_ScrollToBottomButton> createState() => _ScrollToBottomButtonState();
}

class _ScrollToBottomButtonState extends State<_ScrollToBottomButton> {
  bool _hovered = false;

  String _formatUnread(int count) {
    if (widget.config.disableNumberRounding) {
      return formatGroupedInt(count);
    }
    if (count > 9999) {
      if (count >= 1000000) {
        final m = (count / 1000000.0).toStringAsFixed(1);
        return '${m.endsWith('.0') ? m.substring(0, m.length - 2) : m}M';
      }
      final k = (count / 1000.0).toStringAsFixed(1);
      return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k}K';
    }
    return '$count';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final radius = widget.config.squareFab ? 16.0 : 28.0;
    final baseColor = _hovered
        ? Color.lerp(p.elevatedBg, p.textPrimary, 0.08)!
        : p.elevatedBg;
    final badgeColor = widget.isMuted
        ? (p.isDark ? const Color(0xFF4F5A66) : const Color(0xFF9EA7B3))
        : p.accent;

    return Tooltip(
      message: 'Scroll to bottom',
      child: ExteraSpringTap(
        pressScale: 0.93,
        onTap: widget.onTap,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.06 : 1.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 140),
          ),
          curve: ExteraSprings.snappy,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: <Widget>[
              GlassSurface(
                palette: p,
                baseColor: baseColor,
                surfaceStyle: widget.config.glassSurfaceStyle,
                outlineStyle: widget.config.glassOutlineStyle,
                borderRadius: BorderRadius.circular(radius),
                width: 44,
                height: 44,
                child: Center(
                  child: SolarIcon(
                    'arrow_down',
                    size: 20,
                    color: p.textPrimary,
                  ),
                ),
              ),
              if (widget.unreadCount > 0)
                Positioned(
                  top: -11,
                  child: ExteraBouncePop(
                    triggerKey: widget.unreadCount,
                    child: Container(
                      height: 21,
                      constraints: const BoxConstraints(minWidth: 22),
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x36000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _formatUnread(widget.unreadCount),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilteredMessagesPillOverlay extends StatelessWidget {
  const _FilteredMessagesPillOverlay({
    required this.hiddenCount,
    required this.showingFiltered,
    required this.palette,
    required this.config,
    required this.topOffset,
    required this.onToggle,
  });

  final int hiddenCount;
  final bool showingFiltered;
  final ExteraPalette palette;
  final ExteraConfig config;
  final double topOffset;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    return Positioned(
      top: topOffset,
      left: 24,
      right: 24,
      child: SelectionContainer.disabled(
        child: Center(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggle,
              child: GlassSurface(
                palette: p,
                baseColor: p.elevatedBg,
                surfaceStyle: config.glassSurfaceStyle,
                outlineStyle: config.glassOutlineStyle,
                borderRadius: BorderRadius.circular(999),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SolarIcon(
                      showingFiltered ? 'eye_off' : 'filter',
                      size: 13,
                      color: p.accent,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '$hiddenCount hidden by filter • ${showingFiltered ? 'Hide' : 'Show'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.0,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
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

class _ToastPillOverlay extends StatelessWidget {
  const _ToastPillOverlay({
    required this.message,
    required this.palette,
    required this.config,
    required this.topOffset,
  });

  final String? message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final double topOffset;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 220,
      standardMs: 150,
    );

    return Positioned(
      top: topOffset,
      left: 24,
      right: 24,
      child: IgnorePointer(
        child: SelectionContainer.disabled(
          child: Center(
            child: AnimatedSwitcher(
              duration: duration,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) {
                return FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.94, end: 1.0)
                        .animate(animation),
                    child: child,
                  ),
                );
              },
              child: message == null
                  ? const SizedBox.shrink()
                  : GlassSurface(
                      key: ValueKey<String>(message!),
                      palette: p,
                      baseColor: p.elevatedBg,
                      surfaceStyle: config.glassSurfaceStyle,
                      outlineStyle: config.glassOutlineStyle,
                      borderRadius: BorderRadius.circular(20),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SolarIcon('info', size: 15, color: p.accent),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              message!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 12.5,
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
    );
  }
}

class _SearchJumpListOverlay extends StatelessWidget {
  const _SearchJumpListOverlay({
    required this.palette,
    required this.config,
    required this.matches,
    required this.activeIndex,
    required this.serverOnlyCount,
    required this.onSelect,
    required this.onClose,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final List<_SearchMatchEntry> matches;
  final int activeIndex;
  final int serverOnlyCount;
  final ValueChanged<int> onSelect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final headerText = serverOnlyCount > 0
        ? '${matches.length} matches ($serverOnlyCount server)'
        : '${matches.length} matches';

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360, maxHeight: 320),
      child: GlassSurface(
        palette: p,
        baseColor: p.elevatedBg,
        surfaceStyle: config.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : config.glassSurfaceStyle,
        outlineStyle: config.glassOutlineStyle,
        borderRadius: BorderRadius.circular(18),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 8, 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      headerText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  _HeaderIconButton(
                    tooltip: 'Close list',
                    icon: 'close',
                    active: false,
                    round: true,
                    palette: p,
                    onTap: onClose,
                  ),
                ],
              ),
            ),
            Container(
              height: 1.0,
              color: p.divider.withValues(alpha: p.isDark ? 0.35 : 0.7),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  return _SearchJumpRow(
                    palette: p,
                    config: config,
                    entry: matches[index],
                    selected: index == activeIndex,
                    onTap: () => onSelect(index),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchJumpRow extends StatefulWidget {
  const _SearchJumpRow({
    required this.palette,
    required this.config,
    required this.entry,
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final _SearchMatchEntry entry;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SearchJumpRow> createState() => _SearchJumpRowState();
}

class _SearchJumpRowState extends State<_SearchJumpRow> {
  bool _hovered = false;

  String _formatDate(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return '$hh:$mm';
    }
    return '${dt.day}/${dt.month} $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final msg = widget.entry.message;
    final isServerOnly = widget.entry.localIndex == null;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final sender = msg.fromName.isNotEmpty
        ? msg.fromName
        : (msg.isOut ? 'You' : 'Message');
    final snippet = msg.text.isNotEmpty
        ? msg.text.replaceAll('\n', ' ')
        : (msg.mediaLabel.isNotEmpty ? msg.mediaLabel : msg.mediaType);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accentSoft
                : (_hovered ? p.hoverRow : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      sender,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.selected ? p.accent : p.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  if (isServerOnly) ...<Widget>[
                    const SizedBox(width: 6),
                    Text(
                      'Load',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  Text(
                    _formatDate(msg.date),
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 11,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
              if (snippet.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  snippet,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AlbumBubble extends StatelessWidget {
  const _AlbumBubble({
    required this.album,
    required this.isFirstInGroup,
    required this.isLastInGroup,
    required this.isGroup,
    this.isChannel = false,
    required this.palette,
    required this.store,
    required this.searchHighlight,
    required this.selectionMode,
    required this.selectedMsgIds,
    required this.onToggleSelectItem,
    required this.onReply,
    required this.onOpenTile,
    this.onJumpToReply,
    this.onSwitchInline,
  });

  final List<ChatMessage> album;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool isGroup;
  final bool isChannel;
  final ExteraPalette palette;
  final ChatStore store;
  final String searchHighlight;
  final bool selectionMode;
  final Set<int> selectedMsgIds;
  final ValueChanged<int> onToggleSelectItem;
  final ValueChanged<ChatMessage> onReply;
  final ValueChanged<ChatMessage> onOpenTile;
  final ValueChanged<int>? onJumpToReply;
  final ValueChanged<String>? onSwitchInline;

  static const double _kAlbumMaxWidth = 344.0;
  static const double _kAlbumGutter = 2.0;

  double _aspectRatio(ChatMessage m) {
    if (m.mediaWidth > 0 && m.mediaHeight > 0) {
      return (m.mediaWidth / m.mediaHeight).clamp(0.45, 2.2);
    }
    return 1.15;
  }

  int _flexFor(ChatMessage m) => (_aspectRatio(m) * 100).round().clamp(45, 220);

  BorderRadius _bubbleCornerRadius(
    ExteraConfig config,
    bool isOut,
    bool hasTail,
  ) {
    final outerValue = config.bubbleRadius;
    final joinedValue = math.min(5.0, outerValue);
    final outer = Radius.circular(outerValue);
    final joined = Radius.circular(joinedValue);
    final senderBottom = hasTail
        ? Radius.zero
        : (isLastInGroup ? outer : joined);
    if (isOut) {
      return BorderRadius.only(
        topLeft: outer,
        bottomLeft: outer,
        topRight: isFirstInGroup ? outer : joined,
        bottomRight: senderBottom,
      );
    }
    return BorderRadius.only(
      topRight: outer,
      bottomRight: outer,
      topLeft: isFirstInGroup ? outer : joined,
      bottomLeft: senderBottom,
    );
  }

  BorderRadius _mediaOuterRadius(
    BorderRadius bubbleRadius, {
    required bool hasHeaderAbove,
    required bool hasFooterBelow,
  }) {
    return BorderRadius.only(
      topLeft: hasHeaderAbove ? Radius.zero : bubbleRadius.topLeft,
      topRight: hasHeaderAbove ? Radius.zero : bubbleRadius.topRight,
      bottomLeft: hasFooterBelow ? Radius.zero : bubbleRadius.bottomLeft,
      bottomRight: hasFooterBelow ? Radius.zero : bubbleRadius.bottomRight,
    );
  }

  String _initialsFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return '?';
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    final first = String.fromCharCode(parts.first.runes.first);
    if (parts.length >= 2 && parts[1].isNotEmpty) {
      final second = String.fromCharCode(parts[1].runes.first);
      return '$first$second'.toUpperCase();
    }
    return first.toUpperCase();
  }

  String _formatTime(int unixSec, bool withSeconds) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (!withSeconds) {
      return '$hh:$mm';
    }
    final ss = dt.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  List<List<ChatMessage>> _partitionMosaicRows() {
    final n = album.length;
    if (n <= 2) {
      final r0 = _aspectRatio(album[0]);
      final r1 = n == 2 ? _aspectRatio(album[1]) : 1.0;
      if (n == 2 && r0 >= 1.25 && r1 >= 1.25) {
        return <List<ChatMessage>>[
          <ChatMessage>[album[0]],
          <ChatMessage>[album[1]],
        ];
      }
      return <List<ChatMessage>>[album];
    }
    if (n == 3) {
      return <List<ChatMessage>>[
        <ChatMessage>[album[0]],
        <ChatMessage>[album[1], album[2]],
      ];
    }
    if (n == 4) {
      if (_aspectRatio(album[0]) >= 1.45) {
        return <List<ChatMessage>>[
          <ChatMessage>[album[0]],
          <ChatMessage>[album[1], album[2], album[3]],
        ];
      }
      return <List<ChatMessage>>[
        <ChatMessage>[album[0], album[1]],
        <ChatMessage>[album[2], album[3]],
      ];
    }
    final rows = <List<ChatMessage>>[];
    var i = 0;
    if (_aspectRatio(album[0]) >= 1.45) {
      rows.add(<ChatMessage>[album[0]]);
      i = 1;
    }
    while (i < n) {
      final rem = n - i;
      if (rem == 3 || rem == 5 || rem >= 6) {
        rows.add(<ChatMessage>[album[i], album[i + 1], album[i + 2]]);
        i += 3;
      } else if (rem >= 2) {
        rows.add(<ChatMessage>[album[i], album[i + 1]]);
        i += 2;
      } else {
        rows.add(<ChatMessage>[album[i]]);
        i += 1;
      }
    }
    return rows;
  }

  double _rowHeightFor(List<ChatMessage> row, int totalRows) {
    final sumRatio = row.fold<double>(0.0, (s, m) => s + _aspectRatio(m));
    final natural = (_kAlbumMaxWidth - (_kAlbumGutter * (row.length - 1))) /
        math.max(0.5, sumRatio);
    if (totalRows == 1) {
      return natural.clamp(144.0, 260.0);
    }
    if (row.length == 1) {
      return natural.clamp(130.0, 210.0);
    }
    if (row.length == 2) {
      return natural.clamp(112.0, 178.0);
    }
    return natural.clamp(92.0, 142.0);
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final config = store.config;
    final first = album.first;
    final last = album.last;
    final isOut = first.isOut;
    final textColor = isOut ? p.outText : p.textPrimary;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final captionMessages = album
        .where((m) => m.text.isNotEmpty)
        .toList(growable: false);
    final hasCaption = captionMessages.isNotEmpty;
    ChatMessage? fwdMsg;
    ChatMessage? replyMsg;
    ChatMessage? buttonsMsg;
    ChatMessage? commentMsg;
    ChatMessage? deletedMsg;
    ChatMessage? metaCandidate;
    for (final m in album) {
      if (fwdMsg == null && m.fwdFromName.isNotEmpty) {
        fwdMsg = m;
      }
      if (replyMsg == null && m.replyToMsgId > 0) {
        replyMsg = m;
      }
      if (buttonsMsg == null && m.inlineButtons.isNotEmpty) {
        buttonsMsg = m;
      }
      if (commentMsg == null && m.hasComments && store.activeTopicRootId == 0) {
        commentMsg = m;
      }
      if (deletedMsg == null && m.isDeletedLocally) {
        deletedMsg = m;
      }
      if (metaCandidate == null &&
          (m.viewsCount > 0 ||
              m.editHistoryCount > 0 ||
              m.postAuthor.isNotEmpty)) {
        metaCandidate = m;
      }
    }
    final metaMsg = deletedMsg ?? metaCandidate ?? last;
    final reactionSource = album.firstWhere(
      (m) =>
          m.reactions.isNotEmpty ||
          m.paidReactionsCount > 0 ||
          m.myPaidReactions > 0,
      orElse: () => last,
    );
    final hasReactions = reactionSource.reactions.isNotEmpty;
    final hasPaidReactions = reactionSource.paidReactionsCount > 0 ||
        reactionSource.myPaidReactions > 0 ||
        reactionSource.topPaidReactors.isNotEmpty;
    final hasAnyReactions = hasReactions || hasPaidReactions;

    final showSenderName = isGroup &&
        !isChannel &&
        !isOut &&
        isFirstInGroup &&
        first.fromName.isNotEmpty;
    final hasHeaderAbove =
        showSenderName || fwdMsg != null || replyMsg != null;
    final hasFooterBelow = hasCaption || hasAnyReactions || commentMsg != null;
    final tailsEnabled = !config.removeMessageTail;
    final hasTail = tailsEnabled && isLastInGroup && hasFooterBelow;
    final bubbleRadius = _bubbleCornerRadius(config, isOut, hasTail);
    final mediaRadius = _mediaOuterRadius(
      bubbleRadius,
      hasHeaderAbove: hasHeaderAbove,
      hasFooterBelow: hasFooterBelow,
    );
    final timeStr = _formatTime(metaMsg.date, config.formatTimeWithSeconds);

    Widget buildTile(ChatMessage item, {required bool showOverlayTime}) {
      return _AlbumPhotoTile(
        message: item,
        palette: p,
        config: config,
        store: store,
        textColor: textColor,
        showOverlayTime: showOverlayTime,
        timeText: timeStr,
        isOut: isOut,
        isEdited: metaMsg.editDate > 0,
        isRead: metaMsg.isRead,
        viewsCount: metaMsg.viewsCount,
        isDeleted: metaMsg.isDeletedLocally,
        disableNumberRounding: config.disableNumberRounding,
        replaceEditedWithIcon: config.replaceEditedWithIcon,
        fontFamily: fontFamily,
        selectionMode: selectionMode,
        selected: selectedMsgIds.contains(item.msgId),
        onTap: selectionMode
            ? () => onToggleSelectItem(item.msgId)
            : () => onOpenTile(item),
        onReply: () => onReply(item),
      );
    }

    final Widget collageBody;
    if (album.length == 3 && _aspectRatio(album[0]) < 0.95) {
      final heroFlex = _flexFor(album[0]).clamp(55, 130);
      collageBody = SizedBox(
        height: 248.0,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              flex: heroFlex,
              child: buildTile(album[0], showOverlayTime: false),
            ),
            const SizedBox(width: _kAlbumGutter),
            Expanded(
              flex: 100,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: buildTile(album[1], showOverlayTime: false),
                  ),
                  const SizedBox(height: _kAlbumGutter),
                  Expanded(
                    child: buildTile(
                      album[2],
                      showOverlayTime: !hasFooterBelow,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      final rows = _partitionMosaicRows();
      collageBody = Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var r = 0; r < rows.length; r++) ...<Widget>[
            if (r > 0) const SizedBox(height: _kAlbumGutter),
            SizedBox(
              height: _rowHeightFor(rows[r], rows.length),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var c = 0; c < rows[r].length; c++) ...<Widget>[
                    if (c > 0) const SizedBox(width: _kAlbumGutter),
                    Expanded(
                      flex: _flexFor(rows[r][c]),
                      child: buildTile(
                        rows[r][c],
                        showOverlayTime: !hasFooterBelow &&
                            r == rows.length - 1 &&
                            c == rows[r].length - 1,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    }

    final mosaic = ClipRRect(
      borderRadius: mediaRadius,
      child: collageBody,
    );

    final showBubbleBox = hasHeaderAbove || hasFooterBelow;
    final lightIncomingBorder = !isOut && !p.isDark && showBubbleBox;
    final bubbleContent = Container(
      constraints: const BoxConstraints(maxWidth: _kAlbumMaxWidth),
      decoration: showBubbleBox
          ? BoxDecoration(
              color: isOut && p.outBubbleGradientTop != null
                  ? null
                  : (isOut ? p.outBubble : p.inBubble),
              gradient: isOut && p.outBubbleGradientTop != null
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[p.outBubbleGradientTop!, p.outBubble],
                    )
                  : null,
              borderRadius: bubbleRadius,
              border: lightIncomingBorder
                  ? Border.all(color: p.divider, width: 0.75)
                  : null,
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (hasHeaderAbove)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (showSenderName)
                    SelectionContainer.disabled(
                      child: Padding(
                        padding: EdgeInsets.only(
                          bottom: (fwdMsg != null || replyMsg != null) ? 4 : 0,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            Flexible(
                              child: MouseRegion(
                                cursor: first.fromId != 0
                                    ? SystemMouseCursors.click
                                    : MouseCursor.defer,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: first.fromId != 0
                                      ? () => showPeerProfileModal(
                                            context,
                                            store,
                                            peerId: first.fromId,
                                          )
                                      : null,
                                  child: Text.rich(
                                    TextSpan(
                                      children: buildAppleEmojiSpans(
                                        first.fromName,
                                        style: TextStyle(
                                          color: ExteraTokens.peerColor(
                                            first.fromColorIndex,
                                          ),
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                            Builder(
                              builder: (_) {
                                final senderColor = ExteraTokens.peerColor(
                                  first.fromColorIndex,
                                );
                                final cached = first.fromId != 0
                                    ? store.profileFor(first.fromId)
                                    : null;
                                final statusDocId =
                                    first.senderEmojiStatusDocId != 0
                                        ? first.senderEmojiStatusDocId
                                        : (cached?.emojiStatusDocId ?? 0);
                                return Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: PeerBadgesRow(
                                    store: store,
                                    peerId: first.fromId,
                                    peerTitle: first.fromName,
                                    size: 14,
                                    isVerified: cached?.isVerified ?? false,
                                    isPremium: cached?.isPremium ?? false,
                                    isScam: cached?.isScam ?? false,
                                    isFake: cached?.isFake ?? false,
                                    isChannel: cached?.peerKind == 'channel',
                                    emojiStatusDocId: statusDocId,
                                    color: senderColor,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (fwdMsg != null)
                    Builder(
                      builder: (_) {
                        final resolvedFwd = fwdMsg!;
                        return SelectionContainer.disabled(
                          child: Padding(
                            padding: EdgeInsets.only(
                              bottom: replyMsg != null ? 4 : 0,
                            ),
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  if (resolvedFwd.fwdFromPeerId != 0) {
                                    showPeerProfileModal(
                                      context,
                                      store,
                                      peerId: resolvedFwd.fwdFromPeerId,
                                    );
                                  } else {
                                    store.showToast(
                                      'Sender profile is hidden by privacy settings',
                                    );
                                  }
                                },
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    SolarIcon(
                                      'forward',
                                      size: 12,
                                      color: isOut
                                          ? Colors.white.withValues(alpha: 0.85)
                                          : p.accent,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text.rich(
                                        TextSpan(
                                          children: buildAppleEmojiSpans(
                                            'Forwarded from ${resolvedFwd.fwdFromName}',
                                            style: TextStyle(
                                              color: isOut
                                                  ? Colors.white
                                                      .withValues(alpha: 0.9)
                                                  : p.accent,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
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
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  if (replyMsg != null)
                    BubbleReplyQuote(
                      message: replyMsg,
                      palette: p,
                      config: config,
                      store: store,
                      textColor: textColor,
                      isOut: isOut,
                      forPreview: false,
                      onTap: onJumpToReply != null
                          ? () => onJumpToReply!(replyMsg!.replyToMsgId)
                          : null,
                    ),
                ],
              ),
            ),
          mosaic,
          if (hasCaption)
            Padding(
              padding: EdgeInsets.fromLTRB(
                10,
                6,
                10,
                (hasAnyReactions || commentMsg != null) ? 4 : 6,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SelectionArea(
                    contextMenuBuilder: (context, selectableRegionState) =>
                        const SizedBox.shrink(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (var ci = 0; ci < captionMessages.length; ci++) ...<Widget>[
                          if (ci > 0) const SizedBox(height: 3),
                          _AlbumCaptionRichText(
                            message: captionMessages[ci],
                            palette: p,
                            config: config,
                            store: store,
                            textColor: textColor,
                            isOut: isOut,
                            searchHighlight: searchHighlight,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Align(
                    alignment: Alignment.centerRight,
                    child: BubbleInlineMeta(
                      message: metaMsg,
                      palette: p,
                      config: config,
                      store: store,
                      forPreview: false,
                    ),
                  ),
                ],
              ),
            ),
          if (!hasCaption && (hasAnyReactions || commentMsg != null))
            Padding(
              padding: EdgeInsets.fromLTRB(
                10,
                5,
                10,
                hasAnyReactions ? 0 : 5,
              ),
              child: Align(
                alignment: Alignment.centerRight,
                child: BubbleInlineMeta(
                  message: metaMsg,
                  palette: p,
                  config: config,
                  store: store,
                  forPreview: false,
                ),
              ),
            ),
          if (hasReactions)
            BubbleReactionsRow(
              message: reactionSource,
              palette: p,
              config: config,
              store: store,
              textColor: textColor,
              isOut: isOut,
              isVisualOnly: true,
              metaReserveWidth: 0,
              forPreview: false,
              padding: EdgeInsets.fromLTRB(
                10,
                hasCaption ? 2 : 4,
                10,
                hasPaidReactions ? 4 : 6,
              ),
            ),
          if (hasPaidReactions)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: BubblePaidReactionPill(
                  message: reactionSource,
                  palette: p,
                  config: config,
                  store: store,
                  textColor: textColor,
                  isOut: isOut,
                  forPreview: false,
                ),
              ),
            ),
          if (commentMsg != null)
            Builder(
              builder: (_) {
                final resolvedComment = commentMsg!;
                return SelectionContainer.disabled(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => store.openDiscussion(resolvedComment),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: (isOut ? Colors.white : p.divider)
                                  .withValues(alpha: isOut ? 0.16 : 0.7),
                              width: 0.75,
                            ),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            SolarIcon(
                              'chat_bubble',
                              size: 14,
                              color: isOut
                                  ? Colors.white.withValues(alpha: 0.9)
                                  : p.accent,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                resolvedComment.repliesCount > 0
                                    ? '${resolvedComment.repliesCount} Comments'
                                    : 'Leave a comment',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isOut
                                      ? Colors.white.withValues(alpha: 0.95)
                                      : p.accent,
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SolarIcon(
                              'chevron_right',
                              size: 14,
                              color: isOut
                                  ? Colors.white.withValues(alpha: 0.7)
                                  : p.accent,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );

    final Widget bubbleWithButtons;
    if (buttonsMsg != null) {
      final resolvedButtons = buttonsMsg;
      bubbleWithButtons = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _kAlbumMaxWidth),
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              bubbleContent,
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: InlineButtonsStrip(
                  rows: resolvedButtons.inlineButtons,
                  store: store,
                  chatPeerId: resolvedButtons.peerId,
                  botPeerId: resolvedButtons.viaBotId != 0
                      ? resolvedButtons.viaBotId
                      : (resolvedButtons.fromId != 0
                          ? resolvedButtons.fromId
                          : resolvedButtons.peerId),
                  msgId: resolvedButtons.msgId,
                  palette: p,
                  fontFamily: fontFamily,
                  onSwitchInline: onSwitchInline,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      bubbleWithButtons = bubbleContent;
    }

    final topPadding = isFirstInGroup ? 4.0 : 1.25;
    final bottomPadding = isLastInGroup ? 4.0 : 1.25;

    return Padding(
      padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
      child: Align(
        alignment: isOut ? Alignment.centerRight : Alignment.centerLeft,
        child: isGroup && !isChannel && !isOut
            ? Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  SelectionContainer.disabled(
                    child: SizedBox(
                      width: 38,
                      child: isLastInGroup
                          ? Align(
                              alignment: Alignment.bottomLeft,
                              child: MouseRegion(
                                cursor: first.fromId != 0
                                    ? SystemMouseCursors.click
                                    : MouseCursor.defer,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: first.fromId != 0
                                      ? () => showPeerProfileModal(
                                            context,
                                            store,
                                            peerId: first.fromId,
                                          )
                                      : null,
                                  child: PeerAvatar(
                                    size: 32,
                                    colorIndex: first.fromColorIndex,
                                    initials: _initialsFor(first.fromName),
                                    store: store,
                                    peerId: first.fromId,
                                    hasAvatar: first.fromHasAvatar,
                                    avatarCorners: config.avatarCorners,
                                  ),
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
                  Flexible(child: bubbleWithButtons),
                ],
              )
            : bubbleWithButtons,
      ),
    );
  }
}

class _AlbumCaptionRichText extends StatefulWidget {
  const _AlbumCaptionRichText({
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.searchHighlight,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final String searchHighlight;

  @override
  State<_AlbumCaptionRichText> createState() => _AlbumCaptionRichTextState();
}

class _AlbumCaptionRichTextState extends State<_AlbumCaptionRichText> {
  final Set<int> _revealedSpoilers = <int>{};
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _handleUrlTap(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return;
    }
    unawaited(
      TelegramDeeplinks.open(context, widget.store, trimmed).then((ok) {
        if (!ok) {
          Clipboard.setData(ClipboardData(text: trimmed));
          widget.store.showToast('Link copied');
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final msg = widget.message;
    final text = msg.text;
    final p = widget.palette;
    final config = widget.config;
    final baseColor = widget.textColor;
    final isOut = widget.isOut;
    final defaultFamily = ExteraTypography.fontFamily(config.fontMode);

    final cuts = <int>{0, text.length};
    final customEmojiRanges = <({int start, int end})>[];
    for (final e in msg.entities) {
      if (e.type == 'custom_emoji' && parseUint64Id(e.data) != 0) {
        final start = e.offset.clamp(0, text.length);
        final end = (e.offset + e.length).clamp(start, text.length);
        if (end > start) {
          customEmojiRanges.add((start: start, end: end));
          cuts.add(start);
          cuts.add(end);
        }
      }
    }
    bool insideCustomEmoji(int pos) {
      for (final ce in customEmojiRanges) {
        if (pos > ce.start && pos < ce.end) {
          return true;
        }
      }
      return false;
    }

    for (final e in msg.entities) {
      final start = e.offset.clamp(0, text.length);
      final end = (e.offset + e.length).clamp(start, text.length);
      if (end > start) {
        if (!insideCustomEmoji(start)) {
          cuts.add(start);
        }
        if (!insideCustomEmoji(end)) {
          cuts.add(end);
        }
      }
    }

    final highlightRanges = <({int start, int end})>[];
    final query = widget.searchHighlight.trim();
    if (query.isNotEmpty) {
      final lower = text.toLowerCase();
      final lowerQ = query.toLowerCase();
      var from = 0;
      while (from < lower.length) {
        final idx = lower.indexOf(lowerQ, from);
        if (idx < 0) {
          break;
        }
        final end = idx + lowerQ.length;
        highlightRanges.add((start: idx, end: end));
        if (!insideCustomEmoji(idx)) {
          cuts.add(idx);
        }
        if (!insideCustomEmoji(end)) {
          cuts.add(end);
        }
        from = end;
      }
    }

    final sortedCuts = cuts.toList()..sort();
    final spans = <InlineSpan>[];
    final animateCe = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);

    for (var i = 0; i < sortedCuts.length - 1; i++) {
      final start = sortedCuts[i];
      final end = sortedCuts[i + 1];
      if (end <= start) {
        continue;
      }
      var weight = FontWeight.normal;
      var fontStyle = FontStyle.normal;
      final decorations = <TextDecoration>[];
      var color = baseColor;
      String? fontFamily;
      double? fontSize;
      double? height;
      Color? bgColor;
      int? spoilerId;
      var hiddenSpoiler = false;
      int? customEmojiDocId;
      String linkTarget = '';
      String interactiveKind = '';
      String interactiveToken = '';

      for (var ei = 0; ei < msg.entities.length; ei++) {
        final e = msg.entities[ei];
        if (e.offset <= start && (e.offset + e.length) >= end) {
          switch (e.type) {
            case 'custom_emoji':
              customEmojiDocId = parseUint64Id(e.data);
              break;
            case 'bold':
              weight = FontWeight.w700;
              break;
            case 'italic':
              fontStyle = FontStyle.italic;
              break;
            case 'underline':
              decorations.add(TextDecoration.underline);
              break;
            case 'strike':
              decorations.add(TextDecoration.lineThrough);
              break;
            case 'code':
              fontFamily = ExteraTypography.monoFamily;
              fontSize = (config.messageFontSize - 0.8).clamp(11.0, 18.0);
              bgColor = baseColor.withValues(alpha: 0.12);
              interactiveKind = 'code';
              final es = e.offset.clamp(0, text.length);
              final ee = (e.offset + e.length).clamp(es, text.length);
              interactiveToken = text.substring(es, ee);
              break;
            case 'pre':
              fontFamily = ExteraTypography.monoFamily;
              fontSize = (config.messageFontSize - 1.0).clamp(11.0, 18.0);
              height = 1.42;
              bgColor = baseColor.withValues(alpha: 0.14);
              break;
            case 'url':
            case 'custom_url':
            case 'text_url':
              color = isOut ? const Color(0xFFBFE6FF) : p.accent;
              final es = e.offset.clamp(0, text.length);
              final ee = (e.offset + e.length).clamp(es, text.length);
              linkTarget = e.data.isNotEmpty ? e.data : text.substring(es, ee);
              break;
            case 'mention_name':
              color = isOut ? const Color(0xFFBFE6FF) : p.accent;
              interactiveKind = 'mention_name';
              interactiveToken = e.data.trim();
              break;
            case 'mention':
            case 'hashtag':
            case 'bot_command':
            case 'cashtag':
            case 'email':
            case 'phone':
              color = isOut ? const Color(0xFFBFE6FF) : p.accent;
              interactiveKind = e.type;
              final es = e.offset.clamp(0, text.length);
              final ee = (e.offset + e.length).clamp(es, text.length);
              interactiveToken = text.substring(es, ee).trim();
              break;
            case 'spoiler':
              spoilerId = ei;
              if (!_revealedSpoilers.contains(ei)) {
                hiddenSpoiler = true;
              }
              break;
          }
        }
      }

      if (!hiddenSpoiler && highlightRanges.isNotEmpty) {
        for (final r in highlightRanges) {
          if (r.start <= start && r.end >= end) {
            bgColor = p.accent.withValues(alpha: 0.35);
            break;
          }
        }
      }

      if (customEmojiDocId != null && customEmojiDocId != 0 && !hiddenSpoiler) {
        final ceSize = (config.messageFontSize * 1.18).clamp(14.0, 24.0);
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: AnimatedCustomEmoji(
              store: widget.store,
              docId: customEmojiDocId,
              fallbackEmoji: text.substring(start, end),
              size: ceSize,
              animate: animateCe,
              color: color,
              fallbackStyle: TextStyle(
                fontSize: fontSize ?? config.messageFontSize,
                fontFamily: fontFamily ?? defaultFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
                color: color,
              ),
            ),
          ),
        );
        continue;
      }

      if (hiddenSpoiler && spoilerId != null) {
        final capturedId = spoilerId;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: BubbleSpoilerParticlesBox(
              text: text.substring(start, end),
              style: TextStyle(
                fontWeight: weight,
                fontStyle: fontStyle,
                color: baseColor,
                fontSize: fontSize ?? config.messageFontSize,
                height: height ?? 1.26,
                fontFamily: fontFamily ?? defaultFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
              particleColor: baseColor.withValues(alpha: 0.76),
              animate: widget.store.coreSettings.isAnimationEnabled(
                PowerSavingBits.chatSpoiler,
              ),
              onReveal: () => setState(() => _revealedSpoilers.add(capturedId)),
            ),
          ),
        );
        continue;
      }

      TapGestureRecognizer? recognizer;
      if (interactiveKind.isNotEmpty) {
        final kind = interactiveKind;
        final token = interactiveToken;
        recognizer = TapGestureRecognizer()
          ..onTap = () {
            if (token.isEmpty) {
              return;
            }
            if (kind == 'mention_name') {
              final uid = parseUint64Id(token);
              if (uid != 0) {
                showPeerProfileModal(context, widget.store, peerId: uid);
              }
            } else if (kind == 'mention') {
              widget.store.resolveUsernameInfo(token);
            } else if (kind == 'hashtag' || kind == 'cashtag') {
              widget.store.openSearchWithQuery(token);
            } else if (kind == 'bot_command') {
              widget.store.sendText(token);
            } else if (kind == 'email') {
              unawaited(openExternalUrl('mailto:$token'));
            } else if (kind == 'phone') {
              Clipboard.setData(ClipboardData(text: token));
              widget.store.showToast('Phone number copied');
            } else if (kind == 'code') {
              Clipboard.setData(ClipboardData(text: token));
              widget.store.showToast('Copied code to clipboard');
            }
          };
        _recognizers.add(recognizer);
      } else if (linkTarget.isNotEmpty) {
        final capturedUrl = linkTarget;
        recognizer = TapGestureRecognizer()
          ..onTap = () => _handleUrlTap(capturedUrl);
        _recognizers.add(recognizer);
      } else if (spoilerId != null) {
        final capturedId = spoilerId;
        recognizer = TapGestureRecognizer()
          ..onTap = () => setState(() => _revealedSpoilers.remove(capturedId));
        _recognizers.add(recognizer);
      }

      final spanStyle = TextStyle(
        fontWeight: weight,
        fontStyle: fontStyle,
        decoration:
            decorations.isEmpty ? null : TextDecoration.combine(decorations),
        color: color,
        fontSize: fontSize ?? config.messageFontSize,
        height: height ?? 1.26,
        fontFamily: fontFamily ?? defaultFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
        backgroundColor: bgColor,
      );
      spans.addAll(
        buildAppleEmojiSpans(
          text.substring(start, end),
          style: spanStyle,
          emojiSize: (fontSize ?? config.messageFontSize) * 1.15,
          recognizer: recognizer,
          mouseCursor: (interactiveKind.isNotEmpty || linkTarget.isNotEmpty)
              ? SystemMouseCursors.click
              : null,
        ),
      );
    }

    return Text.rich(
      TextSpan(children: spans),
      style: TextStyle(
        color: baseColor,
        fontSize: config.messageFontSize,
        height: 1.26,
        fontFamily: defaultFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
      ),
    );
  }
}

class _AlbumPhotoTile extends StatefulWidget {
  const _AlbumPhotoTile({
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.showOverlayTime,
    required this.timeText,
    required this.isOut,
    required this.isEdited,
    required this.isRead,
    this.viewsCount = 0,
    this.isDeleted = false,
    this.disableNumberRounding = false,
    required this.replaceEditedWithIcon,
    required this.fontFamily,
    required this.selectionMode,
    required this.selected,
    required this.onTap,
    required this.onReply,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool showOverlayTime;
  final String timeText;
  final bool isOut;
  final bool isEdited;
  final bool isRead;
  final int viewsCount;
  final bool isDeleted;
  final bool disableNumberRounding;
  final bool replaceEditedWithIcon;
  final String fontFamily;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onReply;

  @override
  State<_AlbumPhotoTile> createState() => _AlbumPhotoTileState();
}

class _AlbumPhotoTileState extends State<_AlbumPhotoTile> {
  bool _spoilerRevealed = false;

  String _formatDurationMs(int ms) {
    final totalSec = (ms / 1000).round().clamp(0, 359999);
    final mins = totalSec ~/ 60;
    final secs = totalSec % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  void _openMenu(BuildContext context, TapDownDetails details) {
    final message = widget.message;
    final store = widget.store;
    final renderObj = context.findRenderObject();
    Rect? rect;
    if (renderObj is RenderBox && renderObj.hasSize) {
      rect = renderObj.localToGlobal(Offset.zero) & renderObj.size;
    }
    final isPhoto = message.mediaType == 'photo';
    final previewBytes = isPhoto
        ? store.photoFor(message.peerId, message.msgId)
        : store.docThumbFor(message.peerId, message.msgId);
    final preview = previewBytes != null && rect != null
        ? ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              previewBytes,
              width: rect.width,
              height: rect.height,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          )
        : const SizedBox.shrink();
    final isPinned = store
        .pinnedMessagesFor(message.peerId, topicRootId: message.topicRootId)
        .any((m) => m.msgId == message.msgId);
    showMessageContextMenu(
      context: context,
      globalPosition: details.globalPosition,
      bubbleRect: rect,
      bubblePreview: preview,
      message: message,
      store: store,
      onReply: widget.onReply,
      onEdit: message.isOut ? () => store.setEditingMessage(message) : null,
      onForward: () => showForwardPickerDialog(context, store, message),
      onPin: () => store.pinMessage(message, unpin: isPinned),
      onReact: (emoji) => store.toggleReaction(message, emoji),
      onTranslate: (store.coreSettings.translateButtonEnabled &&
              message.text.isNotEmpty)
          ? () => store.translateMessage(message)
          : null,
      onSaveToDownloads: () => saveMessageMediaWithPrompt(store, message),
      onEditHistory: message.editHistoryCount > 0
          ? () => showEditHistoryModal(context, store, message)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final store = widget.store;
    final p = widget.palette;
    final isPhoto = message.mediaType == 'photo';
    final isVideo = message.mediaType == 'video';
    final showSpoiler = message.hasSpoiler && !_spoilerRevealed;
    final cacheW = math.max(
      128,
      (280.0 * MediaQuery.devicePixelRatioOf(context)).round(),
    );
    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (showSpoiler && !widget.selectionMode) {
              setState(() => _spoilerRevealed = true);
              return;
            }
            widget.onTap();
          },
          onSecondaryTapDown: (details) => _openMenu(context, details),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ValueListenableBuilder<int>(
                valueListenable: isPhoto
                    ? store.photoNotifier(message.peerId, message.msgId)
                    : store.docThumbNotifier(message.peerId, message.msgId),
                builder: (context, _, __) {
                  final bytes = isPhoto
                      ? store.photoFor(message.peerId, message.msgId)
                      : store.docThumbFor(message.peerId, message.msgId);
                  if (bytes != null) {
                    return Image.memory(
                      bytes,
                      cacheWidth: cacheW,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    );
                  }
                  return ColoredBox(
                    color: widget.textColor.withValues(alpha: 0.1),
                    child: Center(
                      child: SolarIcon(
                        isVideo ? 'video' : 'photo',
                        size: 26,
                        color: widget.textColor.withValues(alpha: 0.65),
                      ),
                    ),
                  );
                },
              ),
              if (isVideo) ...<Widget>[
                Center(
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: Color(0x88000000),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const SolarIcon(
                      'play',
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
                Positioned(
                  left: 6,
                  top: 6,
                  child: Container(
                    height: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: const Color(0x88000000),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      message.durationMs > 0
                          ? _formatDurationMs(message.durationMs)
                          : 'Video',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
              ],
              if (message.hasSpoiler)
                Positioned.fill(
                  child: BubbleAnimatedSpoilerOverlay(
                    revealed: _spoilerRevealed,
                    animate: store.coreSettings.isAnimationEnabled(
                      PowerSavingBits.chatSpoiler,
                    ),
                    seed: message.msgId ^ message.peerId,
                    fontFamily: widget.fontFamily,
                    showLabel: false,
                  ),
                ),
              if (widget.selectionMode)
                Positioned(
                  right: 6,
                  top: 6,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.selected
                          ? p.accent
                          : Colors.black.withValues(alpha: 0.42),
                      border: Border.all(
                        color: Colors.white,
                        width: 1.6,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: widget.selected
                        ? const SolarIcon(
                            'check',
                            size: 12,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ),
              if (widget.showOverlayTime)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: const Color(0x88000000),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (widget.isDeleted) ...<Widget>[
                          const SolarIcon(
                            'deleted',
                            size: 11,
                            color: Color(0xFFFF8A80),
                          ),
                          const SizedBox(width: 4),
                        ],
                        if (widget.viewsCount > 0) ...<Widget>[
                          const SolarIcon(
                            'eye',
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            formatCompactViews(
                              widget.viewsCount,
                              widget.disableNumberRounding,
                            ),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 5),
                        ],
                        if (widget.isEdited) ...<Widget>[
                          if (widget.replaceEditedWithIcon)
                            const SolarIcon(
                              'edit',
                              size: 11,
                              color: Colors.white,
                            )
                          else
                            Text(
                              'edited',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          widget.timeText,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (widget.isOut) ...<Widget>[
                          const SizedBox(width: 3),
                          SolarIcon(
                            widget.isRead ? 'check_double' : 'check_single',
                            size: 13,
                            color: Colors.white,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectableMessageWrapper extends StatefulWidget {
  const _SelectableMessageWrapper({
    required this.palette,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final ExteraPalette palette;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_SelectableMessageWrapper> createState() =>
      _SelectableMessageWrapperState();
}

class _SelectableMessageWrapperState extends State<_SelectableMessageWrapper> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accentSoft
                : (_hovered
                    ? p.hoverRow.withValues(alpha: 0.5)
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: widget.selected ? p.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.selected
                        ? p.accent
                        : p.textSecondary.withValues(alpha: 0.55),
                    width: 1.6,
                  ),
                ),
                alignment: Alignment.center,
                child: widget.selected
                    ? const SolarIcon(
                        'check',
                        size: 13,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IgnorePointer(
                  child: widget.child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionActionBar extends StatelessWidget {
  const _SelectionActionBar({
    required this.palette,
    required this.config,
    required this.selectedCount,
    required this.floating,
    required this.onCopy,
    this.onSaveMedia,
    required this.onForward,
    required this.onDelete,
    required this.onCancel,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final int selectedCount;
  final bool floating;
  final VoidCallback onCopy;
  final VoidCallback? onSaveMedia;
  final VoidCallback onForward;
  final ValueChanged<BuildContext> onDelete;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final enabled = selectedCount > 0;
    final label = selectedCount == 0
        ? 'Select messages'
        : '$selectedCount selected';

    final row = Row(
      children: <Widget>[
        _HeaderIconButton(
          tooltip: 'Cancel selection',
          icon: 'close',
          active: false,
          round: true,
          palette: p,
          onTap: onCancel,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
        if (onSaveMedia != null) ...<Widget>[
          _SelectionBarButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'download',
            label: 'Save Media',
            enabled: enabled,
            onTap: onSaveMedia!,
          ),
          const SizedBox(width: 6),
        ],
        _SelectionBarButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'copy',
          label: 'Copy',
          enabled: enabled,
          onTap: onCopy,
        ),
        const SizedBox(width: 6),
        _SelectionBarButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'forward',
          label: 'Forward',
          enabled: enabled,
          accent: true,
          onTap: onForward,
        ),
        const SizedBox(width: 6),
        Builder(
          builder: (btnCtx) => _SelectionBarButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'delete',
            label: 'Delete',
            enabled: enabled,
            danger: true,
            onTap: () => onDelete(btnCtx),
          ),
        ),
      ],
    );

    if (!floating) {
      return SelectionContainer.disabled(
        child: Container(
          height: ExteraTokens.classicComposerHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: p.composerBg,
            border: config.dividerStyle == DividerStyle.line
                ? Border(top: BorderSide(color: p.divider, width: 1.0))
                : null,
          ),
          child: row,
        ),
      );
    }

    return SelectionContainer.disabled(
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: <Widget>[
          GlassProgressiveFade(
            palette: p,
            height: 86.0,
            isBottom: true,
            surfaceStyle: config.glassSurfaceStyle,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            child: GlassSurface(
              palette: p,
              baseColor: p.composerBg,
              surfaceStyle: config.glassSurfaceStyle,
              outlineStyle: config.glassOutlineStyle,
              borderRadius: BorderRadius.circular(24),
              height: ExteraTokens.floatingComposerHeight,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              skipBackdropBlur: false,
              child: row,
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectionBarButton extends StatefulWidget {
  const _SelectionBarButton({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
    this.accent = false,
    this.danger = false,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final bool accent;
  final bool danger;

  @override
  State<_SelectionBarButton> createState() => _SelectionBarButtonState();
}

class _SelectionBarButtonState extends State<_SelectionBarButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final baseFg = widget.danger
        ? p.danger
        : (widget.accent ? p.accent : p.textPrimary);
    final fg = widget.enabled ? baseFg : p.textMuted.withValues(alpha: 0.45);
    final bg = !widget.enabled
        ? Colors.transparent
        : (widget.danger
            ? (_hovered
                ? p.danger.withValues(alpha: 0.18)
                : p.danger.withValues(alpha: 0.10))
            : (widget.accent
                ? (_hovered
                    ? p.accent.withValues(alpha: 0.22)
                    : p.accentSoft)
                : (_hovered ? p.hoverRow : p.searchBg.withValues(alpha: 0.55))));

    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 16, color: fg),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DoubleClickRowWrapper extends StatefulWidget {
  const _DoubleClickRowWrapper({
    required this.onDoubleTap,
    required this.child,
  });

  final VoidCallback onDoubleTap;
  final Widget child;

  @override
  State<_DoubleClickRowWrapper> createState() => _DoubleClickRowWrapperState();
}

class _DoubleClickRowWrapperState extends State<_DoubleClickRowWrapper> {
  DateTime? _lastTapAt;
  Offset? _lastTapPos;

  bool _hitsInteractiveOrText(PointerDownEvent event) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, event.position, event.viewId);
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderParagraph || target is RenderEditable) {
        return true;
      }
      if (target is RenderMouseRegion &&
          target.cursor == SystemMouseCursors.click) {
        return true;
      }
    }
    return false;
  }

  void _onPointerDown(PointerDownEvent event) {
    final isMouse = event.kind == PointerDeviceKind.mouse;
    if (isMouse && (event.buttons & kPrimaryMouseButton) == 0) {
      return;
    }
    if (_hitsInteractiveOrText(event)) {
      _lastTapAt = null;
      _lastTapPos = null;
      return;
    }
    final now = DateTime.now();
    final prevAt = _lastTapAt;
    final prevPos = _lastTapPos;
    if (prevAt != null &&
        prevPos != null &&
        now.difference(prevAt) <= const Duration(milliseconds: 340) &&
        (event.position - prevPos).distance <= 18.0) {
      _lastTapAt = null;
      _lastTapPos = null;
      widget.onDoubleTap();
      return;
    }
    _lastTapAt = now;
    _lastTapPos = event.position;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      child: widget.child,
    );
  }
}

class _ChannelBottomBar extends StatefulWidget {
  const _ChannelBottomBar({
    required this.palette,
    required this.config,
    required this.isMuted,
    required this.linkedChatId,
    required this.floating,
    required this.onToggleMute,
    required this.onDiscuss,
    required this.onSendGift,
    required this.onSearch,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final bool isMuted;
  final int linkedChatId;
  final bool floating;
  final VoidCallback onToggleMute;
  final VoidCallback? onDiscuss;
  final VoidCallback onSendGift;
  final VoidCallback onSearch;

  @override
  State<_ChannelBottomBar> createState() => _ChannelBottomBarState();
}

class _ChannelBottomBarState extends State<_ChannelBottomBar> {
  String? _hoveredId;

  Widget _buildIconBtn({
    required String id,
    required String icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final p = widget.palette;
    final hovered = _hoveredId == id;
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hoveredId = id),
        onExit: (_) {
          if (_hoveredId == id) {
            setState(() => _hoveredId = null);
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: hovered ? p.hoverRow : Colors.transparent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              icon,
              size: 19,
              color: hovered ? p.textPrimary : p.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionBtn({
    required String id,
    required String icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    required String fontFamily,
  }) {
    final hovered = _hoveredId == id;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredId = id),
      onExit: (_) {
        if (_hoveredId == id) {
          setState(() => _hoveredId = null);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: hovered ? color.withValues(alpha: 0.13) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final c = widget.config;
    final fontFamily = ExteraTypography.fontFamily(c.fontMode);
    final muteLabel = widget.isMuted ? 'Unmute' : 'Mute';
    final muteIcon = widget.isMuted ? 'unmute' : 'mute';

    final bar = GlassSurface(
      palette: p,
      baseColor: p.composerBg,
      surfaceStyle: c.glassSurfaceStyle,
      outlineStyle: c.glassOutlineStyle,
      borderRadius: BorderRadius.circular(widget.floating ? 24 : 0),
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      skipBackdropBlur: false,
      child: Row(
        children: <Widget>[
          _buildIconBtn(
            id: 'gift',
            icon: 'gift',
            tooltip: 'Send a Gift',
            onTap: widget.onSendGift,
          ),
          Expanded(
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _buildActionBtn(
                    id: 'mute',
                    icon: muteIcon,
                    label: muteLabel,
                    color: p.accent,
                    fontFamily: fontFamily,
                    onTap: widget.onToggleMute,
                  ),
                  if (widget.linkedChatId != 0 &&
                      widget.onDiscuss != null) ...<Widget>[
                    const SizedBox(width: 6),
                    _buildActionBtn(
                      id: 'discuss',
                      icon: 'chat_bubble',
                      label: 'Discuss',
                      color: p.textPrimary,
                      fontFamily: fontFamily,
                      onTap: widget.onDiscuss!,
                    ),
                  ],
                ],
              ),
            ),
          ),
          _buildIconBtn(
            id: 'search',
            icon: 'search',
            tooltip: 'Search messages',
            onTap: widget.onSearch,
          ),
        ],
      ),
    );

    if (!widget.floating) {
      return SelectionContainer.disabled(child: bar);
    }
    return SelectionContainer.disabled(
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: <Widget>[
          GlassProgressiveFade(
            palette: widget.palette,
            height: 86.0,
            isBottom: true,
            surfaceStyle: widget.config.glassSurfaceStyle,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            child: bar,
          ),
        ],
      ),
    );
  }
}

class _JoinPeerBottomBar extends StatefulWidget {
  const _JoinPeerBottomBar({
    required this.palette,
    required this.config,
    required this.isChannel,
    required this.floating,
    required this.onJoin,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final bool isChannel;
  final bool floating;
  final VoidCallback onJoin;

  @override
  State<_JoinPeerBottomBar> createState() => _JoinPeerBottomBarState();
}

class _JoinPeerBottomBarState extends State<_JoinPeerBottomBar> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final c = widget.config;
    final fontFamily = ExteraTypography.fontFamily(c.fontMode);
    final label = widget.isChannel ? 'Join Channel' : 'Join Group';

    final pill = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onJoin,
        child: GlassSurface(
          palette: p,
          baseColor: p.composerBg,
          surfaceStyle: c.glassSurfaceStyle,
          outlineStyle: c.glassOutlineStyle,
          borderRadius: BorderRadius.circular(widget.floating ? 24 : 0),
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: _hovered
                    ? p.accent.withValues(alpha: 0.14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                label.toUpperCase(),
                style: TextStyle(
                  color: p.accent,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (!widget.floating) {
      return SelectionContainer.disabled(child: pill);
    }
    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
        child: pill,
      ),
    );
  }
}

class _UnreadMessagesDivider extends StatelessWidget {
  const _UnreadMessagesDivider({
    required this.palette,
    required this.config,
  });

  final ExteraPalette palette;
  final ExteraConfig config;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Container(
              height: 1,
              color: p.accent.withValues(alpha: 0.28),
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            decoration: BoxDecoration(
              color: p.serviceBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Unread Messages',
              style: TextStyle(
                color: p.accent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 1,
              color: p.accent.withValues(alpha: 0.28),
            ),
          ),
        ],
      ),
    );
  }
}

class _SavedTagFilterBanner extends StatelessWidget {
  const _SavedTagFilterBanner({
    required this.palette,
    required this.config,
    required this.count,
    required this.loading,
    required this.onClear,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final int count;
  final bool loading;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;

    return SelectionContainer.disabled(
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: GlassSurface(
              palette: p,
              baseColor: p.headerBg,
              surfaceStyle: surfaceStyle,
              outlineStyle: GlassOutlineStyle.hidden,
              shadows: <BoxShadow>[
                BoxShadow(
                  color: p.isDark
                      ? const Color(0x22000000)
                      : const Color(0x12000000),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
              borderRadius: BorderRadius.circular(20),
              height: 36,
              padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SolarIcon('saved', size: 15, color: p.accent),
                  const SizedBox(width: 8),
                  if (loading) ...<Widget>[
                    ExteraM3Loader(
                      color: p.accent,
                      size: 14,
                      enabled: config.newLoadingStyle,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      loading && count == 0
                          ? 'Filtering by tag…'
                          : 'Saved Tag ($count ${count == 1 ? 'message' : 'messages'})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ExteraSpringTap(
                    pressScale: 0.94,
                    onTap: onClear,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Clear filter',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.8,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatTranslationBar extends StatelessWidget {
  const _ChatTranslationBar({
    super.key,
    required this.palette,
    required this.config,
    required this.enabled,
    required this.targetLang,
    required this.onToggle,
    required this.onDismiss,
    this.floating = false,
    this.borderless = false,
    this.skipBackdropBlur = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final bool enabled;
  final String targetLang;
  final VoidCallback onToggle;
  final VoidCallback onDismiss;
  final bool floating;
  final bool borderless;
  final bool skipBackdropBlur;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = floating
        ? (config.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : config.glassSurfaceStyle)
        : GlassSurfaceStyle.solid;

    final inner = Row(
      children: <Widget>[
        SolarIcon('translate', size: 15, color: p.accent),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            enabled
                ? 'Translated to ${targetLang.toUpperCase()}'
                : 'Translate messages to ${targetLang.toUpperCase()}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 12.6,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
        const SizedBox(width: 10),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
              decoration: BoxDecoration(
                color: enabled ? p.hoverRow : p.accentSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                enabled ? 'Show Original' : 'Translate',
                style: TextStyle(
                  color: enabled ? p.textPrimary : p.accent,
                  fontSize: 12.0,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: SolarIcon(
                'close',
                size: 13,
                color: p.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );

    if (!floating) {
      return SelectionContainer.disabled(
        child: Container(
          height: 38,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 0, 10, 0),
          decoration: BoxDecoration(
            color: p.headerBg,
            border: config.dividerStyle == DividerStyle.line
                ? Border(bottom: BorderSide(color: p.divider, width: 1.0))
                : null,
          ),
          child: inner,
        ),
      );
    }

    return SelectionContainer.disabled(
      child: GlassSurface(
        palette: p,
        baseColor: p.headerBg,
        surfaceStyle: surfaceStyle,
        outlineStyle:
            borderless ? GlassOutlineStyle.hidden : config.glassOutlineStyle,
        shadows: <BoxShadow>[
          BoxShadow(
            color: p.isDark
                ? const Color(0x22000000)
                : const Color(0x12000000),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
        borderRadius: BorderRadius.circular(18),
        height: 36,
        padding: const EdgeInsets.fromLTRB(13, 0, 8, 0),
        skipBackdropBlur: skipBackdropBlur,
        child: inner,
      ),
    );
  }
}

class _SearchFilterChip extends StatefulWidget {
  const _SearchFilterChip({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.onClear,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  State<_SearchFilterChip> createState() => _SearchFilterChipState();
}

class _SearchFilterChipState extends State<_SearchFilterChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 110),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: widget.active
                ? p.accentSoft
                : (_hovered ? p.hoverRow : p.searchBg.withValues(alpha: 0.65)),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(
                widget.icon,
                size: 12.5,
                color: widget.active ? p.accent : p.textSecondary,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.active ? p.accent : p.textPrimary,
                    fontSize: 11.5,
                    fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              if (widget.onClear != null) ...<Widget>[
                const SizedBox(width: 4),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onClear,
                  child: SolarIcon('close', size: 11, color: p.accent),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<({int id, String name})?> _showSearchSenderPickerDialog(
  BuildContext context,
  ChatStore store,
  List<({int id, String name, int colorIndex, bool hasAvatar})> senders,
  int selectedId,
) {
  final p = store.palette;
  final config = store.config;
  final fontFamily = ExteraTypography.fontFamily(config.fontMode);
  return showExteraDialog<({int id, String name})>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return ExteraDialogShell(
        palette: p,
        config: config,
        title: 'Filter by Sender',
        width: 360,
        maxHeight: 460,
        fontFamily: fontFamily,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          children: <Widget>[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(dialogCtx).pop((id: 0, name: '')),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: selectedId == 0 ? p.accentSoft : p.searchBg.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'All Senders',
                  style: TextStyle(
                    color: selectedId == 0 ? p.accent : p.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            for (final s in senders) ...<Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    Navigator.of(dialogCtx).pop((id: s.id, name: s.name)),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: selectedId == s.id ? p.accentSoft : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: <Widget>[
                      PeerAvatar(
                        size: 30,
                        colorIndex: s.colorIndex,
                        initials: s.name.isNotEmpty
                            ? s.name.characters.first.toUpperCase()
                            : '?',
                        store: store,
                        peerId: s.id,
                        hasAvatar: s.hasAvatar,
                        avatarCorners: config.avatarCorners,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          config.ayuStreamerMode
                              ? store.redactForStreamer(s.name)
                              : s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selectedId == s.id ? p.accent : p.textPrimary,
                            fontSize: 13.2,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}

Future<({int minDate, int maxDate, String label})?> _showSearchDatePickerDialog(
  BuildContext context,
  ExteraPalette palette,
  ExteraConfig config, {
  int initialMinDate = 0,
}) {
  final fontFamily = ExteraTypography.fontFamily(config.fontMode);
  final now = DateTime.now();
  var displayMonth = initialMinDate > 0
      ? DateTime.fromMillisecondsSinceEpoch(initialMinDate * 1000).toLocal()
      : now;
  displayMonth = DateTime(displayMonth.year, displayMonth.month, 1);

  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  ({int minDate, int maxDate, String label}) rangeForDay(DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day, 23, 59, 59);
    return (
      minDate: start.millisecondsSinceEpoch ~/ 1000,
      maxDate: end.millisecondsSinceEpoch ~/ 1000,
      label: '${months[day.month - 1]} ${day.day}',
    );
  }

  return showExteraDialog<({int minDate, int maxDate, String label})>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          final daysInMonth =
              DateTime(displayMonth.year, displayMonth.month + 1, 0).day;
          final firstWeekday =
              DateTime(displayMonth.year, displayMonth.month, 1).weekday; // 1=Mon
          final leadingEmpty = firstWeekday - 1;

          return ExteraDialogShell(
            palette: palette,
            config: config,
            title: 'Filter by Date',
            width: 340,
            maxHeight: 420,
            fontFamily: fontFamily,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setDialogState(() {
                          displayMonth = DateTime(
                            displayMonth.year,
                            displayMonth.month - 1,
                            1,
                          );
                        }),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: SolarIcon(
                            'back',
                            size: 16,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${months[displayMonth.month - 1]} ${displayMonth.year}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setDialogState(() {
                          displayMonth = DateTime(
                            displayMonth.year,
                            displayMonth.month + 1,
                            1,
                          );
                        }),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: SolarIcon(
                            'chevron_right',
                            size: 16,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      for (final w in const <String>[
                        'M',
                        'T',
                        'W',
                        'T',
                        'F',
                        'S',
                        'S',
                      ])
                        Expanded(
                          child: Text(
                            w,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: palette.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                    ),
                    itemCount: leadingEmpty + daysInMonth,
                    itemBuilder: (context, idx) {
                      if (idx < leadingEmpty) {
                        return const SizedBox.shrink();
                      }
                      final dayNum = idx - leadingEmpty + 1;
                      final date = DateTime(
                        displayMonth.year,
                        displayMonth.month,
                        dayNum,
                      );
                      final isFuture = date.isAfter(now);
                      final isToday = date.year == now.year &&
                          date.month == now.month &&
                          date.day == now.day;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: isFuture
                            ? null
                            : () =>
                                Navigator.of(dialogCtx).pop(rangeForDay(date)),
                        child: Container(
                          decoration: BoxDecoration(
                            color: isToday
                                ? palette.accentSoft
                                : palette.searchBg.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$dayNum',
                            style: TextStyle(
                              color: isFuture
                                  ? palette.textMuted.withValues(alpha: 0.4)
                                  : (isToday
                                      ? palette.accent
                                      : palette.textPrimary),
                              fontSize: 12,
                              fontWeight:
                                  isToday ? FontWeight.w700 : FontWeight.w500,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(dialogCtx)
                            .pop((minDate: 0, maxDate: 0, label: '')),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Text(
                            'Clear Date',
                            style: TextStyle(
                              color: palette.danger,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                            ),
                          ),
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
  );
}

({int presetId, String customPath, bool showPattern, double intensity})
    _resolveWallpaperForPeer(
  ExteraConfig config,
  CoreSettingsState core,
  int peerId,
) {
  final bgEffectsEnabled =
      core.isAnimationEnabled(PowerSavingBits.chatBackground);
  final raw = peerId != 0 ? config.perChatWallpapers[peerId] : null;
  if (raw == null || raw.isEmpty) {
    return (
      presetId: config.wallpaperPresetId,
      customPath: config.customWallpaperPath,
      showPattern: config.showWallpaperPattern && bgEffectsEnabled,
      intensity: config.wallpaperPatternIntensity,
    );
  }
  final presetId = (raw['presetId'] as num?)?.toInt() ?? config.wallpaperPresetId;
  final customPath =
      (raw['customWallpaperPath'] as String?) ?? config.customWallpaperPath;
  final showPattern =
      (raw['showPattern'] as bool?) ?? config.showWallpaperPattern;
  final intensity = (raw['patternIntensity'] as num?)?.toDouble() ??
      config.wallpaperPatternIntensity;
  return (
    presetId: presetId,
    customPath: customPath,
    showPattern: showPattern && bgEffectsEnabled,
    intensity: intensity.clamp(0.0, 1.0),
  );
}

Future<void> _showPerChatWallpaperDialog(
  BuildContext context,
  ChatStore store,
  int peerId,
  String peerTitle,
) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => _PerChatWallpaperDialog(
      store: store,
      peerId: peerId,
      peerTitle: peerTitle,
    ),
  );
}

class _PerChatWallpaperDialog extends StatefulWidget {
  const _PerChatWallpaperDialog({
    required this.store,
    required this.peerId,
    required this.peerTitle,
  });

  final ChatStore store;
  final int peerId;
  final String peerTitle;

  @override
  State<_PerChatWallpaperDialog> createState() =>
      _PerChatWallpaperDialogState();
}

class _PerChatWallpaperDialogState extends State<_PerChatWallpaperDialog> {
  late int _presetId;
  late bool _showPattern;

  @override
  void initState() {
    super.initState();
    final cfg = widget.store.config;
    final current = cfg.perChatWallpapers[widget.peerId];
    _presetId = (current?['presetId'] as num?)?.toInt() ?? cfg.wallpaperPresetId;
    _showPattern =
        (current?['showPattern'] as bool?) ?? cfg.showWallpaperPattern;
  }

  void _applyOverride() {
    widget.store.updateConfig((c) {
      final next = Map<int, Map<String, dynamic>>.from(c.perChatWallpapers);
      next[widget.peerId] = <String, dynamic>{
        'presetId': _presetId,
        'showPattern': _showPattern,
      };
      return c.copyWith(perChatWallpapers: next);
    });
    Navigator.of(context).pop();
  }

  void _resetToGlobal() {
    widget.store.updateConfig((c) {
      final next = Map<int, Map<String, dynamic>>.from(c.perChatWallpapers);
      next.remove(widget.peerId);
      return c.copyWith(perChatWallpapers: next);
    });
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final hasOverride = cfg.perChatWallpapers.containsKey(widget.peerId);

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Chat Wallpaper',
      fontFamily: ff,
      width: 440,
      maxHeight: 540,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.peerTitle.isNotEmpty
                  ? 'Custom wallpaper for ${widget.peerTitle}'
                  : 'Custom chat wallpaper',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.6,
                fontFamily: ff,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 126,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ChatWallpaper(
                  palette: p,
                  showPattern: _showPattern,
                  patternIntensity: cfg.wallpaperPatternIntensity,
                  presetId: _presetId,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final preset in ExteraWallpaperPresets.presets)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => setState(() => _presetId = preset.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _presetId == preset.id
                              ? p.accentSoft
                              : p.settingsCard,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _presetId == preset.id
                                ? p.accent
                                : p.divider,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: preset.canvas ?? p.chatCanvas,
                                shape: BoxShape.circle,
                                border: Border.all(color: p.divider),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              preset.name,
                              style: TextStyle(
                                color: _presetId == preset.id
                                    ? p.accent
                                    : p.textPrimary,
                                fontSize: 12.2,
                                fontWeight: _presetId == preset.id
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'palette',
              title: 'Show Wallpaper Pattern',
              switchValue: _showPattern,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) => setState(() => _showPattern = v),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                if (hasOverride) ...<Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Use Global',
                      onTap: _resetToGlobal,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Apply Wallpaper',
                    onTap: _applyOverride,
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

class PopoutChatPane extends StatefulWidget {
  const PopoutChatPane({
    super.key,
    required this.store,
    required this.peerId,
  });

  final ChatStore store;
  final int peerId;

  @override
  State<PopoutChatPane> createState() => _PopoutChatPaneState();
}

class _PopoutChatPaneState extends State<PopoutChatPane> {
  final TextEditingController _quickReplyController = TextEditingController();

  @override
  void dispose() {
    _quickReplyController.dispose();
    super.dispose();
  }

  void _sendQuickReply() {
    final text = _quickReplyController.text.trim();
    if (text.isEmpty || widget.peerId == 0) {
      return;
    }
    widget.store.bridge.sendText(widget.peerId, text);
    _quickReplyController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    DialogItem? dialog;
    for (final d in store.dialogs) {
      if (d.peerId == widget.peerId) {
        dialog = d;
        break;
      }
    }
    final title = dialog?.title.isNotEmpty == true
        ? dialog!.title
        : 'Chat ${widget.peerId}';
    final wp = _resolveWallpaperForPeer(cfg, store.coreSettings, widget.peerId);

    return Container(
      decoration: BoxDecoration(
        color: p.windowBg,
        border: Border(left: BorderSide(color: p.divider)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fill(
            child: ChatWallpaper(
              palette: p,
              showPattern: wp.showPattern,
              patternIntensity: wp.intensity,
              presetId: wp.presetId,
              customWallpaperPath: wp.customPath,
            ),
          ),
          Column(
            children: <Widget>[
              Container(
                height: ExteraTokens.topBarHeight,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: p.headerBg.withValues(alpha: 0.92),
                  border: Border(bottom: BorderSide(color: p.divider)),
                ),
                child: Row(
                  children: <Widget>[
                    if (dialog != null)
                      TickerMode(
                        enabled: store.coreSettings
                            .isAnimationEnabled(PowerSavingBits.chatUserpics),
                        child: PeerAvatar(
                          size: 32,
                          colorIndex: dialog.colorIndex,
                          initials: dialog.initials,
                          avatarCorners: cfg.avatarCorners,
                          store: store,
                          peerId: dialog.peerId,
                          hasAvatar: dialog.hasAvatar,
                        ),
                      ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          Text(
                            'Split Pane',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w500,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message: 'Open in Main Pane',
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            store.openChat(widget.peerId);
                            store.closePopoutChat();
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: SolarIcon(
                              'external',
                              size: 16,
                              color: p.iconPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Tooltip(
                      message: 'Close Split Pane',
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: store.closePopoutChat,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: SolarIcon(
                              'close',
                              size: 16,
                              color: p.iconSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(14),
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: p.inBubble.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: p.divider),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Text(
                                'Latest Message',
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 11.8,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const Spacer(),
                              if (dialog != null && dialog.unreadCount > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${dialog.unreadCount} unread',
                                    style: TextStyle(
                                      color: p.onAccent,
                                      fontSize: 10.8,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: ff,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            (dialog?.lastPreview.isNotEmpty == true)
                                ? dialog!.lastPreview
                                : 'No recent message preview.',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.5,
                              height: 1.4,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          icon: 'chat_bubble',
                          label: 'Open Chat',
                          onTap: () {
                            store.openChat(widget.peerId);
                            store.closePopoutChat();
                          },
                        ),
                        if (dialog != null)
                          ExteraTonalButton(
                            palette: p,
                            fontFamily: ff,
                            icon: dialog.isMuted ? 'unmute' : 'mute',
                            label: dialog.isMuted ? 'Unmute' : 'Mute',
                            onTap: () => store.setPeerMuted(
                              widget.peerId,
                              !dialog!.isMuted,
                            ),
                          ),
                        if (dialog != null && dialog.unreadCount > 0)
                          ExteraTonalButton(
                            palette: p,
                            fontFamily: ff,
                            icon: 'check_double',
                            label: 'Mark Read',
                            onTap: () =>
                                store.markPeerReadExplicit(widget.peerId),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                decoration: BoxDecoration(
                  color: p.composerBg.withValues(alpha: 0.94),
                  border: Border(top: BorderSide(color: p.divider)),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTextField(
                        controller: _quickReplyController,
                        palette: p,
                        hintText: 'Quick message...',
                        fontFamily: ff,
                        onSubmitted: (_) => _sendQuickReply(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: _sendQuickReply,
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: p.accent,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: SolarIcon(
                            'send',
                            size: 17,
                            color: p.onAccent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
