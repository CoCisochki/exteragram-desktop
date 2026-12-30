import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../data/apple_emoji_catalog.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../services/currency_converter_service.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/telegram_deeplinks.dart';
import '../utils/url_launcher.dart';
import 'animated_custom_emoji.dart';
import 'animated_media_frame.dart';
import 'apple_emoji_atlas.dart';
import 'bubbles/bubble_gift_card.dart';
import 'bubbles/bubble_media.dart';
import 'bubbles/bubble_meta.dart';
import 'bubbles/bubble_rich_cards.dart';
import 'bubbles/inline_meta_layout.dart';
import 'bubbles/poll_bubble.dart';
import 'edit_history_modal.dart';
import 'extera_settings_modal.dart';
import 'forward_picker_dialog.dart';
import 'glass_surface.dart';
import 'instant_view_modal.dart';
import 'message_context_menu.dart';
import 'mini_app_launcher.dart';
import 'peer_avatar.dart';
import 'peer_badges_row.dart';
import 'profile_modal.dart';
import 'solar_icon.dart';
import 'sticker_pack_preview_modal.dart';

part 'message_bubble_parts/message_bubble_save_and_actions.dart';
part 'message_bubble_parts/message_bubble_layout_and_segments.dart';
part 'message_bubble_parts/message_bubble_chrome.dart';
part 'message_bubble_parts/message_bubble_core.dart';
part 'message_bubble_parts/message_bubble_content_blocks.dart';
part 'message_bubble_parts/message_bubble_special_blocks.dart';
part 'message_bubble_parts/message_bubble_rich_text.dart';
part 'message_bubble_parts/message_bubble_aux_widgets.dart';
part 'message_bubble_parts/message_bubble_effects_widgets.dart';

class MessageBubble extends StatefulWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isFirstInGroup,
    required this.isLastInGroup,
    required this.isGroup,
    this.isChannel = false,
    required this.palette,
    required this.store,
    required this.onReply,
    required this.onOpenPhoto,
    this.searchHighlight = '',
    this.selected = false,
    this.selectionMode = false,
    this.onToggleSelect,
    this.onJumpToReply,
    this.onSwitchInline,
  });

  final ChatMessage message;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool isGroup;
  final bool isChannel;
  final ExteraPalette palette;
  final ChatStore store;
  final VoidCallback onReply;
  final VoidCallback onOpenPhoto;
  final String searchHighlight;
  final bool selected;
  final bool selectionMode;
  final VoidCallback? onToggleSelect;
  final ValueChanged<int>? onJumpToReply;
  final ValueChanged<String>? onSwitchInline;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

sealed class _MessageSegment {
  const _MessageSegment(this.start, this.end);

  final int start;
  final int end;
}

class _TextSegment extends _MessageSegment {
  const _TextSegment(super.start, super.end);
}

class _BlockquoteSegment extends _MessageSegment {
  const _BlockquoteSegment(
    super.start,
    super.end, {
    required this.entityIndex,
    required this.expandable,
  });

  final int entityIndex;
  final bool expandable;
}

class _CodeBlockSegment extends _MessageSegment {
  const _CodeBlockSegment(
    super.start,
    super.end, {
    required this.entityIndex,
    required this.language,
  });

  final int entityIndex;
  final String language;
}

class _MessageBubbleState extends State<MessageBubble>
    with TickerProviderStateMixin {
  static const double _kInnerGroupedRadius = 5.0;
  static const int _kMaxSeenMessageKeys = 2400;
  static const int _kMaxTrackedPeers = 64;
  static final LinkedHashSet<String> _seenMessageKeys =
      LinkedHashSet<String>();
  static final LinkedHashSet<String> _playedEffectKeys =
      LinkedHashSet<String>();
  static bool _requestedAvailableEffects = false;
  static final LinkedHashMap<int, int> _peerNewestMsgId =
      LinkedHashMap<int, int>();

  final GlobalKey _bubbleKey = GlobalKey();
  final Set<int> _revealedSpoilers = <int>{};
  final Set<int> _expandedBlockquotes = <int>{};
  final Set<int> _copiedCodeBlocks = <int>{};
  final Map<int, Timer> _copyResetTimers = <int, Timer>{};
  final Map<Object, TapGestureRecognizer> _recognizerCache =
      <Object, TapGestureRecognizer>{};
  Object? _recognizerCacheKey;
  int? _hoveredLinkEntityIndex;
  int _spoilerGeneration = 0;
  int _effectBurstSeq = 0;
  String _selectedText = '';
  double _swipeRawDx = 0.0;
  double _swipeOffset = 0.0;
  bool _swipeThresholdHit = false;
  late final AnimationController _enterCtrl;
  late final AnimationController _swipeCtrl;

  static final LinkedHashMap<Object, double> _metaReserveCache =
      LinkedHashMap<Object, double>();
  static final LinkedHashMap<(String, TextStyle), double> _lastLineWidthCache =
      LinkedHashMap<(String, TextStyle), double>();

  int _segPeerId = 0;
  int _segMsgId = 0;
  String? _segText;
  int _segEditDate = -1;
  int _segEntitiesFp = -1;
  List<_MessageSegment> _cachedSegments = const <_MessageSegment>[];

  OverlayEntry? _currencyTooltipEntry;
  bool _currencyListening = false;

  Object? _spanCacheKey;
  final Map<String, TextSpan> _cachedSliceSpans = <String, TextSpan>{};

  static void _recordSeenKey(String key) {
    if (_seenMessageKeys.contains(key)) {
      return;
    }
    while (_seenMessageKeys.length >= _kMaxSeenMessageKeys) {
      _seenMessageKeys.remove(_seenMessageKeys.first);
    }
    _seenMessageKeys.add(key);
  }

  static void _recordPeerNewest(int peerId, int msgId) {
    if (msgId <= 0) {
      return;
    }
    final prev = _peerNewestMsgId[peerId];
    if (prev == null || msgId > prev) {
      _peerNewestMsgId.remove(peerId);
      while (_peerNewestMsgId.length >= _kMaxTrackedPeers) {
        _peerNewestMsgId.remove(_peerNewestMsgId.keys.first);
      }
      _peerNewestMsgId[peerId] = msgId;
    }
  }

  void _evaluateEntranceAnimation({required bool initial}) {
    final msg = widget.message;
    final key = '${msg.peerId}:${msg.msgId}';
    if (!_peerNewestMsgId.containsKey(msg.peerId)) {
      final loaded = widget.store.messages;
      final isInitialBatch = loaded.length > 1 ||
          (loaded.length == 1 && msg.msgId > 0 && !msg.isOut);
      if (isInitialBatch) {
        for (final m in loaded) {
          _recordSeenKey('${m.peerId}:${m.msgId}');
          _recordPeerNewest(m.peerId, m.msgId);
        }
      }
    }

    final alreadySeen = _seenMessageKeys.contains(key);
    final newest = _peerNewestMsgId[msg.peerId];
    final shouldAnimate = !alreadySeen &&
        (msg.msgId < 0 || newest == null || msg.msgId > newest);

    _recordSeenKey(key);
    _recordPeerNewest(msg.peerId, msg.msgId);

    if (msg.effectId != 0) {
      if (!_requestedAvailableEffects && widget.store.availableEffects.isEmpty) {
        _requestedAvailableEffects = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            widget.store.loadAvailableEffects();
          }
        });
      }
      if (shouldAnimate && !_playedEffectKeys.contains(key)) {
        while (_playedEffectKeys.length >= 1200) {
          _playedEffectKeys.remove(_playedEffectKeys.first);
        }
        _playedEffectKeys.add(key);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() => _effectBurstSeq++);
          }
        });
      }
    }

    // Entrance motion is driven solely by _NewMessageAppear in chat_view to avoid double-easing.
    _enterCtrl.value = 1.0;
  }

  @override
  void initState() {
    super.initState();
    _enterCtrl = AnimationController(
      vsync: this,
      duration: ExteraSprings.snappyDuration,
      value: 1.0,
    );
    _swipeCtrl = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        if (mounted) {
          setState(() => _swipeOffset = _swipeCtrl.value);
        }
      });
    _evaluateEntranceAnimation(initial: true);
    _syncCurrencyListener();
  }

  @override
  void didUpdateWidget(covariant MessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncCurrencyListener();
    if (oldWidget.message.msgId != widget.message.msgId ||
        oldWidget.message.peerId != widget.message.peerId) {
      _dismissCurrencyTooltip();
      _hoveredLinkEntityIndex = null;
      _selectedText = '';
      _revealedSpoilers.clear();
      _spoilerGeneration++;
      _effectBurstSeq = 0;
      _expandedBlockquotes.clear();
      _copiedCodeBlocks.clear();
      _cancelCopyTimers();
      _invalidateSpanCache();
      _swipeCtrl.stop();
      _swipeRawDx = 0.0;
      _swipeOffset = 0.0;
      _swipeThresholdHit = false;
      _evaluateEntranceAnimation(initial: false);
    }
  }

  void _invalidateSpanCache() {
    _spanCacheKey = null;
    _cachedSliceSpans.clear();
    _disposeRecognizers();
  }

  @override
  void dispose() {
    _dismissCurrencyTooltip();
    if (_currencyListening) {
      _currencyListening = false;
      CurrencyConverterService.instance.removeListener(_onCurrencyRatesChanged);
    }
    _enterCtrl.dispose();
    _swipeCtrl.dispose();
    _cachedSliceSpans.clear();
    _disposeRecognizers();
    _cancelCopyTimers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final p = widget.palette;
    final config = widget.store.config;

    if (msg.mediaType == 'gift' && msg.gift != null) {
      return _wrapEntranceAnimation(
        _wrapDeletedOpacity(
          msg,
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Center(
              child: KeyedSubtree(
                key: _bubbleKey,
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) {
                    if (event.kind == PointerDeviceKind.mouse &&
                        (event.buttons & kSecondaryMouseButton) != 0) {
                      _openContextMenuAt(event.position, config);
                    }
                  },
                  child: widget.selectionMode
                      ? GestureDetector(
                          behavior: HitTestBehavior.deferToChild,
                          onTap: widget.onToggleSelect,
                          child: BubbleGiftCard(
                            message: msg,
                            gift: msg.gift!,
                            palette: p,
                            config: config,
                            store: widget.store,
                            forPreview: false,
                          ),
                        )
                      : BubbleGiftCard(
                          message: msg,
                          gift: msg.gift!,
                          palette: p,
                          config: config,
                          store: widget.store,
                          forPreview: false,
                        ),
                ),
              ),
            ),
          ),
        ),
        isOut: msg.isOut,
      );
    }

    if (msg.isService && msg.giftOfferSlug.isEmpty) {
      return _wrapEntranceAnimation(
        _buildServicePill(msg, p, config),
        isOut: msg.isOut,
      );
    }

    final isOut = msg.isOut;
    final hasGroupAvatar = widget.isGroup && !widget.isChannel && !isOut;
    final tailsEnabled = !config.removeMessageTail;
    final isVideoNote =
        msg.mediaType == 'video_note' || msg.mediaType == 'round';
    final hasTailPad = tailsEnabled &&
        !msg.isSticker &&
        !(isVideoNote && msg.text.isEmpty) &&
        msg.mediaType != 'dice';

    // 1.7px gap between consecutive same-sender bubbles; 6.0px between senders.
    final topPadding = widget.isFirstInGroup ? 3.0 : 0.85;
    final bottomPadding = widget.isLastInGroup ? 3.0 : 0.85;

    final forceLeft = config.desktopLeftAlign &&
        MediaQuery.sizeOf(context).width > 960;
    final alignRight = isOut && !forceLeft;

    Widget buildWithWidth(double rowWidth) {
      final availBubbleW = math.max(
        220.0,
        rowWidth - (hasGroupAvatar ? 38.0 : 0.0) - (hasTailPad ? 8.0 : 0.0),
      );
      final isVisualMedia = msg.mediaType == 'photo' ||
          msg.mediaType == 'gif' ||
          msg.mediaType == 'video';
      final photoPad = config.photoBorder ? 2.0 : 0.0;
      final visualSize = isVisualMedia
          ? computeVisualMediaSize(
              msg.mediaWidth,
              msg.mediaHeight,
              maxWidth: math.min(
                _maxVisualMediaWidth(msg, config, availBubbleW),
                availBubbleW - (photoPad * 2),
              ),
            )
          : null;
      final baseMaxW = _computeBubbleMaxContainerWidth(
        msg,
        config,
        availableWidth: availBubbleW,
        visualSize: visualSize,
      );
      final hasInlineButtons = msg.inlineButtons.isNotEmpty;
      final isCompactInline = hasInlineButtons &&
          (msg.isSticker ||
              isVideoNote ||
              msg.mediaType == 'dice' ||
              (msg.text.length < 160 &&
                  msg.webpageTitle.trim().isEmpty &&
                  msg.webpageSite.trim().isEmpty &&
                  msg.webpageDescription.trim().isEmpty &&
                  msg.webPageThumbDocId == 0 &&
                  msg.todoList == null &&
                  msg.paidMedia == null &&
                  msg.invoiceTitle.isEmpty &&
                  !msg.isGiveaway &&
                  msg.giftOfferSlug.isEmpty));
      final effectiveMaxW = hasInlineButtons
          ? (isCompactInline
              ? math.min(
                  baseMaxW,
                  isVideoNote
                      ? 336.0
                      : ((msg.isSticker || msg.mediaType == 'dice')
                          ? 260.0
                          : 430.0),
                )
              : baseMaxW)
          : baseMaxW;

      final bubbleCore = KeyedSubtree(
        key: _bubbleKey,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            if (event.kind == PointerDeviceKind.mouse &&
                (event.buttons & kSecondaryMouseButton) != 0) {
              _openContextMenuAt(event.position, config);
            }
          },
          child: () {
            final core = _buildBubbleCore(
              config,
              forPreview: false,
              availableWidth: availBubbleW,
              maxWidthOverride: hasInlineButtons ? effectiveMaxW : null,
            );
            return widget.selectionMode
                ? GestureDetector(
                    behavior: HitTestBehavior.deferToChild,
                    onTap: widget.onToggleSelect,
                    child: core,
                  )
                : core;
          }(),
        ),
      );

      final Widget bubbleWithButtons;
      if (hasInlineButtons) {
        final intrinsicUnsafe =
            msg.mediaType == 'voice' || msg.mediaType == 'audio' || isVideoNote;
        final strip = Padding(
          padding: EdgeInsets.only(
            top: 4,
            left: hasTailPad && !isOut ? 8.0 : 0.0,
            right: hasTailPad && isOut ? 8.0 : 0.0,
          ),
          child: InlineButtonsStrip(
            rows: msg.inlineButtons,
            store: widget.store,
            chatPeerId: msg.peerId,
            botPeerId: msg.viaBotId != 0
                ? msg.viaBotId
                : (msg.fromId != 0 ? msg.fromId : msg.peerId),
            msgId: msg.msgId,
            palette: p,
            fontFamily: ExteraTypography.fontFamily(config.fontMode),
            onSwitchInline: widget.onSwitchInline,
          ),
        );
        if (intrinsicUnsafe) {
          bubbleWithButtons = ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.min(effectiveMaxW, 340.0) + (hasTailPad ? 8.0 : 0.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                bubbleCore,
                strip,
              ],
            ),
          );
        } else {
          bubbleWithButtons = ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: effectiveMaxW + (hasTailPad ? 8.0 : 0.0),
            ),
            child: IntrinsicWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  bubbleCore,
                  strip,
                ],
              ),
            ),
          );
        }
      } else {
        bubbleWithButtons = bubbleCore;
      }

      return Align(
        alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
        child: hasGroupAvatar
            ? Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  SelectionContainer.disabled(
                    child: SizedBox(
                      width: 38,
                      child: widget.isLastInGroup
                          ? Align(
                              alignment: Alignment.bottomLeft,
                              child: MouseRegion(
                                cursor: msg.fromId != 0
                                    ? SystemMouseCursors.click
                                    : MouseCursor.defer,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: msg.fromId != 0
                                      ? () => showPeerProfileModal(
                                            context,
                                            widget.store,
                                            peerId: msg.fromId,
                                          )
                                      : null,
                                  child: PeerAvatar(
                                    size: 32,
                                    colorIndex: msg.fromColorIndex,
                                    initials: _initialsFor(msg.fromName),
                                    store: widget.store,
                                    peerId: msg.fromId,
                                    hasAvatar: msg.fromHasAvatar,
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
      );
    }

    final Widget alignedContent = LayoutBuilder(
      builder: (context, constraints) => buildWithWidth(
        constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width,
      ),
    );

    final Widget contentWithSwipe = _wrapSwipeAction(
      config: config,
      p: p,
      msg: msg,
      child: alignedContent,
    );

    if (!widget.selected && !widget.selectionMode) {
      return _wrapEntranceAnimation(
        Padding(
          padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
          child: contentWithSwipe,
        ),
        isOut: isOut,
      );
    }

    final animDuration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 180,
      standardMs: 120,
    );

    return _wrapEntranceAnimation(
      GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.selectionMode ? widget.onToggleSelect : null,
        child: AnimatedContainer(
          duration: animDuration,
          curve: Material3Tokens.curveFor(config.transitionMode),
          padding: EdgeInsets.fromLTRB(6, topPadding, 6, bottomPadding),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accent.withValues(alpha: p.isDark ? 0.16 : 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              _buildSelectionIndicator(p, config),
              Expanded(child: alignedContent),
            ],
          ),
        ),
      ),
      isOut: isOut,
    );
  }

  static const double _kSwipeTriggerThreshold = 46.0;
  static const double _kSwipeMaxOffset = 72.0;

  static bool _isPureCustomEmoji(ChatMessage msg) {
    if (msg.entities.isEmpty || msg.entities.length > 3) {
      return false;
    }
    final text = msg.text;
    final len = text.length;
    if (len == 0) {
      return false;
    }
    final ranges = <({int start, int end})>[];
    for (final e in msg.entities) {
      if (e.type != 'custom_emoji' || parseUint64Id(e.data) == 0) {
        return false;
      }
      final s = e.offset.clamp(0, len);
      final end = (e.offset + e.length).clamp(0, len);
      if (end > s) {
        ranges.add((start: s, end: end));
      }
    }
    if (ranges.isEmpty) {
      return false;
    }
    ranges.sort((a, b) => a.start.compareTo(b.start));
    final merged = <({int start, int end})>[ranges.first];
    for (var i = 1; i < ranges.length; i++) {
      final last = merged.last;
      final cur = ranges[i];
      if (cur.start <= last.end) {
        if (cur.end > last.end) {
          merged[merged.length - 1] = (start: last.start, end: cur.end);
        }
      } else {
        merged.add(cur);
      }
    }
    var rangeIdx = 0;
    var hasNonSpace = false;
    final wsRe = RegExp(r'\s');
    for (var i = 0; i < len; i++) {
      while (rangeIdx < merged.length && merged[rangeIdx].end <= i) {
        rangeIdx++;
      }
      final covered = rangeIdx < merged.length &&
          i >= merged[rangeIdx].start &&
          i < merged[rangeIdx].end;
      if (covered) {
        hasNonSpace = true;
        continue;
      }
      if (!wsRe.hasMatch(text[i])) {
        return false;
      }
    }
    return hasNonSpace;
  }

  static bool _isPureLargeEmoji(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > 96) {
      return false;
    }
    var count = 0;
    for (final cluster in trimmed.characters) {
      if (cluster.trim().isEmpty) {
        continue;
      }
      final key = normalizeAppleEmojiKey(cluster);
      if (kAppleEmojiIndex.containsKey(key)) {
        count++;
        if (count > 3) {
          return false;
        }
        continue;
      }
      final hasEmojiRune = cluster.runes.any(
        (r) =>
            (r >= 0x1F300 && r <= 0x1FAFF) ||
            (r >= 0x2600 && r <= 0x27BF),
      );
      if (!hasEmojiRune) {
        return false;
      }
      count++;
      if (count > 3) {
        return false;
      }
    }
    return count >= 1 && count <= 3;
  }

  void _setState(VoidCallback fn) => setState(fn);
}
