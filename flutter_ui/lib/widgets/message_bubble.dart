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

const Set<String> _kBubbleDownloadableTypes = <String>{
  'photo',
  'video',
  'video_note',
  'round',
  'gif',
  'voice',
  'audio',
  'file',
  'document',
  'sticker',
  'sticker_webp',
  'sticker_tgs',
  'sticker_webm',
};

String _suggestMediaFilename(ChatMessage msg) {
  if (msg.fileName.trim().isNotEmpty) {
    return msg.fileName.trim();
  }
  switch (msg.mediaType) {
    case 'photo':
      return 'photo_${msg.msgId}.jpg';
    case 'video':
    case 'video_note':
    case 'round':
      return 'video_${msg.msgId}.mp4';
    case 'gif':
      return 'animation_${msg.msgId}.mp4';
    case 'voice':
      return 'voice_${msg.msgId}.ogg';
    case 'audio':
      return 'audio_${msg.msgId}.mp3';
    case 'sticker':
    case 'sticker_webp':
      return 'sticker_${msg.msgId}.webp';
    case 'sticker_tgs':
      return 'sticker_${msg.msgId}.tgs';
    case 'sticker_webm':
      return 'sticker_${msg.msgId}.webm';
    default:
      return 'file_${msg.msgId}';
  }
}

void saveMessageMediaWithPrompt(ChatStore store, ChatMessage msg) {
  if (msg.peerId == 0 || msg.msgId <= 0) {
    return;
  }
  if (!store.coreSettings.askDownloadPath) {
    store.saveMediaToDownloads(msg);
    store.showToast('Saving to Downloads…');
    return;
  }
  final reqId = DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;
  late final VoidCallback listener;
  Timer? timeout;
  listener = () {
    final payload = store.savePathPickedNotifier.value;
    if (payload == null) {
      return;
    }
    final pickedId = (payload['requestId'] as num?)?.toInt() ?? -1;
    if (pickedId != reqId) {
      return;
    }
    store.savePathPickedNotifier.removeListener(listener);
    timeout?.cancel();
    final destPath = (payload['path'] as String? ?? '').trim();
    if (destPath.isNotEmpty) {
      store.saveMediaToPath(msg.peerId, msg.msgId, destPath);
    }
  };
  timeout = Timer(const Duration(minutes: 5), () {
    store.savePathPickedNotifier.removeListener(listener);
  });
  store.savePathPickedNotifier.addListener(listener);
  store.pickSavePath(reqId, suggestedName: _suggestMediaFilename(msg));
}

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
  int _segEntitiesLen = -1;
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

    if (shouldAnimate) {
      _enterCtrl.value = 0.0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        if (ExteraMotion.animationsEnabled(context)) {
          _enterCtrl.forward(from: 0.0);
        } else {
          _enterCtrl.value = 1.0;
        }
      });
    } else if (initial || _enterCtrl.value < 1.0) {
      _enterCtrl.value = 1.0;
    }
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

  void _syncCurrencyListener() {
    final shouldListen = widget.message.text.isNotEmpty;
    if (shouldListen && !_currencyListening) {
      _currencyListening = true;
      CurrencyConverterService.instance.addListener(_onCurrencyRatesChanged);
    } else if (!shouldListen && _currencyListening) {
      _currencyListening = false;
      CurrencyConverterService.instance.removeListener(_onCurrencyRatesChanged);
    }
  }

  void _onCurrencyRatesChanged() {
    if (!mounted) {
      return;
    }
    final cfg = widget.store.config;
    if (cfg.inlineCurrencyEnabled && cfg.inlineHighlightMessages) {
      _invalidateSpanCache();
      setState(() {});
    }
  }

  void _dismissCurrencyTooltip() {
    _currencyTooltipEntry?.remove();
    _currencyTooltipEntry = null;
  }

  void _showCurrencyTooltip(Rect anchorRect, CurrencyMatch match) {
    _dismissCurrencyTooltip();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      return;
    }
    final p = widget.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;
    final screen = MediaQuery.sizeOf(context);
    final copyVal =
        match.formattedResult.replaceFirst(RegExp(r'^≈\s*'), '').trim();

    const approxHeight = 40.0;
    final showAbove = anchorRect.top > approxHeight + 20.0;
    final top = showAbove
        ? (anchorRect.top - approxHeight - 6.0)
        : (anchorRect.bottom + 6.0);
    final centerX = anchorRect.center.dx.clamp(96.0, screen.width - 96.0);

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayCtx) => Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _dismissCurrencyTooltip,
              onSecondaryTap: _dismissCurrencyTooltip,
            ),
          ),
          Positioned(
            left: (centerX - 140.0).clamp(12.0, screen.width - 292.0),
            top: top.clamp(12.0, screen.height - approxHeight - 12.0),
            width: 280.0,
            child: Align(
              alignment:
                  showAbove ? Alignment.bottomCenter : Alignment.topCenter,
              child: Material(
                type: MaterialType.transparency,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: copyVal));
                      widget.store.showToast('Copied $copyVal');
                      _dismissCurrencyTooltip();
                    },
                    child: GlassSurface(
                      palette: p,
                      baseColor: p.elevatedBg,
                      surfaceStyle: surfaceStyle,
                      outlineStyle: outlineStyle,
                      borderRadius: BorderRadius.circular(14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SolarIcon(
                            'filter_money',
                            size: 14.5,
                            color: p.accent,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              match.formattedResult,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13.0,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SolarIcon(
                            'copy',
                            size: 13.5,
                            color: p.accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    _currencyTooltipEntry = entry;
    overlay.insert(entry);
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

  void _disposeRecognizers() {
    for (final recognizer in _recognizerCache.values) {
      recognizer.dispose();
    }
    _recognizerCache.clear();
    _recognizerCacheKey = null;
  }

  void _cancelCopyTimers() {
    for (final timer in _copyResetTimers.values) {
      timer.cancel();
    }
    _copyResetTimers.clear();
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

  void _openContextMenuAt(Offset globalPosition, ExteraConfig config) {
    final msg = widget.message;
    if ((msg.isService && msg.mediaType != 'gift') ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    Rect? bubbleRect;
    final renderObj = _bubbleKey.currentContext?.findRenderObject();
    if (renderObj is RenderBox && renderObj.hasSize) {
      final origin = renderObj.localToGlobal(Offset.zero);
      bubbleRect = origin & renderObj.size;
    }

    final previewWidget = (msg.mediaType == 'gift' && msg.gift != null)
        ? BubbleGiftCard(
            message: msg,
            gift: msg.gift!,
            palette: widget.palette,
            config: config,
            store: widget.store,
            forPreview: true,
          )
        : _buildBubbleCore(config, forPreview: true);

    final isPinned = widget.store
        .pinnedMessagesFor(msg.peerId, topicRootId: msg.topicRootId)
        .any((m) => m.msgId == msg.msgId);

    showMessageContextMenu(
      context: context,
      globalPosition: globalPosition,
      bubbleRect: bubbleRect,
      bubblePreview: previewWidget,
      message: msg,
      store: widget.store,
      onReply: widget.onReply,
      onEdit: (msg.canEdit || msg.isOut) &&
              (!msg.isService || msg.mediaType == 'gift')
          ? () => widget.store.setEditingMessage(msg)
          : null,
      onForward: () => showForwardPickerDialog(context, widget.store, msg),
      onPin: () => widget.store.pinMessage(msg, unpin: isPinned),
      onReact: (emoji) => widget.store.toggleReaction(msg, emoji),
      onTranslate: (widget.store.coreSettings.translateButtonEnabled &&
              msg.text.isNotEmpty)
          ? () => widget.store.translateMessage(msg)
          : null,
      onSaveToDownloads: _kBubbleDownloadableTypes.contains(msg.mediaType)
          ? () => saveMessageMediaWithPrompt(widget.store, msg)
          : null,
      onEditHistory: msg.editHistoryCount > 0
          ? () => showEditHistoryModal(context, widget.store, msg)
          : null,
      selectedText: _selectedText,
    );
  }

  BorderRadius _bubbleBorderRadius(
    ExteraConfig config,
    bool isOut,
    bool hasTail,
  ) {
    final outerValue = config.bubbleRadius;
    final joinedValue = math.min(_kInnerGroupedRadius, outerValue);
    final outer = Radius.circular(outerValue);
    final joined = Radius.circular(joinedValue);
    final senderBottom = hasTail
        ? Radius.zero
        : (widget.isLastInGroup ? outer : joined);

    if (isOut) {
      return BorderRadius.only(
        topLeft: outer,
        bottomLeft: outer,
        topRight: widget.isFirstInGroup ? outer : joined,
        bottomRight: senderBottom,
      );
    }
    return BorderRadius.only(
      topRight: outer,
      bottomRight: outer,
      topLeft: widget.isFirstInGroup ? outer : joined,
      bottomLeft: senderBottom,
    );
  }

  double _computeMetaReserveWidth(
    ExteraConfig config,
    ChatMessage msg, {
    bool hasCommentsFooter = false,
  }) {
    final timeStr = formatBubbleTime(msg.date, config.formatTimeWithSeconds);
    final hasHistory = msg.editHistoryCount > 0;
    final hasEdit = msg.editDate > 0;
    final showMetaReplies = msg.repliesCount > 0 && !hasCommentsFooter;
    final showMetaStars = msg.starsPaid > 0;
    final cacheKey = (
      config.fontMode,
      config.formatTimeWithSeconds,
      config.replaceEditedWithIcon,
      config.disableNumberRounding,
      msg.isOut,
      msg.isDeletedLocally,
      hasHistory,
      hasEdit,
      timeStr.length,
      msg.viewsCount,
      msg.postAuthor.length,
      msg.effectId != 0,
      showMetaReplies ? msg.repliesCount : 0,
      msg.starsPaid,
    );
    final cached = _metaReserveCache[cacheKey];
    if (cached != null) {
      return cached;
    }
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final metaStyle = TextStyle(
      fontSize: 11.2,
      fontWeight: FontWeight.w500,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    final timePainter = TextPainter(
      text: TextSpan(text: timeStr, style: metaStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    var width = 8.0;
    try {
      width += timePainter.width;
    } finally {
      timePainter.dispose();
    }
    if (msg.isOut) {
      width += 17.5;
    }
    if (msg.isDeletedLocally) {
      final delPainter = TextPainter(
        text: TextSpan(
          text: 'deleted',
          style: metaStyle.copyWith(fontSize: 10.8),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      try {
        width += delPainter.width + 18.5;
      } finally {
        delPainter.dispose();
      }
    }
    if (hasHistory) {
      width += 30.0;
    }
    if (msg.viewsCount > 0) {
      final vStr = formatCompactViews(
        msg.viewsCount,
        config.disableNumberRounding,
      );
      final vp = TextPainter(
        text: TextSpan(text: vStr, style: metaStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      try {
        width += vp.width + 19.5;
      } finally {
        vp.dispose();
      }
    }
    if (msg.postAuthor.isNotEmpty) {
      width += math.min(96.0, msg.postAuthor.length * 6.5 + 8.0);
    }
    if (hasEdit) {
      if (config.replaceEditedWithIcon) {
        width += 15.0;
      } else {
        final editPainter = TextPainter(
          text: TextSpan(text: 'edited', style: metaStyle),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        try {
          width += editPainter.width + 4.0;
        } finally {
          editPainter.dispose();
        }
      }
    }
    if (msg.effectId != 0) {
      width += 22.0;
    }
    if (showMetaReplies) {
      final rp = TextPainter(
        text: TextSpan(text: '${msg.repliesCount}', style: metaStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      try {
        width += rp.width + 18.0;
      } finally {
        rp.dispose();
      }
    }
    if (showMetaStars) {
      final sp = TextPainter(
        text: TextSpan(text: '${msg.starsPaid}', style: metaStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      try {
        width += sp.width + 18.0;
      } finally {
        sp.dispose();
      }
    }
    final result = width.ceilToDouble();
    while (_metaReserveCache.length >= 128) {
      _metaReserveCache.remove(_metaReserveCache.keys.first);
    }
    _metaReserveCache[cacheKey] = result;
    return result;
  }

  double? _measureLastLineIntrinsicWidth(
    String textSlice,
    TextStyle textStyle,
  ) {
    final nl = textSlice.lastIndexOf('\n');
    if (nl < 0) {
      return null;
    }
    final lastLine = textSlice.substring(nl + 1);
    if (lastLine.isEmpty) {
      return 0.0;
    }
    final cacheKey = (lastLine, textStyle);
    final cached = _lastLineWidthCache.remove(cacheKey);
    if (cached != null) {
      _lastLineWidthCache[cacheKey] = cached;
      return cached;
    }
    final painter = TextPainter(
      text: TextSpan(text: lastLine, style: textStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    try {
      final width = painter.width;
      while (_lastLineWidthCache.length >= 256) {
        _lastLineWidthCache.remove(_lastLineWidthCache.keys.first);
      }
      _lastLineWidthCache[cacheKey] = width;
      return width;
    } finally {
      painter.dispose();
    }
  }

  List<_MessageSegment> _segmentMessage(ChatMessage msg) {
    final text = msg.text;
    if (text.isEmpty) {
      return const <_MessageSegment>[];
    }

    final candidates = <({
      int entityIndex,
      int start,
      int end,
      String kind,
      String data,
    })>[];

    for (var i = 0; i < msg.entities.length; i++) {
      final e = msg.entities[i];
      final start = e.offset.clamp(0, text.length);
      final end = (e.offset + e.length).clamp(0, text.length);
      if (end <= start) {
        continue;
      }
      if (e.type == 'blockquote' || e.type == 'expandable_blockquote') {
        candidates.add((
          entityIndex: i,
          start: start,
          end: end,
          kind: e.type,
          data: e.data,
        ));
      } else if (e.type == 'pre' ||
          (e.type == 'code' && text.substring(start, end).contains('\n'))) {
        candidates.add((
          entityIndex: i,
          start: start,
          end: end,
          kind: 'pre',
          data: e.data,
        ));
      }
    }

    if (candidates.isEmpty) {
      final trimmedEnd = _trimTrailingNewlinesEnd(text, 0, text.length);
      if (trimmedEnd <= 0) {
        return <_MessageSegment>[_TextSegment(0, text.length)];
      }
      return <_MessageSegment>[_TextSegment(0, trimmedEnd)];
    }

    candidates.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) {
        return byStart;
      }
      return b.end.compareTo(a.end);
    });

    final blocks = <({
      int entityIndex,
      int start,
      int end,
      String kind,
      String data,
    })>[];
    var occupiedEnd = 0;
    for (final c in candidates) {
      if (c.start >= occupiedEnd) {
        blocks.add(c);
        occupiedEnd = c.end;
      }
    }

    final segments = <_MessageSegment>[];
    var cursor = 0;
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      if (b.start > cursor) {
        var segStart = cursor;
        var segEnd = b.start;
        if (i > 0) {
          segStart = _trimSingleLeadingNewline(text, segStart, segEnd);
        }
        segEnd = _trimSingleTrailingNewline(text, segStart, segEnd);
        if (segEnd > segStart) {
          segments.add(_TextSegment(segStart, segEnd));
        }
      }

      var bStart = b.start;
      var bEnd = b.end;
      if (b.kind == 'pre') {
        bStart = _trimSingleLeadingNewline(text, bStart, bEnd);
        bEnd = _trimSingleTrailingNewline(text, bStart, bEnd);
        if (bEnd > bStart) {
          segments.add(
            _CodeBlockSegment(
              bStart,
              bEnd,
              entityIndex: b.entityIndex,
              language: b.data,
            ),
          );
        }
      } else {
        bEnd = _trimSingleTrailingNewline(text, bStart, bEnd);
        if (bEnd > bStart) {
          segments.add(
            _BlockquoteSegment(
              bStart,
              bEnd,
              entityIndex: b.entityIndex,
              expandable: b.kind == 'expandable_blockquote' ||
                  b.data == '1' ||
                  b.data == 'collapsed',
            ),
          );
        }
      }
      cursor = b.end;
    }

    if (cursor < text.length) {
      final segStart = _trimSingleLeadingNewline(text, cursor, text.length);
      final segEnd = _trimTrailingNewlinesEnd(text, segStart, text.length);
      if (segEnd > segStart) {
        segments.add(_TextSegment(segStart, segEnd));
      }
    }

    if (segments.isEmpty) {
      return <_MessageSegment>[_TextSegment(0, text.length)];
    }
    return segments;
  }

  int _trimSingleLeadingNewline(String text, int start, int end) {
    var s = start;
    if (s < end && text.codeUnitAt(s) == 0x0D) {
      s++;
    }
    if (s < end && text.codeUnitAt(s) == 0x0A) {
      s++;
    }
    return s;
  }

  int _trimSingleTrailingNewline(String text, int start, int end) {
    var e = end;
    if (e > start && text.codeUnitAt(e - 1) == 0x0A) {
      e--;
    }
    if (e > start && text.codeUnitAt(e - 1) == 0x0D) {
      e--;
    }
    return e;
  }

  int _trimTrailingNewlinesEnd(String text, int start, int end) {
    var e = end;
    while (e > start) {
      final code = text.codeUnitAt(e - 1);
      if (code == 0x0A || code == 0x0D) {
        e--;
      } else {
        break;
      }
    }
    return e;
  }

  Widget _buildServicePill(ChatMessage msg, ExteraPalette p, ExteraConfig config) {
    final isSolid = config.glassSurfaceStyle == GlassSurfaceStyle.solid;
    final radius = BorderRadius.circular(999);
    final bgColor = isSolid
        ? p.serviceBg
        : p.serviceBg.withValues(alpha: p.isDark ? 0.78 : 0.84);

    final serviceStyle = TextStyle(
      color: p.serviceText,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      fontFamily: ExteraTypography.fontFamily(config.fontMode),
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    final Widget pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      color: bgColor,
      child: Text.rich(
        TextSpan(
          children: buildAppleEmojiSpans(
            msg.text,
            style: serviceStyle,
          ),
        ),
        textAlign: TextAlign.center,
      ),
    );

    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: radius,
              child: CustomPaint(
                foregroundPainter: GlassRimPainter(
                  borderRadius: radius,
                  outlineStyle: config.glassOutlineStyle,
                  isDark: p.isDark,
                  topWidth: 0.5,
                  bottomWidth: 0.45,
                ),
                child: IntrinsicWidth(child: pill),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionIndicator(ExteraPalette p, ExteraConfig config) {
    final animDuration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 180,
      standardMs: 120,
    );
    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.only(right: 10),
        child: AnimatedContainer(
          duration: animDuration,
          curve: Material3Tokens.curveFor(config.transitionMode),
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.selected ? p.accent : Colors.transparent,
            border: Border.all(
              color: widget.selected
                  ? p.accent
                  : p.textSecondary.withValues(alpha: 0.55),
              width: 1.6,
            ),
          ),
          child: widget.selected
              ? const SolarIcon('check', size: 12, color: Colors.white)
              : null,
        ),
      ),
    );
  }

  Widget _wrapEntranceAnimation(Widget child, {required bool isOut}) {
    if (_enterCtrl.value >= 1.0 || !ExteraMotion.animationsEnabled(context)) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: _enterCtrl,
      curve: ExteraSprings.snappy,
    );
    return AnimatedBuilder(
      animation: _enterCtrl,
      builder: (context, animChild) {
        final t = curved.value;
        final opacity = (_enterCtrl.value * 1.35).clamp(0.0, 1.0);
        final dy = (1.0 - t) * 14.0;
        final scale = 0.96 + 0.04 * t;
        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(
              scale: scale,
              alignment: isOut ? Alignment.bottomRight : Alignment.bottomLeft,
              child: animChild,
            ),
          ),
        );
      },
      child: child,
    );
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
              maxWidth: math.min(430.0, availBubbleW - (photoPad * 2)),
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
                  (msg.isSticker || isVideoNote || msg.mediaType == 'dice')
                      ? 260.0
                      : 430.0,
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
            msg.mediaType == 'voice' || msg.mediaType == 'audio';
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

  void _snapBackSwipe([double velocityX = 0.0]) {
    _swipeRawDx = 0.0;
    _swipeThresholdHit = false;
    if (!ExteraMotion.animationsEnabled(context)) {
      _swipeCtrl.stop();
      setState(() => _swipeOffset = 0.0);
      return;
    }
    final sim = SpringSimulation(
      const SpringDescription(mass: 1.0, stiffness: 420.0, damping: 28.0),
      _swipeOffset,
      0.0,
      velocityX,
    );
    _swipeCtrl.animateWith(sim);
  }

  Widget _wrapSwipeAction({
    required ExteraConfig config,
    required ExteraPalette p,
    required ChatMessage msg,
    required Widget child,
  }) {
    final action = config.swipeRightAction;
    if (action == 'none' || widget.selectionMode || msg.isService) {
      return child;
    }
    final isForward = action == 'forward';
    final progress = (_swipeOffset.abs() / _kSwipeTriggerThreshold).clamp(0.0, 1.0);
    final triggered = _swipeOffset.abs() >= _kSwipeTriggerThreshold;

    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        HorizontalDragGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<
                HorizontalDragGestureRecognizer>(
          () => HorizontalDragGestureRecognizer(
            supportedDevices: const <PointerDeviceKind>{
              PointerDeviceKind.touch,
              PointerDeviceKind.stylus,
              PointerDeviceKind.trackpad,
            },
          ),
          (HorizontalDragGestureRecognizer instance) {
            instance
              ..onStart = (_) {
                _swipeCtrl.stop();
                _swipeRawDx = _swipeOffset;
              }
              ..onUpdate = (details) {
                _swipeRawDx = math.min(0.0, _swipeRawDx + details.delta.dx);
                final absDx = _swipeRawDx.abs();
                final next = -_kSwipeMaxOffset *
                    (1.0 - math.exp(-absDx / _kSwipeMaxOffset));
                if (next != _swipeOffset) {
                  final hit = next.abs() >= _kSwipeTriggerThreshold;
                  setState(() {
                    _swipeOffset = next;
                    _swipeThresholdHit = hit;
                  });
                }
              }
              ..onEnd = (details) {
                final shouldFire = _swipeThresholdHit ||
                    _swipeOffset.abs() >= _kSwipeTriggerThreshold;
                _snapBackSwipe(details.velocity.pixelsPerSecond.dx);
                if (shouldFire) {
                  if (isForward) {
                    showForwardPickerDialog(context, widget.store, msg);
                  } else {
                    widget.onReply();
                  }
                }
              }
              ..onCancel = () => _snapBackSwipe();
          },
        ),
      },
      child: Stack(
        alignment: Alignment.centerRight,
        children: <Widget>[
          if (_swipeOffset < -2.0)
            Positioned(
              right: 8,
              child: Opacity(
                opacity: progress,
                child: ExteraBouncePop(
                  triggerKey: triggered,
                  peakScale: 1.24,
                  child: Transform.scale(
                    scale: 0.65 + 0.35 * progress,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: triggered ? p.accent : p.serviceBg,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        isForward ? 'forward' : 'reply',
                        size: 16,
                        color: triggered ? p.onAccent : p.serviceText,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_swipeOffset, 0),
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _wrapDeletedOpacity(ChatMessage msg, Widget child) {
    if (!msg.isDeletedLocally) {
      return child;
    }
    return Opacity(
      opacity: 0.82,
      child: child,
    );
  }

  double _computeBubbleMaxContainerWidth(
    ChatMessage msg,
    ExteraConfig config, {
    required double availableWidth,
    required Size? visualSize,
  }) {
    final safeAvail = math.max(220.0, availableWidth);
    final photoPad = config.photoBorder ? 2.0 : 0.0;
    if (visualSize != null) {
      final hasLongCaption = msg.text.length >= 45;
      final target = hasLongCaption
          ? math.max(
              visualSize.width + (photoPad * 2),
              math.min(safeAvail, 430.0),
            )
          : visualSize.width + (photoPad * 2);
      return math.min(safeAvail, math.min(430.0, target));
    }
    final baseMax = config.wideChat ? 760.0 : ExteraTokens.maxBubbleWidth;
    return math.min(safeAvail, baseMax);
  }

  Widget _buildBubbleCore(
    ExteraConfig config, {
    required bool forPreview,
    double availableWidth = 760.0,
    double? maxWidthOverride,
  }) {
    final msg = widget.message;
    if (msg.isSticker) {
      return _wrapDeletedOpacity(
        msg,
        _buildStickerBlock(msg, config, forPreview: forPreview),
      );
    }
    final isVideoNote =
        msg.mediaType == 'video_note' || msg.mediaType == 'round';
    if (isVideoNote && msg.text.isEmpty) {
      return _wrapDeletedOpacity(
        msg,
        _buildVideoNoteBlock(msg, config, forPreview: forPreview),
      );
    }
    if (msg.mediaType == 'dice') {
      return _wrapDeletedOpacity(
        msg,
        _buildDiceBlock(msg, config, forPreview: forPreview),
      );
    }

    final p = widget.palette;
    final core = widget.store.coreSettings;
    final isOut = msg.isOut;
    final textColor = isOut ? p.outText : p.textPrimary;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final isPhoto = msg.mediaType == 'photo';
    final isGif = msg.mediaType == 'gif';
    final isVideo = msg.mediaType == 'video';
    final isVisualMedia = isPhoto || isGif || isVideo;
    final hasWebpageBody = msg.webpageTitle.trim().isNotEmpty ||
        msg.webpageSite.trim().isNotEmpty ||
        msg.webpageDescription.trim().isNotEmpty ||
        msg.webPageThumbDocId != 0;
    final hasWebpage = hasWebpageBody ||
        (msg.webPageHasIv && msg.webpageUrl.trim().isNotEmpty);
    final hasTodo = msg.todoList != null;
    final hasPaidMedia = msg.paidMedia != null;
    final hasFactcheck = msg.factcheckText.isNotEmpty;
    final hasInvoice = msg.invoiceTitle.isNotEmpty;
    final hasGiveaway = msg.isGiveaway;
    final hasGiftOffer = msg.giftOfferSlug.isNotEmpty;
    final translatedText = forPreview
        ? null
        : widget.store.translatedTextFor(msg.peerId, msg.msgId);
    final hasTranslation =
        translatedText != null && translatedText.isNotEmpty;
    final hasText = msg.text.isNotEmpty;
    final hasReactions = msg.reactions.isNotEmpty;
    final hasPaidReactions = msg.paidReactionsCount > 0 ||
        msg.myPaidReactions > 0 ||
        msg.topPaidReactors.isNotEmpty;
    final hasAnyReactions = hasReactions || hasPaidReactions;
    final hasOtherMedia = !isVisualMedia &&
        msg.mediaType != 'none' &&
        msg.mediaType != 'webpage' &&
        !(hasInvoice && msg.mediaType == 'invoice') &&
        !(hasGiveaway &&
            (msg.mediaType == 'giveaway' ||
                msg.mediaType == 'giveaway_results'));
    final hasExtraCards = hasTodo ||
        hasPaidMedia ||
        hasFactcheck ||
        hasInvoice ||
        hasGiveaway ||
        hasGiftOffer;
    final isVisualOnly = isVisualMedia &&
        !hasText &&
        !hasWebpage &&
        !hasTranslation &&
        !hasExtraCards;
    final showSenderName = widget.isGroup &&
        !widget.isChannel &&
        !isOut &&
        widget.isFirstInGroup &&
        msg.fromName.isNotEmpty;
    final showTopicPill = widget.store.activeTopicRootId == 0 &&
        msg.topicTitle.isNotEmpty &&
        !isOut;
    final hasForward = msg.fwdFromName.isNotEmpty;
    final hasReply = msg.replyToMsgId > 0;
    final hasCommentsFooter =
        !forPreview && msg.hasComments && widget.store.activeTopicRootId == 0;
    final hasHeaderAbove =
        showSenderName || showTopicPill || hasForward || hasReply;

    if (!forPreview &&
        core.largeEmoji &&
        !isVisualMedia &&
        !hasOtherMedia &&
        !hasExtraCards &&
        !hasWebpage &&
        !hasTranslation &&
        !hasForward &&
        !showTopicPill &&
        !hasReply &&
        !hasAnyReactions) {
      if (_isPureCustomEmoji(msg)) {
        return _wrapDeletedOpacity(
          msg,
          _buildCustomEmojiBlock(msg, p, config, showSenderName: showSenderName),
        );
      }
      if (msg.entities.isEmpty && _isPureLargeEmoji(msg.text)) {
        return _wrapDeletedOpacity(
          msg,
          _buildLargeEmojiBlock(msg, p, config, showSenderName: showSenderName),
        );
      }
    }

    final showOverlayTimeInBubble = !isVisualOnly;
    final tailsEnabled = !config.removeMessageTail;
    final hasTail = tailsEnabled &&
        widget.isLastInGroup &&
        !(isVisualOnly && !config.photoBorder);

    final metaReserveWidth = _computeMetaReserveWidth(
      config,
      msg,
      hasCommentsFooter: hasCommentsFooter,
    );
    final bubbleRadius = _bubbleBorderRadius(config, isOut, hasTail);
    final photoPad = config.photoBorder ? 2.0 : 0.0;
    final visualSize = isVisualMedia
        ? computeVisualMediaSize(
            msg.mediaWidth,
            msg.mediaHeight,
            maxWidth: math.min(430.0, availableWidth - (photoPad * 2)),
          )
        : null;
    final computedMaxW = _computeBubbleMaxContainerWidth(
      msg,
      config,
      availableWidth: availableWidth,
      visualSize: visualSize,
    );
    final maxContainerWidth = maxWidthOverride != null
        ? math.min(computedMaxW, maxWidthOverride)
        : computedMaxW;
    final maxInnerWidth = maxContainerWidth - 20.0;

    final segments = hasText ? _getOrSegmentMessage(msg) : const <_MessageSegment>[];
    final lastSegmentIsText =
        segments.isNotEmpty && segments.last is _TextSegment;

    final baseInlineMeta = msg.isDeletedLocally
        ? _AyuDeletedInlineMeta(
            message: msg,
            palette: p,
            config: config,
            store: widget.store,
            forPreview: forPreview,
          )
        : BubbleInlineMeta(
            message: msg,
            palette: p,
            config: config,
            store: widget.store,
            forPreview: forPreview,
          );
    final showMetaReplies = msg.repliesCount > 0 && !hasCommentsFooter;
    final showMetaStars = msg.starsPaid > 0;
    final metaAccentColor = isOut ? p.outTime : p.inTime;
    final metaCountStyle = TextStyle(
      color: metaAccentColor,
      fontSize: 11.0,
      fontWeight: FontWeight.w500,
      height: 1.0,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    final effectItem = _resolveMessageEffect(msg);
    final inlineMetaWidget = (msg.effectId != 0 || showMetaReplies || showMetaStars)
        ? SelectionContainer.disabled(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (msg.effectId != 0) ...<Widget>[
                  _MessageEffectBadge(
                    emoji: effectItem?.emoticon ?? '',
                    isOut: isOut,
                    palette: p,
                    animate: !forPreview &&
                        widget.store.coreSettings.isAnimationEnabled(
                          PowerSavingBits.chatEffects,
                        ),
                    onTap: forPreview
                        ? null
                        : () => setState(() => _effectBurstSeq++),
                  ),
                  const SizedBox(width: 4),
                ],
                if (showMetaReplies) ...<Widget>[
                  MouseRegion(
                    cursor: forPreview
                        ? MouseCursor.defer
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: forPreview
                          ? null
                          : () => widget.store.openDiscussion(msg),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SolarIcon(
                              'reply',
                              size: 10.5,
                              color: metaAccentColor,
                            ),
                            const SizedBox(width: 2),
                            Text('${msg.repliesCount}', style: metaCountStyle),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                if (showMetaStars) ...<Widget>[
                  SolarIcon('star', size: 10.5, color: metaAccentColor),
                  const SizedBox(width: 2),
                  Text('${msg.starsPaid}', style: metaCountStyle),
                  const SizedBox(width: 5),
                ],
                baseInlineMeta,
              ],
            ),
          )
        : baseInlineMeta;

    // Inline meta inside BubbleTextWithMeta avoids orphan timestamp wrapping.
    final embedMetaInTranslation = showOverlayTimeInBubble &&
        hasTranslation &&
        !hasWebpage &&
        !hasExtraCards &&
        !hasAnyReactions;
    final embedMetaInLastText = showOverlayTimeInBubble &&
        hasText &&
        !hasTranslation &&
        !hasWebpage &&
        !hasExtraCards &&
        !hasAnyReactions &&
        lastSegmentIsText;
    final isPoll = msg.mediaType == 'poll' && msg.poll != null;
    final renderBottomFlowMeta = showOverlayTimeInBubble &&
        !embedMetaInTranslation &&
        !embedMetaInLastText &&
        !hasAnyReactions &&
        (hasWebpage ||
            hasExtraCards ||
            isPoll ||
            isVideoNote ||
            (hasText && !lastSegmentIsText));
    final usePositionedOverlayMeta = showOverlayTimeInBubble &&
        !embedMetaInTranslation &&
        !embedMetaInLastText &&
        !renderBottomFlowMeta;

    final lightIncomingBorder = !isOut && !p.isDark;
    final showOuterBorder = lightIncomingBorder &&
        !(isVisualOnly && !config.photoBorder && !hasHeaderAbove);

    final Widget bodyStack = Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        IntrinsicWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (hasHeaderAbove)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    7,
                    10,
                    (isVisualMedia ||
                            hasOtherMedia ||
                            hasText ||
                            hasTranslation ||
                            hasWebpage)
                        ? 5
                        : 6,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (showSenderName)
                        _buildSenderHeaderLine(
                          context,
                          msg: msg,
                          p: p,
                          config: config,
                          forPreview: forPreview,
                          bottomPadding: hasReply ? 4 : 0,
                        ),
                      if (showTopicPill)
                        SelectionContainer.disabled(
                          child: Padding(
                            padding: EdgeInsets.only(
                              top: showSenderName ? 3 : 0,
                              bottom: hasReply ? 4 : 1,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: p.accent.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text.rich(
                                  TextSpan(
                                    children: buildAppleEmojiSpans(
                                      '# ${msg.topicTitle}',
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 11.2,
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
                        ),
                      if (hasForward)
                        SelectionContainer.disabled(
                          child: Padding(
                            padding:
                                EdgeInsets.only(bottom: hasReply ? 4 : 2),
                            child: MouseRegion(
                              cursor: !forPreview
                                  ? SystemMouseCursors.click
                                  : MouseCursor.defer,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: !forPreview
                                    ? () {
                                        if (msg.fwdFromPeerId != 0) {
                                          showPeerProfileModal(
                                            context,
                                            widget.store,
                                            peerId: msg.fwdFromPeerId,
                                          );
                                        } else {
                                          widget.store.showToast(
                                            'Sender profile is hidden by privacy settings',
                                          );
                                        }
                                      }
                                    : null,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    SolarIcon(
                                      'forward',
                                      size: 12,
                                      color: isOut
                                          ? Colors.white
                                              .withValues(alpha: 0.85)
                                          : p.accent,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text.rich(
                                        TextSpan(
                                          children: buildAppleEmojiSpans(
                                            'Forwarded from ${msg.fwdFromName}',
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
                        ),
                      if (hasReply)
                        BubbleReplyQuote(
                          message: msg,
                          palette: p,
                          config: config,
                          store: widget.store,
                          textColor: textColor,
                          isOut: isOut,
                          forPreview: forPreview,
                          onTap: widget.onJumpToReply != null
                              ? () => widget.onJumpToReply!(msg.replyToMsgId)
                              : null,
                        ),
                    ],
                  ),
                ),
              if (isVisualMedia && visualSize != null)
                BubbleVisualMediaFrame(
                  message: msg,
                  palette: p,
                  config: config,
                  store: widget.store,
                  textColor: textColor,
                  isOut: isOut,
                  visualSize: visualSize,
                  photoPad: photoPad,
                  bubbleRadius: bubbleRadius,
                  hasHeaderAbove: hasHeaderAbove,
                  hasFooterBelow: hasText ||
                      hasTranslation ||
                      hasWebpage ||
                      hasExtraCards ||
                      hasAnyReactions ||
                      hasCommentsFooter,
                  showTimePill: isVisualOnly,
                  forPreview: forPreview,
                  onOpenPhoto: widget.onOpenPhoto,
                )
              else if (hasOtherMedia)
                _buildStructuredMediaBlock(
                  msg: msg,
                  p: p,
                  config: config,
                  textColor: textColor,
                  isOut: isOut,
                  hasHeaderAbove: hasHeaderAbove,
                  hasFooterBelow: hasText ||
                      hasTranslation ||
                      hasWebpage ||
                      hasExtraCards ||
                      hasAnyReactions ||
                      hasCommentsFooter,
                  metaReserveWidth: metaReserveWidth,
                  forPreview: forPreview,
                ),
              if (hasPaidMedia)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || isVisualMedia || hasOtherMedia) ? 4 : 7,
                    10,
                    (hasText || hasTodo || hasInvoice || hasGiveaway || hasGiftOffer || hasFactcheck || hasTranslation || hasWebpage || hasAnyReactions)
                        ? 5
                        : 6,
                  ),
                  child: BubblePaidMediaCard(
                    message: msg,
                    paidMedia: msg.paidMedia!,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    forPreview: forPreview,
                  ),
                ),
              if (hasInvoice)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || isVisualMedia || hasOtherMedia || hasPaidMedia) ? 4 : 7,
                    10,
                    (hasText || hasTodo || hasGiveaway || hasGiftOffer || hasFactcheck || hasTranslation || hasWebpage || hasAnyReactions)
                        ? 5
                        : 6,
                  ),
                  child: BubbleInvoiceCard(
                    message: msg,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    forPreview: forPreview,
                  ),
                ),
              if (hasGiveaway)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || isVisualMedia || hasOtherMedia || hasPaidMedia || hasInvoice) ? 4 : 7,
                    10,
                    (hasText || hasTodo || hasGiftOffer || hasFactcheck || hasTranslation || hasWebpage || hasAnyReactions)
                        ? 5
                        : 6,
                  ),
                  child: BubbleGiveawayCard(
                    message: msg,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    forPreview: forPreview,
                  ),
                ),
              if (hasGiftOffer)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || isVisualMedia || hasOtherMedia || hasPaidMedia || hasInvoice || hasGiveaway) ? 4 : 7,
                    10,
                    (hasText || hasTodo || hasFactcheck || hasTranslation || hasWebpage || hasAnyReactions)
                        ? 5
                        : 6,
                  ),
                  child: BubbleGiftOfferCard(
                    message: msg,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    forPreview: forPreview,
                  ),
                ),
              if (hasTodo)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || isVisualMedia || hasOtherMedia || hasPaidMedia || hasInvoice || hasGiveaway || hasGiftOffer) ? 4 : 7,
                    10,
                    (hasText || hasFactcheck || hasTranslation || hasWebpage || hasAnyReactions)
                        ? 5
                        : 6,
                  ),
                  child: BubbleTodoListCard(
                    message: msg,
                    todoList: msg.todoList!,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    forPreview: forPreview,
                  ),
                ),
              if (hasText)
                AnimatedSize(
                  duration: ExteraMotion.duration(
                    context,
                    const Duration(milliseconds: 180),
                  ),
                  curve: ExteraSprings.smooth,
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: isVisualMedia
                        ? EdgeInsets.fromLTRB(
                            10,
                            6,
                            10,
                            (hasTranslation || hasWebpage || hasAnyReactions)
                                ? 5
                                : 6,
                          )
                        : EdgeInsets.fromLTRB(
                            10,
                            (hasHeaderAbove || hasOtherMedia || hasPaidMedia || hasInvoice || hasGiveaway || hasGiftOffer || hasTodo) ? 0 : 7,
                            10,
                            (hasTranslation || hasWebpage || hasAnyReactions)
                                ? 5
                                : 6,
                          ),
                    child: Builder(
                      builder: (_) {
                        final segmentsColumn = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            for (var i = 0; i < segments.length; i++) ...<Widget>[
                              if (i > 0) const SizedBox(height: 5),
                              _buildSegmentWidget(
                                msg: msg,
                                segment: segments[i],
                                p: p,
                                config: config,
                                textColor: textColor,
                                isOut: isOut,
                                maxInnerWidth: maxInnerWidth,
                                inlineMeta: (embedMetaInLastText &&
                                        i == segments.length - 1 &&
                                        segments[i] is _TextSegment)
                                    ? inlineMetaWidget
                                    : null,
                                forPreview: forPreview,
                              ),
                            ],
                          ],
                        );
                        if (forPreview) {
                          return segmentsColumn;
                        }
                        return SelectionArea(
                          onSelectionChanged: (content) {
                            _selectedText = content?.plainText ?? '';
                          },
                          contextMenuBuilder: (_, __) =>
                              const SizedBox.shrink(),
                          child: segmentsColumn,
                        );
                      },
                    ),
                  ),
                ),
              if (hasTranslation)
                AnimatedSize(
                  duration: ExteraMotion.duration(
                    context,
                    const Duration(milliseconds: 180),
                  ),
                  curve: ExteraSprings.smooth,
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      10,
                      hasText ? 1 : 6,
                      10,
                      (hasWebpage || hasFactcheck || hasAnyReactions) ? 5 : 6,
                    ),
                    child: BubbleTranslationCard(
                      translatedText: translatedText,
                      palette: p,
                      config: config,
                      textColor: textColor,
                      isOut: isOut,
                      onClear: () => widget.store.clearTranslation(
                        msg.peerId,
                        msg.msgId,
                      ),
                      inlineMeta:
                          embedMetaInTranslation ? inlineMetaWidget : null,
                    ),
                  ),
                ),
              if (hasFactcheck)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || hasText || hasTranslation) ? 2 : 6,
                    10,
                    (hasWebpage || hasAnyReactions) ? 5 : 6,
                  ),
                  child: BubbleFactcheckCard(
                    text: msg.factcheckText,
                    country: msg.factcheckCountry,
                    palette: p,
                    config: config,
                    textColor: textColor,
                    isOut: isOut,
                  ),
                ),
              if (hasWebpage)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove ||
                            isVisualMedia ||
                            hasOtherMedia ||
                            hasText ||
                            hasTranslation)
                        ? 2
                        : 7,
                    10,
                    hasAnyReactions ? 4 : 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (hasWebpageBody)
                        BubbleWebpagePreview(
                          message: msg,
                          palette: p,
                          config: config,
                          store: widget.store,
                          textColor: textColor,
                          isOut: isOut,
                          forPreview: forPreview,
                        ),
                      if (!forPreview &&
                          msg.webPageHasIv &&
                          msg.webpageUrl.trim().isNotEmpty) ...<Widget>[
                        if (hasWebpageBody) const SizedBox(height: 5),
                        SelectionContainer.disabled(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => InstantViewModal.show(
                                context,
                                widget.store,
                                msg.webpageUrl,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: (isOut
                                          ? p.outReplyLine
                                          : p.inReplyLine)
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: (isOut
                                            ? p.outReplyLine
                                            : p.inReplyLine)
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    SolarIcon(
                                      'link',
                                      size: 13,
                                      color: isOut
                                          ? p.outReplyLine
                                          : p.inReplyLine,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'INSTANT VIEW',
                                      style: TextStyle(
                                        color: isOut
                                            ? p.outReplyLine
                                            : p.inReplyLine,
                                        fontSize: 11.2,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.5,
                                        fontFamily: fontFamily,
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
                    ],
                  ),
                ),
              if (renderBottomFlowMeta)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 5),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: inlineMetaWidget,
                  ),
                ),
              if (!hasHeaderAbove &&
                  !isVisualMedia &&
                  !hasOtherMedia &&
                  !hasPaidMedia &&
                  !hasInvoice &&
                  !hasGiveaway &&
                  !hasGiftOffer &&
                  !hasTodo &&
                  !hasText &&
                  !hasTranslation &&
                  !hasFactcheck &&
                  !hasWebpage &&
                  !hasAnyReactions)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    7,
                    metaReserveWidth + 10,
                    7,
                  ),
                  child: Text(
                    'Unsupported message',
                    style: TextStyle(
                      color: isOut ? p.outTime : p.textMuted,
                      fontSize: config.messageFontSize - 0.5,
                      fontStyle: FontStyle.italic,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              if (hasReactions)
                TickerMode(
                  enabled: widget.store.coreSettings
                      .isAnimationEnabled(PowerSavingBits.emojiReactions),
                  child: _AnimatedBubbleReactionsRow(
                    message: msg,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    isVisualOnly: isVisualOnly,
                    metaReserveWidth: metaReserveWidth,
                    forPreview: forPreview,
                    padding: hasPaidReactions
                        ? EdgeInsets.fromLTRB(
                            10,
                            isVisualOnly ? 6 : 4,
                            isVisualOnly ? 10 : metaReserveWidth + 10,
                            4,
                          )
                        : null,
                  ),
                ),
              if (hasPaidReactions)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    hasReactions ? 0 : (isVisualOnly ? 6 : 4),
                    isVisualOnly ? 10 : metaReserveWidth + 10,
                    6,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: BubblePaidReactionPill(
                      message: msg,
                      palette: p,
                      config: config,
                      store: widget.store,
                      textColor: textColor,
                      isOut: isOut,
                      forPreview: forPreview,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (usePositionedOverlayMeta)
          Positioned(
            right: 10,
            bottom: 5,
            child: inlineMetaWidget,
          ),
      ],
    );

    final Widget? commentsFooter = hasCommentsFooter
        ? SelectionContainer.disabled(
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.store.openDiscussion(msg),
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
                          msg.repliesCount > 0
                              ? '${msg.repliesCount} Comments'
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
                            fontFamilyFallback: ExteraTypography.fallbackChain,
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
          )
        : null;

    final bubbleContainer = RepaintBoundary(
      child: Container(
        constraints: BoxConstraints(maxWidth: maxContainerWidth),
        decoration: BoxDecoration(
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
          border: showOuterBorder
              ? Border.all(color: p.divider, width: 0.75)
              : null,
        ),
        child: commentsFooter == null
            ? bodyStack
            : IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    bodyStack,
                    commentsFooter,
                  ],
                ),
              ),
      ),
    );

    final wrappedBubble = _wrapEffectOverlay(
      msg: msg,
      p: p,
      forPreview: forPreview,
      child: bubbleContainer,
    );

    if (!tailsEnabled) {
      return _wrapDeletedOpacity(msg, wrappedBubble);
    }

    return _wrapDeletedOpacity(
      msg,
      Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.only(
              left: isOut ? 0.0 : 8.0,
              right: isOut ? 8.0 : 0.0,
            ),
            child: wrappedBubble,
          ),
          if (hasTail)
            Positioned(
              bottom: 0,
              right: isOut ? 0.0 : null,
              left: isOut ? null : 0.0,
              child: CustomPaint(
                size: const Size(13, 20),
                painter: BubbleTailPainter(
                  color: isOut ? p.outBubble : p.inBubble,
                  borderColor: showOuterBorder ? p.divider : null,
                  borderWidth: showOuterBorder ? 0.75 : 0.0,
                  isOut: isOut,
                ),
              ),
            ),
        ],
      ),
    );
  }

  MessageEffectItem? _resolveMessageEffect(ChatMessage msg) {
    if (msg.effectId == 0) {
      return null;
    }
    for (final e in widget.store.availableEffects) {
      if (e.effectId == msg.effectId) {
        return e;
      }
    }
    return null;
  }

  Widget _wrapEffectOverlay({
    required ChatMessage msg,
    required ExteraPalette p,
    required bool forPreview,
    required Widget child,
  }) {
    if (msg.effectId == 0 || forPreview) {
      return child;
    }
    final effectItem = _resolveMessageEffect(msg);
    final emoji = effectItem?.emoticon ?? '';
    final animate = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.chatEffects);
    return _MessageEffectBurstOverlay(
      burstSeq: _effectBurstSeq,
      emoji: emoji,
      accent: p.accent,
      animate: animate,
      child: child,
    );
  }

  Widget _buildSegmentWidget({
    required ChatMessage msg,
    required _MessageSegment segment,
    required ExteraPalette p,
    required ExteraConfig config,
    required Color textColor,
    required bool isOut,
    required double maxInnerWidth,
    required Widget? inlineMeta,
    required bool forPreview,
  }) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    switch (segment) {
      case _TextSegment():
        final textStyle = TextStyle(
          color: textColor,
          fontSize: config.messageFontSize,
          height: 1.26,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        );
        final richText = Text.rich(
          _buildFormattedTextSpan(
            msg,
            p,
            config,
            textColor,
            isOut,
            rangeStart: segment.start,
            rangeEnd: segment.end,
            forPreview: forPreview,
          ),
          style: textStyle,
        );
        final Widget textNode;
        if (inlineMeta == null) {
          textNode = richText;
        } else {
          final slice = msg.text.substring(
            segment.start.clamp(0, msg.text.length),
            segment.end.clamp(0, msg.text.length),
          );
          textNode = BubbleTextWithMeta(
            text: richText,
            meta: inlineMeta,
            maxTextWidth: maxInnerWidth,
            lastLineIntrinsicWidth:
                _measureLastLineIntrinsicWidth(slice, textStyle),
          );
        }
        return textNode;
      case _BlockquoteSegment():
        return BubbleBlockquoteCard(
          quoteText: msg.text.substring(segment.start, segment.end),
          formattedSpan: _buildFormattedTextSpan(
            msg,
            p,
            config,
            textColor,
            isOut,
            rangeStart: segment.start,
            rangeEnd: segment.end,
            forPreview: forPreview,
          ),
          expandable: segment.expandable,
          isExpanded: _expandedBlockquotes.contains(segment.entityIndex),
          palette: p,
          config: config,
          textColor: textColor,
          isOut: isOut,
          maxInnerWidth: maxInnerWidth,
          forPreview: forPreview,
          onToggleExpand: () {
            setState(() {
              if (!_expandedBlockquotes.add(segment.entityIndex)) {
                _expandedBlockquotes.remove(segment.entityIndex);
              }
            });
          },
        );
      case _CodeBlockSegment():
        final codeText = msg.text.substring(segment.start, segment.end);
        return BubbleCodeBlockCard(
          codeText: codeText,
          language: segment.language,
          isCopied: _copiedCodeBlocks.contains(segment.entityIndex),
          palette: p,
          config: config,
          forPreview: forPreview,
          onCopy: () {
            Clipboard.setData(ClipboardData(text: codeText));
            _copyResetTimers[segment.entityIndex]?.cancel();
            setState(() {
              _copiedCodeBlocks.add(segment.entityIndex);
            });
            _copyResetTimers[segment.entityIndex] = Timer(
              const Duration(seconds: 2),
              () {
                if (!mounted) {
                  return;
                }
                setState(() {
                  _copiedCodeBlocks.remove(segment.entityIndex);
                });
              },
            );
          },
        );
    }
  }

  Widget _buildStructuredMediaBlock({
    required ChatMessage msg,
    required ExteraPalette p,
    required ExteraConfig config,
    required Color textColor,
    required bool isOut,
    required bool hasHeaderAbove,
    required bool hasFooterBelow,
    required double metaReserveWidth,
    required bool forPreview,
  }) {
    final isVideoNote =
        msg.mediaType == 'video_note' || msg.mediaType == 'round';
    if (isVideoNote) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 2 : 8,
          10,
          hasFooterBelow ? 6 : 8,
        ),
        child: BubbleVideoNoteCircle(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'poll' && msg.poll != null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 2 : 8,
          10,
          hasFooterBelow ? 6 : 8,
        ),
        child: PollBubble(
          store: widget.store,
          message: msg,
          poll: msg.poll!,
          palette: p,
          config: config,
          fontFamily: ExteraTypography.fontFamily(config.fontMode),
          isOut: isOut,
        ),
      );
    }
    if (msg.mediaType == 'voice') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 7,
        ),
        child: BubbleVoiceMessage(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          reserveBottomRightMeta: !hasFooterBelow,
          metaReserveWidth: metaReserveWidth,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'contact') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 18,
        ),
        child: BubbleContactCard(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'location') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 18,
        ),
        child: BubbleLocationCard(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'call') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 18,
        ),
        child: BubbleCallCard(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'audio') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 7,
        ),
        child: BubbleAudioCard(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          reserveBottomRightMeta: !hasFooterBelow,
          metaReserveWidth: metaReserveWidth,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'document') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 7,
        ),
        child: BubbleDocumentCard(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          reserveBottomRightMeta: !hasFooterBelow,
          metaReserveWidth: metaReserveWidth,
          forPreview: forPreview,
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        hasHeaderAbove ? 0 : 7,
        !hasFooterBelow ? metaReserveWidth + 10 : 10,
        hasFooterBelow ? 5 : 7,
      ),
      child: BubbleMediaChip(
        message: msg,
        palette: p,
        config: config,
        textColor: textColor,
        isOut: isOut,
      ),
    );
  }

  Widget _buildSenderHeaderLine(
    BuildContext context, {
    required ChatMessage msg,
    required ExteraPalette p,
    required ExteraConfig config,
    required bool forPreview,
    required double bottomPadding,
    double horizontalPadding = 0.0,
  }) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final rawTag = msg.senderAdminTitle.trim();
    final hasTag = rawTag.isNotEmpty;
    final isPlainAdmin = rawTag.toLowerCase() == 'admin';
    final tagColor = isPlainAdmin
        ? (p.isDark ? const Color(0xFF6DD47E) : const Color(0xFF2E7D32))
        : p.textSecondary;
    final tagBg = isPlainAdmin
        ? const Color(0xFF4CAF50).withValues(alpha: p.isDark ? 0.16 : 0.12)
        : p.textSecondary.withValues(alpha: p.isDark ? 0.14 : 0.10);
    final animateStatus = !forPreview &&
        widget.store.coreSettings.isAnimationEnabled(
          PowerSavingBits.emojiStatus,
        );

    return SelectionContainer.disabled(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          0,
          horizontalPadding,
          bottomPadding,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Flexible(
                    child: MouseRegion(
                      cursor: !forPreview && msg.fromId != 0
                          ? SystemMouseCursors.click
                          : MouseCursor.defer,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: !forPreview && msg.fromId != 0
                            ? () => showPeerProfileModal(
                                  context,
                                  widget.store,
                                  peerId: msg.fromId,
                                )
                            : null,
                        child: Text.rich(
                          TextSpan(
                            children: buildAppleEmojiSpans(
                              config.filterZalgo
                                  ? stripZalgo(msg.fromName)
                                  : msg.fromName,
                              style: TextStyle(
                                color: ExteraTokens.peerColor(
                                  msg.fromColorIndex,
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
                    builder: (ctx) {
                      final senderColor = ExteraTokens.peerColor(
                        msg.fromColorIndex,
                      );
                      final cached = msg.fromId != 0
                          ? widget.store.profileFor(msg.fromId)
                          : null;
                      final statusDocId = msg.senderEmojiStatusDocId != 0
                          ? msg.senderEmojiStatusDocId
                          : (cached?.emojiStatusDocId ?? 0);
                      return Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: TickerMode(
                          enabled: animateStatus,
                          child: PeerBadgesRow(
                            store: widget.store,
                            peerId: msg.fromId,
                            peerTitle: msg.fromName,
                            size: 14,
                            isVerified: cached?.isVerified ?? false,
                            isPremium: cached?.isPremium ?? false,
                            isScam: cached?.isScam ?? false,
                            isFake: cached?.isFake ?? false,
                            isChannel: cached?.peerKind == 'channel',
                            emojiStatusDocId: statusDocId,
                            color: senderColor,
                            interactive: !forPreview,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            if (hasTag) ...<Widget>[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: tagBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  rawTag,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tagColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStandaloneHeader({
    required ChatMessage msg,
    required ExteraPalette p,
    required ExteraConfig config,
    required double maxWidth,
    required bool forPreview,
  }) {
    final isOut = msg.isOut;
    final showSenderName = widget.isGroup &&
        !widget.isChannel &&
        !isOut &&
        widget.isFirstInGroup &&
        msg.fromName.isNotEmpty;
    final hasReply = msg.replyToMsgId > 0;
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: isOut ? p.outBubble : p.inBubble,
        borderRadius: BorderRadius.circular(12),
      ),
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showSenderName)
              _buildSenderHeaderLine(
                context,
                msg: msg,
                p: p,
                config: config,
                forPreview: forPreview,
                bottomPadding: hasReply ? 4 : 0,
              ),
            if (hasReply)
              BubbleReplyQuote(
                message: msg,
                palette: p,
                config: config,
                store: widget.store,
                textColor: isOut ? p.outText : p.textPrimary,
                isOut: isOut,
                forPreview: forPreview,
                onTap: widget.onJumpToReply != null
                    ? () => widget.onJumpToReply!(msg.replyToMsgId)
                    : null,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStickerBlock(
    ChatMessage msg,
    ExteraConfig config, {
    required bool forPreview,
  }) {
    final p = widget.palette;
    final isOut = msg.isOut;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final stickerSize = (110.0 + config.stickerSize * 6.5).clamp(136.0, 240.0);
    final isBubbleShape = config.stickerShape == StickerShape.bubble;
    final cornerRadius = switch (config.stickerShape) {
      StickerShape.sharp => 0.0,
      StickerShape.rounded => 16.0,
      StickerShape.bubble => math.max(8.0, config.bubbleRadius - 3.0),
    };

    final showSenderName = widget.isGroup &&
        !widget.isChannel &&
        !isOut &&
        widget.isFirstInGroup &&
        msg.fromName.isNotEmpty;
    final showTopicPill = widget.store.activeTopicRootId == 0 &&
        msg.topicTitle.isNotEmpty &&
        !isOut;
    final hasForward = msg.fwdFromName.isNotEmpty;
    final hasReply = msg.replyToMsgId > 0;
    final hasHeaderAbove =
        showSenderName || showTopicPill || hasForward || hasReply;
    final hasReactions = msg.reactions.isNotEmpty;

    final core = widget.store.coreSettings;
    final isAnimatedSticker =
        msg.mediaType == 'sticker_tgs' || msg.mediaType == 'sticker_webm';
    final animateSticker = isAnimatedSticker &&
        !forPreview &&
        core.isAnimationEnabled(PowerSavingBits.stickersChat);
    final cachePx = math.max(
        64, (stickerSize * MediaQuery.devicePixelRatioOf(context)).round());

    final stickerImage = ClipRRect(
      borderRadius: BorderRadius.circular(cornerRadius),
      child: SizedBox(
        width: stickerSize,
        height: stickerSize,
        child: ValueListenableBuilder<int>(
          valueListenable: widget.store.docThumbNotifier(msg.peerId, msg.msgId),
          builder: (context, _, __) {
            final stickerBytes =
                widget.store.docThumbFor(msg.peerId, msg.msgId);
            if (animateSticker) {
              return AnimatedMediaFrame(
                store: widget.store,
                streamKey: 'msg:${msg.peerId}:${msg.msgId}',
                peerId: msg.peerId,
                msgId: msg.msgId,
                targetSize: stickerSize.round(),
                loop: core.loopAnimatedStickers,
                enabled: true,
                fallbackBytes: stickerBytes,
                width: stickerSize,
                height: stickerSize,
                fit: BoxFit.contain,
                placeholder: Container(
                  color: (isOut ? p.outBubble : p.elevatedBg)
                      .withValues(alpha: 0.34),
                  padding: const EdgeInsets.all(10),
                  child: Center(
                    child: SolarIcon(
                      'sticker',
                      size: (stickerSize * 0.28).clamp(26.0, 44.0),
                      color: p.textSecondary,
                    ),
                  ),
                ),
              );
            }
            if (stickerBytes != null) {
              return Image.memory(
                stickerBytes,
                width: stickerSize,
                height: stickerSize,
                cacheWidth: cachePx,
                cacheHeight: cachePx,
                fit: BoxFit.contain,
                gaplessPlayback: true,
              );
            }
            return Container(
              color:
                  (isOut ? p.outBubble : p.elevatedBg).withValues(alpha: 0.34),
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  SolarIcon(
                    'sticker',
                    size: (stickerSize * 0.28).clamp(26.0, 44.0),
                    color: p.textSecondary,
                  ),
                  if (msg.mediaLabel.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    Builder(
                      builder: (_) {
                        final emojiHint = msg.mediaLabel.startsWith('Sticker ')
                            ? msg.mediaLabel.substring(8).trim()
                            : (msg.mediaLabel == 'Sticker'
                                ? ''
                                : msg.mediaLabel.trim());
                        if (emojiHint.isNotEmpty) {
                          return AppleEmojiGlyph(emoji: emojiHint, size: 32);
                        }
                        return Text.rich(
                          TextSpan(
                            children: buildAppleEmojiSpans(
                              msg.mediaLabel,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        );
                      },
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );

    final timePill = BubbleMediaTimePill(
      message: msg,
      config: config,
      store: widget.store,
      forPreview: forPreview,
    );

    final Widget stickerTile;
    if (isBubbleShape) {
      final hasTail = !config.removeMessageTail && widget.isLastInGroup;
      final bubbleRadius = _bubbleBorderRadius(config, isOut, hasTail);
      final showOuterBorder = !isOut && !p.isDark;
      stickerTile = Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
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
          border: showOuterBorder
              ? Border.all(color: p.divider, width: 0.75)
              : null,
        ),
        child: Stack(
          children: <Widget>[
            stickerImage,
            if (config.stickerTimeMode == StickerTimeMode.standard)
              Positioned(right: 4, bottom: 4, child: timePill),
          ],
        ),
      );
    } else {
      stickerTile = Stack(
        children: <Widget>[
          stickerImage,
          if (config.stickerTimeMode == StickerTimeMode.standard)
            Positioned(right: 6, bottom: 6, child: timePill),
        ],
      );
    }

    final hasStickerSet =
        msg.stickerSetId != 0 || msg.stickerSetShortName.isNotEmpty;
    final interactiveStickerTile = (!forPreview && !widget.selectionMode)
        ? MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (hasStickerSet) {
                  showStickerPackPreviewModal(
                    context,
                    widget.store,
                    setId: msg.stickerSetId,
                    accessHash: msg.stickerSetAccessHash,
                    shortName: msg.stickerSetShortName,
                  );
                } else {
                  _showStickerInfoDialog(context, widget.store, msg);
                }
              },
              child: stickerTile,
            ),
          )
        : stickerTile;

    final Widget content;
    if (config.stickerTimeMode == StickerTimeMode.side) {
      final sidePill = Padding(
        padding: EdgeInsets.only(
          left: isOut ? 0 : 6,
          right: isOut ? 6 : 0,
        ),
        child: timePill,
      );
      content = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: isOut
            ? <Widget>[sidePill, interactiveStickerTile]
            : <Widget>[interactiveStickerTile, sidePill],
      );
    } else {
      content = interactiveStickerTile;
    }

    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          if (hasHeaderAbove)
            _buildStandaloneHeader(
              msg: msg,
              p: p,
              config: config,
              maxWidth: stickerSize + 48,
              forPreview: forPreview,
            ),
          _wrapEffectOverlay(
            msg: msg,
            p: p,
            forPreview: forPreview,
            child: content,
          ),
          if (msg.effectId != 0) ...<Widget>[
            const SizedBox(height: 3),
            _MessageEffectBadge(
              emoji: _resolveMessageEffect(msg)?.emoticon ?? '',
              isOut: isOut,
              palette: p,
              animate: !forPreview &&
                  widget.store.coreSettings.isAnimationEnabled(
                    PowerSavingBits.chatEffects,
                  ),
              onTap: forPreview
                  ? null
                  : () => setState(() => _effectBurstSeq++),
            ),
          ],
          if (hasReactions)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Container(
                constraints: BoxConstraints(maxWidth: stickerSize + 48),
                decoration: BoxDecoration(
                  color: isOut ? p.outBubble : p.inBubble,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: _AnimatedBubbleReactionsRow(
                  message: msg,
                  palette: p,
                  config: config,
                  store: widget.store,
                  textColor: isOut ? p.outText : p.textPrimary,
                  isOut: isOut,
                  isVisualOnly: true,
                  metaReserveWidth: 0,
                  forPreview: forPreview,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVideoNoteBlock(
    ChatMessage msg,
    ExteraConfig config, {
    required bool forPreview,
  }) {
    final p = widget.palette;
    final isOut = msg.isOut;
    final showSenderName = widget.isGroup &&
        !widget.isChannel &&
        !isOut &&
        widget.isFirstInGroup &&
        msg.fromName.isNotEmpty;
    final showTopicPill = widget.store.activeTopicRootId == 0 &&
        msg.topicTitle.isNotEmpty &&
        !isOut;
    final hasForward = msg.fwdFromName.isNotEmpty;
    final hasReply = msg.replyToMsgId > 0;
    final hasHeaderAbove =
        showSenderName || showTopicPill || hasForward || hasReply;
    final hasReactions = msg.reactions.isNotEmpty;

    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          if (hasHeaderAbove)
            _buildStandaloneHeader(
              msg: msg,
              p: p,
              config: config,
              maxWidth: 248,
              forPreview: forPreview,
            ),
          SizedBox(
            width: 200,
            height: 200,
            child: Stack(
              children: <Widget>[
                BubbleVideoNoteCircle(
                  message: msg,
                  palette: p,
                  config: config,
                  store: widget.store,
                  forPreview: forPreview,
                ),
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: BubbleMediaTimePill(
                    message: msg,
                    config: config,
                    store: widget.store,
                    forPreview: forPreview,
                  ),
                ),
              ],
            ),
          ),
          if (hasReactions)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 248),
                decoration: BoxDecoration(
                  color: isOut ? p.outBubble : p.inBubble,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: _AnimatedBubbleReactionsRow(
                  message: msg,
                  palette: p,
                  config: config,
                  store: widget.store,
                  textColor: isOut ? p.outText : p.textPrimary,
                  isOut: isOut,
                  isVisualOnly: true,
                  metaReserveWidth: 0,
                  forPreview: forPreview,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDiceBlock(
    ChatMessage msg,
    ExteraConfig config, {
    required bool forPreview,
  }) {
    final p = widget.palette;
    final isOut = msg.isOut;
    final showSenderName = widget.isGroup &&
        !widget.isChannel &&
        !isOut &&
        widget.isFirstInGroup &&
        msg.fromName.isNotEmpty;
    final showTopicPill = widget.store.activeTopicRootId == 0 &&
        msg.topicTitle.isNotEmpty &&
        !isOut;
    final hasForward = msg.fwdFromName.isNotEmpty;
    final hasReply = msg.replyToMsgId > 0;
    final hasHeaderAbove =
        showSenderName || showTopicPill || hasForward || hasReply;
    final hasReactions = msg.reactions.isNotEmpty;

    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          if (hasHeaderAbove)
            _buildStandaloneHeader(
              msg: msg,
              p: p,
              config: config,
              maxWidth: 204,
              forPreview: forPreview,
            ),
          BubbleDiceSticker(
            message: msg,
            palette: p,
            config: config,
            store: widget.store,
            forPreview: forPreview,
          ),
          if (hasReactions)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 220),
                decoration: BoxDecoration(
                  color: isOut ? p.outBubble : p.inBubble,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: _AnimatedBubbleReactionsRow(
                  message: msg,
                  palette: p,
                  config: config,
                  store: widget.store,
                  textColor: isOut ? p.outText : p.textPrimary,
                  isOut: isOut,
                  isVisualOnly: true,
                  metaReserveWidth: 0,
                  forPreview: forPreview,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  TextSpan _buildFormattedTextSpan(
    ChatMessage msg,
    ExteraPalette p,
    ExteraConfig config,
    Color baseColor,
    bool isOut, {
    required int rangeStart,
    required int rangeEnd,
    required bool forPreview,
  }) {
    final text = msg.text;
    final safeStart = rangeStart.clamp(0, text.length);
    final safeEnd = rangeEnd.clamp(safeStart, text.length);
    final currencyEnabled = !forPreview &&
        config.inlineCurrencyEnabled &&
        config.inlineHighlightMessages &&
        text.isNotEmpty;
    if (currencyEnabled) {
      final tonUsd = widget.store.walletState.tonUsdRate;
      CurrencyConverterService.instance.ensureFresh(
        tonUsd: tonUsd > 0 ? tonUsd : null,
      );
    }

    final sliceKey = '$safeStart:$safeEnd';
    if (!forPreview) {
      final recognizerKey = (
        msg.peerId,
        msg.msgId,
        text,
        msg.editDate,
        msg.entities.length,
        _spoilerGeneration,
      );
      if (_recognizerCacheKey != recognizerKey) {
        _disposeRecognizers();
        _recognizerCacheKey = recognizerKey;
      }
      final spanKey = (
        msg.peerId,
        msg.msgId,
        text,
        msg.editDate,
        msg.entities.length,
        widget.searchHighlight,
        config.fontMode,
        config.messageFontSize,
        isOut,
        baseColor.toARGB32(),
        p.accent.toARGB32(),
        _hoveredLinkEntityIndex,
        _spoilerGeneration,
        widget.store.coreSettings.powerSavingFlags,
        config.filterZalgo,
        currencyEnabled,
        config.inlineDefaultCurrency,
        currencyEnabled ? CurrencyConverterService.instance.lastUpdatedAt : null,
      );
      if (_spanCacheKey != spanKey) {
        _cachedSliceSpans.clear();
        _spanCacheKey = spanKey;
      }
      final cachedSpan = _cachedSliceSpans[sliceKey];
      if (cachedSpan != null) {
        return cachedSpan;
      }
    }
    final defaultFamily = ExteraTypography.fontFamily(config.fontMode);
    final cuts = <int>{safeStart, safeEnd};

    final customEmojiRanges = <({int start, int end})>[];
    final blockedCurrencyRanges = <({int start, int end})>[];
    for (final e in msg.entities) {
      final start = e.offset.clamp(safeStart, safeEnd);
      final end = (e.offset + e.length).clamp(start, safeEnd);
      if (end <= start) {
        continue;
      }
      if (e.type == 'custom_emoji' && parseUint64Id(e.data) != 0) {
        customEmojiRanges.add((start: start, end: end));
        cuts.add(start);
        cuts.add(end);
      }
      if (e.type == 'custom_emoji' ||
          e.type == 'spoiler' ||
          e.type == 'url' ||
          e.type == 'custom_url' ||
          e.type == 'text_url' ||
          e.type == 'code' ||
          e.type == 'pre' ||
          e.type == 'mention' ||
          e.type == 'mention_name' ||
          e.type == 'hashtag' ||
          e.type == 'bot_command' ||
          e.type == 'cashtag' ||
          e.type == 'email' ||
          e.type == 'phone' ||
          e.type == 'bank_card' ||
          e.type == 'ton_address' ||
          e.type == 'formatted_date') {
        blockedCurrencyRanges.add((start: start, end: end));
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

    bool overlapsBlockedForCurrency(int s, int e) {
      for (final r in blockedCurrencyRanges) {
        if (s < r.end && e > r.start) {
          return true;
        }
      }
      return false;
    }

    for (final e in msg.entities) {
      final start = e.offset.clamp(safeStart, safeEnd);
      final end = (e.offset + e.length).clamp(safeStart, safeEnd);
      if (end > start) {
        if (!insideCustomEmoji(start)) {
          cuts.add(start);
        }
        if (!insideCustomEmoji(end)) {
          cuts.add(end);
        }
      }
    }

    final currencyMatches = <CurrencyMatch>[];
    if (currencyEnabled) {
      final targetCurr = CurrencyConverterService.instance.resolveTargetCurrency(
        config,
        selfPhone: widget.store.session.selfPhone,
      );
      final detected = CurrencyConverterService.instance.findMatchesInText(
        text,
        targetCurrency: targetCurr,
      );
      for (final m in detected) {
        if (m.start >= safeStart &&
            m.end <= safeEnd &&
            m.end > m.start &&
            !overlapsBlockedForCurrency(m.start, m.end) &&
            !currencyMatches.any((x) => m.start < x.end && m.end > x.start)) {
          currencyMatches.add(m);
          cuts.add(m.start);
          cuts.add(m.end);
        }
      }
    }

    final highlightRanges = <({int start, int end})>[];
    final query = widget.searchHighlight.trim();
    if (query.isNotEmpty) {
      final lowerSlice = text.substring(safeStart, safeEnd).toLowerCase();
      final lowerQuery = query.toLowerCase();
      var searchFrom = 0;
      while (searchFrom < lowerSlice.length) {
        final matchIdx = lowerSlice.indexOf(lowerQuery, searchFrom);
        if (matchIdx < 0) {
          break;
        }
        final absStart = safeStart + matchIdx;
        final absEnd = absStart + lowerQuery.length;
        highlightRanges.add((start: absStart, end: absEnd));
        if (!insideCustomEmoji(absStart)) {
          cuts.add(absStart);
        }
        if (!insideCustomEmoji(absEnd)) {
          cuts.add(absEnd);
        }
        searchFrom = matchIdx + lowerQuery.length;
      }
    }

    final sortedCuts = cuts.toList()..sort();
    final spans = <InlineSpan>[];
    final emittedFormattedDates = <int>{};

    for (var i = 0; i < sortedCuts.length - 1; i++) {
      final start = sortedCuts[i];
      final end = sortedCuts[i + 1];
      if (end <= start) {
        continue;
      }

      var weight = FontWeight.normal;
      var fontStyle = FontStyle.normal;
      final decorations = <TextDecoration>[];
      var hasExplicitUnderline = false;
      String? fontFamily;
      double? fontSize;
      double? height;
      Color? codeBg;
      String codeToken = '';
      int? spoilerId;
      var hiddenSpoiler = false;
      int? customEmojiDocId;
      int? linkEntityIndex;
      String linkTarget = '';
      int? interactiveEntityIndex;
      String interactiveKind = '';
      String interactiveToken = '';
      int? formattedDateEntityIndex;
      String? formattedDateDisplay;
      String? formattedDateCopyText;
      var hasLinkColor = false;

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
              hasExplicitUnderline = true;
              decorations.add(TextDecoration.underline);
              break;
            case 'strike':
              decorations.add(TextDecoration.lineThrough);
              break;
            case 'code':
              fontFamily = ExteraTypography.monoFamily;
              fontSize = (config.messageFontSize - 0.8).clamp(11.0, 18.0);
              codeBg = baseColor.withValues(alpha: 0.12);
              final eStart = e.offset.clamp(0, text.length);
              final eEnd = (e.offset + e.length).clamp(eStart, text.length);
              codeToken = text.substring(eStart, eEnd);
              break;
            case 'pre':
              fontFamily = ExteraTypography.monoFamily;
              fontSize = (config.messageFontSize - 1.0).clamp(11.0, 18.0);
              height = 1.42;
              codeBg = baseColor.withValues(alpha: 0.14);
              break;
            case 'url':
            case 'custom_url':
            case 'text_url':
              hasLinkColor = true;
              linkEntityIndex = ei;
              final eStart = e.offset.clamp(0, text.length);
              final eEnd = (e.offset + e.length).clamp(eStart, text.length);
              linkTarget =
                  e.data.isNotEmpty ? e.data : text.substring(eStart, eEnd);
              break;
            case 'mention_name':
              hasLinkColor = true;
              interactiveEntityIndex = ei;
              interactiveKind = 'mention_name';
              interactiveToken = e.data.trim();
              break;
            case 'mention':
            case 'hashtag':
            case 'bot_command':
            case 'cashtag':
            case 'email':
            case 'phone':
            case 'bank_card':
            case 'ton_address':
              hasLinkColor = true;
              interactiveEntityIndex = ei;
              interactiveKind = e.type;
              if (e.type == 'bank_card' || e.type == 'ton_address') {
                fontFamily = ExteraTypography.monoFamily;
                fontSize = (config.messageFontSize - 0.8).clamp(11.0, 18.0);
                codeBg = baseColor.withValues(alpha: 0.12);
              }
              final eStart = e.offset.clamp(0, text.length);
              final eEnd = (e.offset + e.length).clamp(eStart, text.length);
              interactiveToken = text.substring(eStart, eEnd).trim();
              break;
            case 'formatted_date':
              hasLinkColor = true;
              interactiveEntityIndex = ei;
              formattedDateEntityIndex = ei;
              final formatted = _formatDateEntity(e.data);
              if (formatted != null) {
                formattedDateDisplay = formatted.display;
                formattedDateCopyText = formatted.copy;
              }
              interactiveKind = 'formatted_date';
              final eStart = e.offset.clamp(0, text.length);
              final eEnd = (e.offset + e.length).clamp(eStart, text.length);
              interactiveToken =
                  formattedDateCopyText ?? text.substring(eStart, eEnd).trim();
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

      final activeEntityIndex = linkEntityIndex ?? interactiveEntityIndex;
      final color = hiddenSpoiler
          ? Colors.transparent
          : (hasLinkColor
              ? (isOut ? const Color(0xFFBFE6FF) : p.accent)
              : baseColor);
      Color? bgColor = hiddenSpoiler ? baseColor.withValues(alpha: 0.25) : codeBg;

      final isHoveredEntity = !hiddenSpoiler &&
          activeEntityIndex != null &&
          !forPreview &&
          _hoveredLinkEntityIndex == activeEntityIndex;
      if (isHoveredEntity ||
          (!hiddenSpoiler && formattedDateEntityIndex != null)) {
        decorations.add(TextDecoration.underline);
      }
      final decorationStyle = (!hiddenSpoiler &&
              formattedDateEntityIndex != null &&
              !isHoveredEntity &&
              !hasExplicitUnderline)
          ? TextDecorationStyle.dotted
          : null;

      if (!hiddenSpoiler && highlightRanges.isNotEmpty) {
        for (final r in highlightRanges) {
          if (r.start <= start && r.end >= end) {
            bgColor = p.accent.withValues(alpha: 0.35);
            break;
          }
        }
      }

      TapGestureRecognizer? recognizer;
      if (!forPreview && !(spoilerId != null && hiddenSpoiler)) {
        TapGestureRecognizer cachedTap(Object key, VoidCallback onTap) {
          return _recognizerCache.putIfAbsent(
            key,
            () => TapGestureRecognizer()..onTap = onTap,
          );
        }

        if (linkTarget.isNotEmpty) {
          final capturedUrl = linkTarget;
          recognizer = cachedTap(
            ('url', start, end, capturedUrl),
            () => _handleUrlTap(capturedUrl),
          );
        } else if (interactiveKind.isNotEmpty) {
          final kind = interactiveKind;
          final token = interactiveToken;
          recognizer = cachedTap(
            ('interactive', start, end, kind, token),
            () {
              if (token.isEmpty) {
                return;
              }
              if (kind == 'mention_name') {
                final rawUid = token.split('.').first.trim();
                final uid = parseUint64Id(rawUid);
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
              } else if (kind == 'ton_address') {
                if (TelegramDeeplinks.isTelegramUrl(token)) {
                  unawaited(
                    TelegramDeeplinks.open(context, widget.store, token),
                  );
                } else {
                  Clipboard.setData(ClipboardData(text: token));
                  widget.store.showToast('Copied to clipboard');
                }
              } else if (kind == 'bank_card' || kind == 'formatted_date') {
                Clipboard.setData(ClipboardData(text: token));
                widget.store.showToast('Copied to clipboard');
              }
            },
          );
        } else if (codeToken.isNotEmpty) {
          final capturedCode = codeToken;
          recognizer = cachedTap(
            ('code', start, end, capturedCode),
            () {
              if (capturedCode.isEmpty) {
                return;
              }
              Clipboard.setData(ClipboardData(text: capturedCode));
              widget.store.showToast('Copied code to clipboard');
            },
          );
        } else if (spoilerId != null) {
          final capturedId = spoilerId;
          recognizer = cachedTap(
            ('spoiler', start, end, capturedId),
            () {
              setState(() {
                _revealedSpoilers.remove(capturedId);
                _spoilerGeneration++;
              });
            },
          );
        }
      }

      final activeLinkIdx =
          (!forPreview && !hiddenSpoiler) ? activeEntityIndex : null;

      var rawSlice = text.substring(start, end);
      if (formattedDateEntityIndex != null && formattedDateDisplay != null) {
        final fdEntity = msg.entities[formattedDateEntityIndex];
        final fdStart = fdEntity.offset.clamp(0, text.length);
        final fdEnd =
            (fdEntity.offset + fdEntity.length).clamp(fdStart, text.length);
        if (fdStart >= safeStart && fdEnd <= safeEnd) {
          if (!emittedFormattedDates.add(formattedDateEntityIndex)) {
            continue;
          }
          rawSlice = formattedDateDisplay;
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
              fallbackEmoji: rawSlice,
              size: ceSize,
              animate: !forPreview &&
                  widget.store.coreSettings.isAnimationEnabled(
                    PowerSavingBits.emojiChat,
                  ),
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
        if (forPreview) {
          final maskedText = rawSlice.replaceAll(
            RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true),
            '•',
          );
          spans.add(
            TextSpan(
              text: maskedText,
              style: TextStyle(
                fontWeight: weight,
                fontStyle: fontStyle,
                color: Colors.transparent,
                fontSize: fontSize,
                height: height,
                fontFamily: fontFamily ?? defaultFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
                backgroundColor: baseColor.withValues(alpha: 0.16),
                shadows: <Shadow>[
                  Shadow(
                    color: baseColor.withValues(alpha: 0.36),
                    blurRadius: 5.5,
                  ),
                ],
              ),
            ),
          );
          continue;
        }
        final capturedId = spoilerId;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: _AnimatedSpoilerTextSpan(
              text: rawSlice,
              style: TextStyle(
                fontWeight: weight,
                fontStyle: fontStyle,
                color: baseColor,
                fontSize: fontSize ?? config.messageFontSize,
                height: height ?? 1.27,
                fontFamily: fontFamily ?? defaultFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
              particleColor: baseColor.withValues(alpha: 0.76),
              animate: widget.store.coreSettings.isAnimationEnabled(
                PowerSavingBits.chatSpoiler,
              ),
              onReveal: () {
                setState(() {
                  _revealedSpoilers.add(capturedId);
                  _spoilerGeneration++;
                });
              },
            ),
          ),
        );
        continue;
      }

      CurrencyMatch? matchedCurrency;
      if (currencyMatches.isNotEmpty) {
        for (final cm in currencyMatches) {
          if (cm.start <= start && cm.end >= end) {
            matchedCurrency = cm;
            break;
          }
        }
      }
      if (matchedCurrency != null && !hiddenSpoiler && !forPreview) {
        final capturedMatch = matchedCurrency;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: _InlineCurrencyHighlightPill(
              text: rawSlice,
              match: capturedMatch,
              palette: p,
              isOut: isOut,
              textStyle: TextStyle(
                fontWeight: weight == FontWeight.normal
                    ? FontWeight.w500
                    : weight,
                fontStyle: fontStyle,
                color: isOut ? Colors.white : p.accent,
                fontSize: fontSize ?? config.messageFontSize,
                height: 1.20,
                fontFamily: fontFamily ?? defaultFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
              onTapRect: (rect) => _showCurrencyTooltip(rect, capturedMatch),
            ),
          ),
        );
        continue;
      }

      final spanStyle = TextStyle(
        fontWeight: weight,
        fontStyle: fontStyle,
        decoration:
            decorations.isEmpty ? null : TextDecoration.combine(decorations),
        decorationStyle: decorationStyle,
        color: color,
        fontSize: fontSize,
        height: height,
        fontFamily: fontFamily ?? defaultFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
        backgroundColor: bgColor,
      );
      final sliceText = config.filterZalgo ? stripZalgo(rawSlice) : rawSlice;
      spans.addAll(
        buildAppleEmojiSpans(
          sliceText,
          style: spanStyle,
          emojiSize: (fontSize ?? config.messageFontSize) * 1.15,
          recognizer: recognizer,
          mouseCursor: activeLinkIdx != null ? SystemMouseCursors.click : null,
          onEnter: activeLinkIdx != null
              ? (_) {
                  if (!mounted) return;
                  if (_hoveredLinkEntityIndex != activeLinkIdx) {
                    setState(() => _hoveredLinkEntityIndex = activeLinkIdx);
                  }
                }
              : null,
          onExit: activeLinkIdx != null
              ? (_) {
                  if (!mounted) return;
                  if (_hoveredLinkEntityIndex == activeLinkIdx) {
                    setState(() => _hoveredLinkEntityIndex = null);
                  }
                }
              : null,
        ),
      );
    }

    final builtSpan = TextSpan(children: spans);
    if (!forPreview) {
      _cachedSliceSpans[sliceKey] = builtSpan;
    }
    return builtSpan;
  }

  ({String display, String copy})? _formatDateEntity(String data) {
    final raw = data.trim();
    if (raw.isEmpty) {
      return null;
    }
    final colonIdx = raw.indexOf(':');
    final secStr = colonIdx >= 0 ? raw.substring(0, colonIdx).trim() : raw;
    final unixSec = int.tryParse(secStr);
    if (unixSec == null || unixSec <= 0) {
      return null;
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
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
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final monthName = months[dt.month - 1];
    final copy = '$monthName ${dt.day}, ${dt.year} · $hh:$mm';
    final display = dt.year == DateTime.now().year
        ? '$monthName ${dt.day} · $hh:$mm'
        : copy;
    return (display: display, copy: copy);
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

  List<_MessageSegment> _getOrSegmentMessage(ChatMessage msg) {
    if (_segPeerId == msg.peerId &&
        _segMsgId == msg.msgId &&
        _segText == msg.text &&
        _segEditDate == msg.editDate &&
        _segEntitiesLen == msg.entities.length) {
      return _cachedSegments;
    }
    _segPeerId = msg.peerId;
    _segMsgId = msg.msgId;
    _segText = msg.text;
    _segEditDate = msg.editDate;
    _segEntitiesLen = msg.entities.length;
    _cachedSegments = _segmentMessage(msg);
    return _cachedSegments;
  }

  static bool _isPureCustomEmoji(ChatMessage msg) {
    if (msg.entities.isEmpty || msg.entities.length > 3) {
      return false;
    }
    var coveredLen = 0;
    for (final e in msg.entities) {
      if (e.type != 'custom_emoji' || parseUint64Id(e.data) == 0) {
        return false;
      }
      coveredLen += e.length;
    }
    final nonSpace = msg.text.replaceAll(RegExp(r'\s+'), '');
    return nonSpace.length <= coveredLen;
  }

  Widget _buildCustomEmojiBlock(
    ChatMessage msg,
    ExteraPalette p,
    ExteraConfig config, {
    required bool showSenderName,
  }) {
    final isOut = msg.isOut;
    final count = msg.entities.length.clamp(1, 3);
    final emojiSize = switch (count) {
      1 => 48.0,
      2 => 40.0,
      _ => 34.0,
    };
    final animateCe = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);
    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          if (showSenderName)
            _buildSenderHeaderLine(
              context,
              msg: msg,
              p: p,
              config: config,
              forPreview: false,
              bottomPadding: 4,
              horizontalPadding: 4,
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Wrap(
              spacing: 4,
              children: <Widget>[
                for (final e in msg.entities)
                  AnimatedCustomEmoji(
                    store: widget.store,
                    docId: parseUint64Id(e.data),
                    fallbackEmoji: (e.offset >= 0 &&
                            e.offset + e.length <= msg.text.length)
                        ? msg.text.substring(e.offset, e.offset + e.length)
                        : '',
                    size: emojiSize,
                    animate: animateCe,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          BubbleMediaTimePill(
            message: msg,
            config: config,
            store: widget.store,
            forPreview: false,
          ),
        ],
      ),
    );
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

  Widget _buildLargeEmojiBlock(
    ChatMessage msg,
    ExteraPalette p,
    ExteraConfig config, {
    required bool showSenderName,
  }) {
    final isOut = msg.isOut;
    final clusters = msg.text
        .trim()
        .characters
        .where((c) => c.trim().isNotEmpty)
        .toList(growable: false);
    final count = clusters.length.clamp(1, 3);
    final emojiSize = switch (count) {
      1 => 44.0,
      2 => 38.0,
      _ => 32.0,
    };
    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          if (showSenderName)
            _buildSenderHeaderLine(
              context,
              msg: msg,
              p: p,
              config: config,
              forPreview: false,
              bottomPadding: 4,
              horizontalPadding: 4,
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Wrap(
              spacing: 4,
              children: <Widget>[
                for (final c in clusters)
                  AppleEmojiGlyph(
                    emoji: c,
                    size: emojiSize,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          BubbleMediaTimePill(
            message: msg,
            config: config,
            store: widget.store,
            forPreview: false,
          ),
        ],
      ),
    );
  }
}

class _AyuDeletedInlineMeta extends StatelessWidget {
  const _AyuDeletedInlineMeta({
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final isOut = message.isOut;
    final timeColor = isOut ? palette.outTime : palette.inTime;
    final checkColor = isOut ? palette.outCheck : palette.inTime;
    final deletedColor = isOut
        ? Colors.white.withValues(alpha: 0.72)
        : (Color.lerp(palette.textMuted, palette.danger, 0.35) ??
            palette.textMuted);
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final viewsText = formatCompactViews(
      message.viewsCount,
      config.disableNumberRounding,
    );

    return SelectionContainer.disabled(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          SolarIcon('delete', size: 11, color: deletedColor),
          const SizedBox(width: 2.5),
          Text(
            'deleted',
            style: TextStyle(
              color: deletedColor,
              fontSize: 10.8,
              fontWeight: FontWeight.w500,
              fontStyle: FontStyle.italic,
              height: 1.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(width: 5),
          if (message.editHistoryCount > 0) ...<Widget>[
            MouseRegion(
              cursor:
                  forPreview ? MouseCursor.defer : SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: forPreview
                    ? null
                    : () => showEditHistoryModal(context, store, message),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4.5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: timeColor.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon('history', size: 10, color: timeColor),
                      const SizedBox(width: 2),
                      Text(
                        '${message.editHistoryCount}',
                        style: TextStyle(
                          color: timeColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          height: 1.0,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          if (viewsText.isNotEmpty) ...<Widget>[
            SolarIcon('eye', size: 11.5, color: timeColor),
            const SizedBox(width: 3),
            Text(
              viewsText,
              style: TextStyle(
                color: timeColor,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                height: 1.0,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(width: 5),
          ],
          if (message.postAuthor.isNotEmpty) ...<Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Text(
                '${message.postAuthor},',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: timeColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          if (message.editDate > 0) ...<Widget>[
            if (config.replaceEditedWithIcon)
              SolarIcon('edit', size: 11, color: timeColor)
            else
              Text(
                'edited',
                style: TextStyle(
                  color: timeColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            const SizedBox(width: 4),
          ],
          Text(
            formatBubbleTime(message.date, config.formatTimeWithSeconds),
            style: TextStyle(
              color: timeColor,
              fontSize: 11.2,
              fontWeight: FontWeight.w500,
              height: 1.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          if (isOut) ...<Widget>[
            const SizedBox(width: 3.5),
            SolarIcon(
              message.isRead ? 'check_double' : 'check_single',
              size: 13.5,
              color: checkColor,
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> _showStickerInfoDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage msg,
) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final emojiHint = msg.mediaLabel.startsWith('Sticker ')
      ? msg.mediaLabel.substring(8).trim()
      : (msg.mediaLabel == 'Sticker' ? '' : msg.mediaLabel.trim());
  final kindLabel = switch (msg.mediaType) {
    'sticker_tgs' => 'Animated Sticker (TGS)',
    'sticker_webm' => 'Video Sticker (WEBM)',
    _ => 'Static Sticker (WebP)',
  };
  final isAnimated =
      msg.mediaType == 'sticker_tgs' || msg.mediaType == 'sticker_webm';

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return ExteraDialogShell(
        palette: p,
        config: cfg,
        fontFamily: ff,
        title: 'Sticker',
        width: 340,
        maxHeight: 460,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: SizedBox(
                  width: 148,
                  height: 148,
                  child: ValueListenableBuilder<int>(
                    valueListenable:
                        store.docThumbNotifier(msg.peerId, msg.msgId),
                    builder: (context, _, __) {
                      final bytes = store.docThumbFor(msg.peerId, msg.msgId);
                      if (isAnimated) {
                        return AnimatedMediaFrame(
                          store: store,
                          streamKey: 'st_dlg:${msg.peerId}:${msg.msgId}',
                          peerId: msg.peerId,
                          msgId: msg.msgId,
                          targetSize: 148,
                          loop: true,
                          enabled: true,
                          fallbackBytes: bytes,
                          width: 148,
                          height: 148,
                          fit: BoxFit.contain,
                        );
                      }
                      if (bytes != null) {
                        return Image.memory(
                          bytes,
                          width: 148,
                          height: 148,
                          fit: BoxFit.contain,
                        );
                      }
                      return Center(
                        child: SolarIcon(
                          'sticker',
                          size: 48,
                          color: p.iconSecondary,
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ExteraSectionCard(
                palette: p,
                radius: cfg.sectionRadius,
                dividerIndent: 16.0,
                children: <Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: ff,
                    title: 'Format',
                    trailing: Text(
                      kindLabel,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  if (emojiHint.isNotEmpty)
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: ff,
                      title: 'Emoji',
                      trailing: AppleEmojiGlyph(emoji: emojiHint, size: 22),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: emojiHint));
                        store.showToast('Emoji copied');
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Save',
                      onTap: () {
                        saveMessageMediaWithPrompt(store, msg);
                        Navigator.of(dialogCtx).pop();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: ff,
                      label: (msg.stickerSetId != 0 ||
                              msg.stickerSetShortName.isNotEmpty)
                          ? 'View Pack'
                          : 'Sticker Packs',
                      onTap: () {
                        Navigator.of(dialogCtx).pop();
                        if (msg.stickerSetId != 0 ||
                            msg.stickerSetShortName.isNotEmpty) {
                          showStickerPackPreviewModal(
                            context,
                            store,
                            setId: msg.stickerSetId,
                            accessHash: msg.stickerSetAccessHash,
                            shortName: msg.stickerSetShortName,
                          );
                        } else {
                          showExteraSettingsModal(
                            context,
                            store,
                            initialPage: 'stickers',
                          );
                        }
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
}

class _AnimatedBubbleReactionsRow extends StatelessWidget {
  const _AnimatedBubbleReactionsRow({
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.isVisualOnly,
    required this.metaReserveWidth,
    required this.forPreview,
    this.padding,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool isVisualOnly;
  final double metaReserveWidth;
  final bool forPreview;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final animateCe = !forPreview &&
        store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);

    return SelectionContainer.disabled(
      child: Padding(
        padding: padding ??
            EdgeInsets.fromLTRB(
              10,
              isVisualOnly ? 6 : 4,
              isVisualOnly ? 10 : metaReserveWidth + 10,
              6,
            ),
        child: Wrap(
          spacing: 5,
          runSpacing: 4,
          children: <Widget>[
            for (final r in message.reactions)
              ExteraBouncePop(
                key: ValueKey<String>(
                  'rxn:${r.customId != 0 ? r.customId : r.emoji}',
                ),
                triggerKey: '${r.chosen}:${r.count}',
                child: ExteraSpringTap(
                  enabled: !forPreview,
                  pressScale: 0.93,
                  onTap: forPreview
                      ? null
                      : () => store.toggleReaction(
                            message,
                            r.customId != 0 ? 'custom:${r.customId}' : r.emoji,
                          ),
                  onLongPress: (forPreview ||
                          message.msgId <= 0 ||
                          !message.canViewReactions)
                      ? null
                      : () => showMessageReactionsModal(
                            context,
                            store,
                            message,
                            initialEmoji: r.customId != 0 ? '' : r.emoji,
                            initialDocId: r.customId,
                          ),
                  onSecondaryTapUp: (forPreview ||
                          message.msgId <= 0 ||
                          !message.canViewReactions)
                      ? null
                      : (_) => showMessageReactionsModal(
                            context,
                            store,
                            message,
                            initialEmoji: r.customId != 0 ? '' : r.emoji,
                            initialDocId: r.customId,
                          ),
                  child: Container(
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: r.chosen
                          ? (isOut
                              ? Colors.white.withValues(alpha: 0.25)
                              : p.accentSoft)
                          : textColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (r.customId != 0) ...<Widget>[
                          AnimatedCustomEmoji(
                            store: store,
                            docId: r.customId,
                            fallbackEmoji:
                                (r.emoji.isNotEmpty && r.emoji != '*')
                                    ? r.emoji
                                    : '',
                            size: 18,
                            animate: animateCe,
                            color: textColor,
                            fallbackStyle: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ] else if (r.emoji == '*' || r.emoji.isEmpty) ...<Widget>[
                          SolarIcon(
                            'star',
                            size: 14.5,
                            color: r.chosen
                                ? (isOut
                                    ? Colors.white
                                    : const Color(0xFFFFB74D))
                                : const Color(0xFFFFB74D),
                          ),
                          const SizedBox(width: 3.5),
                        ] else ...<Widget>[
                          AppleEmojiGlyph(
                            emoji: r.emoji,
                            size: 18,
                            style: TextStyle(
                              color: textColor,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          '${r.count}',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MessageEffectBadge extends StatefulWidget {
  const _MessageEffectBadge({
    required this.emoji,
    required this.isOut,
    required this.palette,
    required this.animate,
    this.onTap,
  });

  final String emoji;
  final bool isOut;
  final ExteraPalette palette;
  final bool animate;
  final VoidCallback? onTap;

  @override
  State<_MessageEffectBadge> createState() => _MessageEffectBadgeState();
}

class _MessageEffectBadgeState extends State<_MessageEffectBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerCtrl;

  @override
  void initState() {
    super.initState();
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    if (widget.animate) {
      _shimmerCtrl.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _MessageEffectBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_shimmerCtrl.isAnimating) {
      _shimmerCtrl.repeat(reverse: true);
    } else if (!widget.animate && _shimmerCtrl.isAnimating) {
      _shimmerCtrl.stop();
    }
  }

  @override
  void dispose() {
    _shimmerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bgBase = widget.isOut
        ? Colors.white.withValues(alpha: 0.16)
        : p.accentSoft;

    return Tooltip(
      message: 'Replay message effect',
      child: ExteraSpringTap(
        enabled: widget.onTap != null,
        pressScale: 0.88,
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _shimmerCtrl,
          builder: (context, child) {
            final glow = widget.animate
                ? (0.12 + 0.16 * _shimmerCtrl.value)
                : 0.14;
            return Container(
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: bgBase,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: (widget.isOut ? Colors.white : p.accent)
                      .withValues(alpha: glow),
                  width: 0.75,
                ),
              ),
              alignment: Alignment.center,
              child: child,
            );
          },
          child: widget.emoji.isNotEmpty
              ? AppleEmojiGlyph(emoji: widget.emoji, size: 12)
              : SolarIcon(
                  'star',
                  size: 11,
                  color: widget.isOut ? Colors.white : p.accent,
                ),
        ),
      ),
    );
  }
}

class _MessageEffectBurstOverlay extends StatefulWidget {
  const _MessageEffectBurstOverlay({
    required this.burstSeq,
    required this.emoji,
    required this.accent,
    required this.animate,
    required this.child,
  });

  final int burstSeq;
  final String emoji;
  final Color accent;
  final bool animate;
  final Widget child;

  @override
  State<_MessageEffectBurstOverlay> createState() =>
      _MessageEffectBurstOverlayState();
}

class _MessageEffectBurstOverlayState
    extends State<_MessageEffectBurstOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  int _seed = 1;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 880),
    );
    if (widget.burstSeq > 0 && widget.animate) {
      _playBurst();
    }
  }

  @override
  void didUpdateWidget(covariant _MessageEffectBurstOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.burstSeq != oldWidget.burstSeq &&
        widget.burstSeq > 0 &&
        widget.animate) {
      _playBurst();
    }
  }

  void _playBurst() {
    _seed = widget.burstSeq * 7919 + widget.emoji.hashCode;
    _ctrl.forward(from: 0.0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) {
                if (!_ctrl.isAnimating && _ctrl.value == 0.0) {
                  return const SizedBox.shrink();
                }
                if (_ctrl.isCompleted) {
                  return const SizedBox.shrink();
                }
                final t = Curves.easeOutCubic.transform(_ctrl.value);
                final fade = (1.0 - ((_ctrl.value - 0.55) / 0.45).clamp(0.0, 1.0))
                    .clamp(0.0, 1.0);
                return Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _EffectBurstPainter(
                          t: t,
                          opacity: fade,
                          accent: widget.accent,
                          seed: _seed,
                        ),
                      ),
                    ),
                    for (var i = 0; i < 6; i++)
                      Positioned.fill(
                        child: Align(
                          alignment: Alignment(
                            math.cos((i / 6.0) * math.pi * 2 + 0.3) *
                                (0.35 + t * 0.85),
                            math.sin((i / 6.0) * math.pi * 2 + 0.3) *
                                (0.35 + t * 0.85),
                          ),
                          child: Opacity(
                            opacity: fade,
                            child: Transform.scale(
                              scale: 0.6 + 0.65 * math.sin(t * math.pi),
                              child: widget.emoji.isNotEmpty
                                  ? AppleEmojiGlyph(
                                      emoji: widget.emoji,
                                      size: 15,
                                    )
                                  : SolarIcon(
                                      'star',
                                      size: 13,
                                      color: widget.accent,
                                    ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _EffectBurstPainter extends CustomPainter {
  const _EffectBurstPainter({
    required this.t,
    required this.opacity,
    required this.accent,
    required this.seed,
  });

  final double t;
  final double opacity;
  final Color accent;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || opacity <= 0.01) {
      return;
    }
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final maxR = math.max(size.width, size.height) * 0.62;
    final rng = math.Random(seed);
    final paint = Paint()..style = PaintingStyle.fill;
    const colors = <Color>[
      Color(0xFFF5A623),
      Color(0xFFFF5E7E),
      Color(0xFF4CD964),
      Color(0xFF5AC8FA),
      Color(0xFFAF52DE),
    ];

    for (var i = 0; i < 20; i++) {
      final angle = (i / 20.0) * math.pi * 2 + (rng.nextDouble() - 0.5) * 0.3;
      final dist = maxR * (0.25 + 0.85 * rng.nextDouble()) * t;
      final radius = (1.6 + rng.nextDouble() * 2.2) * (1.0 - t * 0.35);
      final pos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist,
      );
      final c = i % 3 == 0 ? accent : colors[i % colors.length];
      paint.color = c.withValues(alpha: opacity * 0.9);
      canvas.drawCircle(pos, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _EffectBurstPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.opacity != opacity ||
      oldDelegate.seed != seed;
}

class _AnimatedSpoilerTextSpan extends StatefulWidget {
  const _AnimatedSpoilerTextSpan({
    required this.text,
    required this.style,
    required this.particleColor,
    required this.animate,
    required this.onReveal,
  });

  final String text;
  final TextStyle style;
  final Color particleColor;
  final bool animate;
  final VoidCallback onReveal;

  @override
  State<_AnimatedSpoilerTextSpan> createState() =>
      _AnimatedSpoilerTextSpanState();
}

class _AnimatedSpoilerTextSpanState extends State<_AnimatedSpoilerTextSpan>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _revealing = false;
  bool _tickerEnabled = true;
  Timer? _revealTimer;

  void _syncAnimation() {
    final shouldRun = widget.animate && !_revealing && _tickerEnabled;
    if (shouldRun && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!shouldRun && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.of(context);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _AnimatedSpoilerTextSpan oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _triggerReveal() {
    if (_revealing) {
      return;
    }
    setState(() => _revealing = true);
    final delay = ExteraMotion.animationsEnabled(context)
        ? const Duration(milliseconds: 160)
        : Duration.zero;
    if (delay == Duration.zero) {
      widget.onReveal();
    } else {
      _revealTimer = Timer(delay, () {
        if (mounted) {
          widget.onReveal();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fadeDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 160),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _triggerReveal,
        child: SelectionContainer.disabled(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                AnimatedOpacity(
                  opacity: _revealing ? 1.0 : 0.0,
                  duration: fadeDuration,
                  curve: Curves.easeOutCubic,
                  child: Text(widget.text, style: widget.style),
                ),
                AnimatedOpacity(
                  opacity: _revealing ? 0.0 : 1.0,
                  duration: fadeDuration,
                  curve: Curves.easeOutCubic,
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(sigmaX: 5.5, sigmaY: 5.5),
                        child: Text(widget.text, style: widget.style),
                      ),
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _SpoilerNoiseFieldPainter(
                              progress: _ctrl,
                              color: widget.particleColor,
                              seed: widget.text.hashCode,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SpoilerNoiseFieldPainter extends CustomPainter {
  _SpoilerNoiseFieldPainter({
    required this.progress,
    required this.color,
    required this.seed,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final paint = Paint()..style = PaintingStyle.fill;
    final count =
        math.max(10, (size.width * size.height / 30).round().clamp(10, 84));
    final t = progress.value * math.pi * 2;
    var state = seed == 0 ? 1337 : seed;
    for (var i = 0; i < count; i++) {
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final fx = (state % 1000) / 1000.0;
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final fy = (state % 1000) / 1000.0;
      final phase = (i * 0.6180339887) * math.pi * 2;
      final twinkle = 0.5 + 0.5 * math.sin(t * (1 + (i % 2)) + phase);
      final alpha = 0.18 + 0.72 * twinkle * twinkle;
      final dx = (fx * size.width) + math.sin(t * 0.7 + phase) * 2.0;
      final dy = (fy * size.height) + math.cos(t * 0.7 + phase) * 2.0;
      paint.color = color.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset(dx.clamp(0, size.width), dy.clamp(0, size.height)),
        0.95 + (i % 3) * 0.35,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpoilerNoiseFieldPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.seed != seed;
}

class _InlineCurrencyHighlightPill extends StatefulWidget {
  const _InlineCurrencyHighlightPill({
    required this.text,
    required this.match,
    required this.palette,
    required this.isOut,
    required this.textStyle,
    required this.onTapRect,
  });

  final String text;
  final CurrencyMatch match;
  final ExteraPalette palette;
  final bool isOut;
  final TextStyle textStyle;
  final ValueChanged<Rect> onTapRect;

  @override
  State<_InlineCurrencyHighlightPill> createState() =>
      _InlineCurrencyHighlightPillState();
}

class _InlineCurrencyHighlightPillState
    extends State<_InlineCurrencyHighlightPill> {
  bool _hovered = false;

  void _handleTap() {
    final ro = context.findRenderObject();
    if (ro is RenderBox && ro.hasSize) {
      final topLeft = ro.localToGlobal(Offset.zero);
      widget.onTapRect(topLeft & ro.size);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bgAlpha = widget.isOut
        ? (_hovered ? 0.26 : 0.16)
        : (_hovered ? 0.20 : 0.11);
    final pillBg = (widget.isOut ? Colors.white : p.accent)
        .withValues(alpha: bgAlpha);

    return Tooltip(
      message: widget.match.formattedResult,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
            decoration: BoxDecoration(
              color: pillBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              widget.text,
              style: widget.textStyle,
            ),
          ),
        ),
      ),
    );
  }
}
