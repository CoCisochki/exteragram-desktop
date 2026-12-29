part of '../message_bubble.dart';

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

extension _MessageBubbleActions on _MessageBubbleState {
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
      _setState(() {});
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
    final centerX =
        anchorRect.center.dx.clamp(96.0, math.max(96.0, screen.width - 96.0));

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
            left: (centerX - 140.0)
                .clamp(12.0, math.max(12.0, screen.width - 292.0)),
            top: top.clamp(
              12.0,
              math.max(12.0, screen.height - approxHeight - 12.0),
            ),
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

  void _snapBackSwipe([double velocityX = 0.0]) {
    _swipeRawDx = 0.0;
    _swipeThresholdHit = false;
    if (!ExteraMotion.animationsEnabled(context)) {
      _swipeCtrl.stop();
      _setState(() => _swipeOffset = 0.0);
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
    final progress = (_swipeOffset.abs() / _MessageBubbleState._kSwipeTriggerThreshold).clamp(0.0, 1.0);
    final triggered = _swipeOffset.abs() >= _MessageBubbleState._kSwipeTriggerThreshold;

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
                final next = -_MessageBubbleState._kSwipeMaxOffset *
                    (1.0 - math.exp(-absDx / _MessageBubbleState._kSwipeMaxOffset));
                if (next != _swipeOffset) {
                  final hit = next.abs() >= _MessageBubbleState._kSwipeTriggerThreshold;
                  _setState(() {
                    _swipeOffset = next;
                    _swipeThresholdHit = hit;
                  });
                }
              }
              ..onEnd = (details) {
                final shouldFire = _swipeThresholdHit ||
                    _swipeOffset.abs() >= _MessageBubbleState._kSwipeTriggerThreshold;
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

  bool _isWidePost(ChatMessage msg, ExteraConfig config) {
    return config.widePosts &&
        (widget.isChannel || msg.viewsCount > 0 || msg.postAuthor.isNotEmpty);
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
}
