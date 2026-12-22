import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../services/currency_converter_service.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/desktop_shortcuts.dart';
import 'animated_custom_emoji.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'mini_app_launcher.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';
import 'star_gift_shop_modal.dart';

class ComposerBar extends StatefulWidget {
  const ComposerBar({
    super.key,
    required this.palette,
    required this.config,
    this.store,
    this.peerInfo,
    required this.controller,
    required this.focusNode,
    required this.replyingTo,
    this.replyThumb,
    required this.onCancelReply,
    required this.onSend,
    this.onSendSilent,
    this.onScheduleSend,
    this.onOpenScheduled,
    this.onCreatePoll,
    this.onToast,
    this.sendWithCtrlEnter = false,
    this.editingMessage,
    this.onCancelEdit,
    this.onPickFile,
    this.onPasteImage,
    this.onToggleEmojiPicker,
    this.emojiPickerOpen = false,
    this.pendingAttachments = const <String>[],
    this.onRemoveAttachment,
    this.onClearAttachments,
    this.onTyping,
    this.voiceRecord = const VoiceRecordState.idle(),
    this.onStartVoiceRecord,
    this.onStopVoiceRecord,
    this.onEditLastMessage,
    this.suggestEmoji = true,
    this.stagedCustomEmojis = const <({int docId, String fallback})>[],
    this.replyQuote = '',
    this.onClearReplyQuote,
    this.disableWebPreview = false,
    this.onToggleDisableWebPreview,
    this.invertMedia = false,
    this.onToggleInvertMedia,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore? store;
  final PeerInfo? peerInfo;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ChatMessage? replyingTo;
  final Uint8List? replyThumb;
  final VoidCallback onCancelReply;
  final VoidCallback onSend;
  final VoidCallback? onSendSilent;
  final VoidCallback? onScheduleSend;
  final VoidCallback? onOpenScheduled;
  final VoidCallback? onCreatePoll;
  final ValueChanged<String>? onToast;
  final bool sendWithCtrlEnter;
  final ChatMessage? editingMessage;
  final VoidCallback? onCancelEdit;
  final VoidCallback? onPickFile;
  final VoidCallback? onPasteImage;
  final VoidCallback? onToggleEmojiPicker;
  final bool emojiPickerOpen;
  final List<String> pendingAttachments;
  final ValueChanged<int>? onRemoveAttachment;
  final VoidCallback? onClearAttachments;
  final VoidCallback? onTyping;
  final VoiceRecordState voiceRecord;
  final VoidCallback? onStartVoiceRecord;
  final ValueChanged<bool>? onStopVoiceRecord;
  final VoidCallback? onEditLastMessage;
  final bool suggestEmoji;
  final List<({int docId, String fallback})> stagedCustomEmojis;
  final String replyQuote;
  final VoidCallback? onClearReplyQuote;
  final bool disableWebPreview;
  final ValueChanged<bool>? onToggleDisableWebPreview;
  final bool invertMedia;
  final ValueChanged<bool>? onToggleInvertMedia;

  @override
  State<ComposerBar> createState() => _ComposerBarState();
}

class _ComposerBarState extends State<ComposerBar> {
  static final RegExp _kInlineBotPattern =
      RegExp(r'^@([a-zA-Z0-9_]{3,})\s+(.*)$', dotAll: true);

  bool _formattingBarOpen = false;
  bool _replyKeyboardExpanded = true;
  int _lastReplyKbPeerId = 0;
  int _autocompleteIndex = 0;
  String _dismissedAutocompleteSignature = '';

  Timer? _slowmodeTimer;
  int _slowmodeRemaining = 0;
  int _lastSyncedSlowmodePeerId = 0;
  int _lastSendAsLoadedPeerId = 0;
  bool _sendAsPopupOpen = false;
  bool _attachMenuOpen = false;
  bool _videoNoteMode = false;

  Timer? _inlineDebounceTimer;
  String _lastInlineQueryKey = '';
  bool _inlinePopupActive = false;

  Timer? _spellcheckTimer;
  String _spellcheckWord = '';
  int _spellcheckStart = -1;
  int _spellcheckEnd = -1;
  List<String> _spellcheckSuggestions = const <String>[];
  String _dismissedSpellcheckWord = '';
  bool _spellcheckMisspelled = false;

  InlineEvalResult? _inlineCurrencyResult;
  String _dismissedInlineCurrencyText = '';

  MessageEffectItem? _selectedEffect;

  int? _micPointerId;
  Offset _micOrigin = Offset.zero;
  Timer? _micHoldTimer;
  bool _micHoldStarted = false;
  bool _voiceLocked = false;
  Offset _voiceDragOffset = Offset.zero;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChangedForInline);
    CurrencyConverterService.instance.addListener(_onCurrencyRatesUpdated);
    widget.store?.spellcheckSuggestionsNotifier
        .addListener(_onSpellcheckSuggestions);
    _syncSlowmodeFromPeerInfo(force: true);
    _maybeLoadSendAsPeers();
  }

  @override
  void didUpdateWidget(covariant ComposerBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChangedForInline);
      widget.controller.addListener(_onControllerChangedForInline);
    }
    if (oldWidget.store != widget.store) {
      oldWidget.store?.spellcheckSuggestionsNotifier
          .removeListener(_onSpellcheckSuggestions);
      widget.store?.spellcheckSuggestionsNotifier
          .addListener(_onSpellcheckSuggestions);
    }
    final nextPeerId =
        widget.peerInfo?.peerId ?? widget.store?.activePeerId ?? 0;
    if (nextPeerId != _lastReplyKbPeerId) {
      _lastReplyKbPeerId = nextPeerId;
      _replyKeyboardExpanded = true;
      _autocompleteIndex = 0;
      _dismissedAutocompleteSignature = '';
      _lastInlineQueryKey = '';
      _inlinePopupActive = false;
      _inlineDebounceTimer?.cancel();
      _spellcheckTimer?.cancel();
      _spellcheckWord = '';
      _spellcheckSuggestions = const <String>[];
      _spellcheckMisspelled = false;
      _selectedEffect = null;
      widget.store?.clearInlineBotResults();
    }
    if (widget.editingMessage != null && _selectedEffect != null) {
      _selectedEffect = null;
    }
    if (oldWidget.voiceRecord.recording && !widget.voiceRecord.recording) {
      _micHoldTimer?.cancel();
      _micPointerId = null;
      _micHoldStarted = false;
      _voiceLocked = false;
      _voiceDragOffset = Offset.zero;
    }
    _syncSlowmodeFromPeerInfo(
      force: nextPeerId != _lastSyncedSlowmodePeerId ||
          oldWidget.peerInfo?.slowmodeSecondsLeft !=
              widget.peerInfo?.slowmodeSecondsLeft,
    );
    _maybeLoadSendAsPeers();
  }

  void _maybeLoadSendAsPeers() {
    final store = widget.store;
    final info = widget.peerInfo ?? store?.peerInfo;
    final peerId = info?.peerId ?? store?.activePeerId ?? 0;
    if (store == null || peerId == 0) {
      return;
    }
    final kind = info?.peerKind ?? '';
    if (kind != 'group' && kind != 'channel') {
      return;
    }
    if (_lastSendAsLoadedPeerId == peerId) {
      return;
    }
    _lastSendAsLoadedPeerId = peerId;
    store.loadSendAsPeers(peerId);
  }

  static String _initialsForTitle(String title) {
    final parts = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .toList();
    if (parts.isEmpty) {
      return '?';
    }
    return parts.map((p) => p[0].toUpperCase()).join();
  }

  Widget _buildSendAsSlot(ExteraPalette p, {required double height}) {
    final store = widget.store;
    if (store == null) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<int>(
      valueListenable: store.composerTick,
      builder: (context, _, __) {
        final peerId = widget.peerInfo?.peerId ?? store.activePeerId;
        final peers = peerId != 0
            ? store.sendAsPeersFor(peerId)
            : const <SendAsPeerItem>[];
        if (peers.length <= 1) {
          return const SizedBox.shrink();
        }
        final chosenId = store.sendAsChosenFor(peerId);
        SendAsPeerItem chosen = peers.first;
        for (final item in peers) {
          if (item.peerId == chosenId) {
            chosen = item;
            break;
          }
        }
        return Builder(
          builder: (anchorCtx) => Tooltip(
            message: 'Send message as ${chosen.title}',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _openSendAsPopup(
                  anchorCtx,
                  peerId,
                  peers,
                  chosen.peerId,
                ),
                child: SizedBox(
                  width: 38,
                  height: height,
                  child: Center(
                    child: _sendAsPopupOpen
                        ? Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: SolarIcon(
                                'close',
                                size: 15,
                                color: p.accent,
                              ),
                            ),
                          )
                        : Container(
                            padding: const EdgeInsets.all(1.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: p.accent.withValues(alpha: 0.5),
                                width: 1.2,
                              ),
                            ),
                            child: PeerAvatar(
                              size: 26,
                              colorIndex: chosen.peerId,
                              initials: _initialsForTitle(chosen.title),
                              avatarCorners: 28.0,
                              store: store,
                              peerId: chosen.peerId,
                              hasAvatar: chosen.peerId != 0,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openSendAsPopup(
    BuildContext anchorCtx,
    int peerId,
    List<SendAsPeerItem> peers,
    int chosenPeerId,
  ) async {
    final store = widget.store;
    if (store == null) {
      return;
    }
    final anchorBox = anchorCtx.findRenderObject() as RenderBox?;
    final overlayBox = Overlay.of(anchorCtx, rootOverlay: true)
        .context
        .findRenderObject() as RenderBox?;
    if (anchorBox == null || overlayBox == null) {
      return;
    }
    final anchorTopLeft =
        anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    const popupWidth = 272.0;
    const maxPopupHeight = 328.0;
    final left = (anchorTopLeft.dx + 12.0)
        .clamp(12.0, (overlayBox.size.width - popupWidth - 12.0).clamp(12.0, double.infinity));
    final bottom = (overlayBox.size.height - anchorTopLeft.dy + 8.0)
        .clamp(12.0, overlayBox.size.height - 120.0);
    final enabledMotion = ExteraMotion.animationsEnabled(context);

    setState(() => _sendAsPopupOpen = true);
    try {
      await showExteraDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close send message as',
        barrierColor: Colors.transparent,
        transitionDuration:
            enabledMotion ? ExteraSprings.snappyDuration : Duration.zero,
        reverseTransitionDuration:
            enabledMotion ? ExteraSprings.dismissDuration : Duration.zero,
        transitionBuilder: (_, animation, __, child) {
          if (!enabledMotion) {
            return child;
          }
          final isClosing = animation.status == AnimationStatus.reverse;
          final curved = CurvedAnimation(
            parent: animation,
            curve: isClosing ? Curves.easeIn : ExteraSprings.snappy,
          );
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: isClosing ? Curves.easeIn : Curves.easeOutCubic,
            ),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
              alignment: Alignment.bottomLeft,
              child: child,
            ),
          );
        },
        builder: (dialogCtx) {
          return Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(dialogCtx).pop(),
                  onSecondaryTap: () => Navigator.of(dialogCtx).pop(),
                ),
              ),
              Positioned(
                left: left,
                bottom: bottom,
                width: popupWidth,
                child: Material(
                  type: MaterialType.transparency,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: maxPopupHeight),
                    child: GlassSurface(
                      palette: p,
                      baseColor: p.elevatedBg,
                      surfaceStyle: surfaceStyle,
                      outlineStyle: outlineStyle,
                      borderRadius: BorderRadius.circular(18),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                            child: Text(
                              'Send message as...',
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          Flexible(
                            child: ListView.builder(
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              itemCount: peers.length,
                              itemBuilder: (context, idx) {
                                final item = peers[idx];
                                final isChosen = item.peerId == chosenPeerId;
                                return _SendAsPeerRow(
                                  item: item,
                                  isChosen: isChosen,
                                  palette: p,
                                  store: store,
                                  fontFamily: fontFamily,
                                  onTap: () {
                                    Navigator.of(dialogCtx).pop();
                                    store.setSendAsPeer(peerId, item.peerId);
                                  },
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    } finally {
      if (mounted) {
        setState(() => _sendAsPopupOpen = false);
      }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChangedForInline);
    CurrencyConverterService.instance.removeListener(_onCurrencyRatesUpdated);
    widget.store?.spellcheckSuggestionsNotifier
        .removeListener(_onSpellcheckSuggestions);
    _slowmodeTimer?.cancel();
    _inlineDebounceTimer?.cancel();
    _spellcheckTimer?.cancel();
    _micHoldTimer?.cancel();
    super.dispose();
  }

  void _syncSlowmodeFromPeerInfo({bool force = false}) {
    final info = widget.peerInfo;
    final peerId = info?.peerId ?? widget.store?.activePeerId ?? 0;
    if (peerId != _lastSyncedSlowmodePeerId) {
      _lastSyncedSlowmodePeerId = peerId;
      _slowmodeTimer?.cancel();
      _slowmodeRemaining = info?.slowmodeSecondsLeft ?? 0;
      if (_slowmodeRemaining > 0) {
        _startSlowmodeTimer();
      }
      return;
    }
    if (force && info != null && info.slowmodeSecondsLeft > 0) {
      if (info.slowmodeSecondsLeft > _slowmodeRemaining) {
        _slowmodeRemaining = info.slowmodeSecondsLeft;
        _startSlowmodeTimer();
      }
    }
  }

  void _startSlowmodeTimer([int? initialSeconds]) {
    if (initialSeconds != null && initialSeconds > 0) {
      _slowmodeRemaining = initialSeconds;
    }
    _slowmodeTimer?.cancel();
    if (_slowmodeRemaining <= 0) {
      return;
    }
    _slowmodeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_slowmodeRemaining <= 1) {
        timer.cancel();
        setState(() => _slowmodeRemaining = 0);
      } else {
        setState(() => _slowmodeRemaining--);
      }
    });
  }

  static String _formatSlowmode(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  void _handleSend() {
    if (_slowmodeRemaining > 0 && widget.editingMessage == null) {
      widget.onToast?.call(
        'Slowmode active (${_formatSlowmode(_slowmodeRemaining)})',
      );
      return;
    }
    final effect = _selectedEffect;
    final store = widget.store;
    final peerId = widget.peerInfo?.peerId ?? store?.activePeerId ?? 0;
    final rawText = widget.controller.text;
    if (effect != null &&
        widget.editingMessage == null &&
        store != null &&
        peerId != 0 &&
        rawText.trim().isNotEmpty &&
        widget.pendingAttachments.isEmpty) {
      store.sendMessageWithEffect(
        peerId,
        rawText,
        replyToMsgId: widget.replyingTo?.msgId ?? 0,
        effectId: effect.effectId,
      );
      widget.controller.clear();
      setState(() => _selectedEffect = null);
    } else {
      widget.onSend();
    }
    final sm = widget.peerInfo?.slowmodeSeconds ?? 0;
    if (sm > 0 && widget.editingMessage == null) {
      setState(() => _slowmodeRemaining = sm);
      _startSlowmodeTimer();
    }
  }

  static final RegExp _kSpellWordChar = RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿА-Яа-яЁё'-]");

  void _onSpellcheckSuggestions() {
    if (!mounted) {
      return;
    }
    final payload = widget.store?.spellcheckSuggestionsNotifier.value;
    if (payload == null) {
      return;
    }
    final word = (payload['word'] as String? ?? '').trim();
    if (word.isEmpty || word != _spellcheckWord) {
      return;
    }
    final correct = payload['correct'] as bool? ?? true;
    final misspelled = (payload['misspelled'] as bool?) ?? !correct;
    final rawList = payload['suggestions'] as List<dynamic>? ?? const [];
    final suggestions = rawList
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .take(5)
        .toList(growable: false);
    if (!misspelled) {
      if (_spellcheckMisspelled || _spellcheckSuggestions.isNotEmpty) {
        setState(() {
          _spellcheckMisspelled = false;
          _spellcheckSuggestions = const <String>[];
        });
      }
      return;
    }
    setState(() {
      _spellcheckMisspelled = true;
      _spellcheckSuggestions = suggestions;
    });
  }

  void _scheduleSpellcheck() {
    final store = widget.store;
    if (store == null || !store.coreSettings.spellcheckerEnabled) {
      if (_spellcheckMisspelled || _spellcheckSuggestions.isNotEmpty) {
        setState(() {
          _spellcheckMisspelled = false;
          _spellcheckSuggestions = const <String>[];
        });
      }
      return;
    }
    final value = widget.controller.value;
    final text = value.text;
    final cursor = value.selection.baseOffset;
    if (text.isEmpty || cursor <= 0 || cursor > text.length) {
      _spellcheckTimer?.cancel();
      if (_spellcheckMisspelled) {
        setState(() {
          _spellcheckMisspelled = false;
          _spellcheckSuggestions = const <String>[];
        });
      }
      return;
    }

    var probe = cursor - 1;
    // If user just typed whitespace/punctuation, inspect the finished word before it.
    if (!_kSpellWordChar.hasMatch(text[probe])) {
      while (probe >= 0 && !_kSpellWordChar.hasMatch(text[probe])) {
        probe--;
      }
    }
    if (probe < 0) {
      return;
    }
    var start = probe;
    while (start > 0 && _kSpellWordChar.hasMatch(text[start - 1])) {
      start--;
    }
    var end = probe + 1;
    while (end < text.length && _kSpellWordChar.hasMatch(text[end])) {
      end++;
    }
    if (start > 0 &&
        (text[start - 1] == '@' ||
            text[start - 1] == '/' ||
            text[start - 1] == '#')) {
      return;
    }
    final word = text.substring(start, end);
    if (word.length < 3 || word == _dismissedSpellcheckWord) {
      if (_spellcheckMisspelled) {
        setState(() {
          _spellcheckMisspelled = false;
          _spellcheckSuggestions = const <String>[];
        });
      }
      return;
    }
    if (word == _spellcheckWord && start == _spellcheckStart) {
      return;
    }
    _spellcheckWord = word;
    _spellcheckStart = start;
    _spellcheckEnd = end;
    _spellcheckMisspelled = false;
    _spellcheckSuggestions = const <String>[];
    _spellcheckTimer?.cancel();
    _spellcheckTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) {
        return;
      }
      store.spellcheckAction(<String, dynamic>{
        'action': 'check_word',
        'word': word,
      });
    });
  }

  void _replaceSpellcheckWord(String replacement) {
    final text = widget.controller.text;
    if (_spellcheckStart < 0 ||
        _spellcheckEnd > text.length ||
        _spellcheckStart >= _spellcheckEnd) {
      return;
    }
    if (text.substring(_spellcheckStart, _spellcheckEnd) != _spellcheckWord) {
      return;
    }
    final nextText = text.replaceRange(
      _spellcheckStart,
      _spellcheckEnd,
      replacement,
    );
    final nextOffset = _spellcheckStart + replacement.length;
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
    setState(() {
      _spellcheckMisspelled = false;
      _spellcheckSuggestions = const <String>[];
      _spellcheckWord = '';
    });
    widget.focusNode.requestFocus();
  }

  Widget _buildSpellcheckBar(ExteraPalette p, {required bool floating}) {
    if (!_spellcheckMisspelled ||
        _spellcheckWord.isEmpty ||
        !(widget.store?.coreSettings.spellcheckerEnabled ?? false)) {
      return const SizedBox.shrink();
    }
    final ff = ExteraTypography.fontFamily(widget.config.fontMode);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        floating ? 14 : 10,
        0,
        floating ? 14 : 10,
        6,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: p.composerBg.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.divider),
        ),
        child: Row(
          children: <Widget>[
            SolarIcon('edit', size: 13, color: p.danger),
            const SizedBox(width: 6),
            Text(
              _spellcheckWord,
              style: TextStyle(
                color: p.danger,
                fontSize: 12.0,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
                decorationStyle: TextDecorationStyle.wavy,
                fontFamily: ff,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final s in _spellcheckSuggestions) ...<Widget>[
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => _replaceSpellcheckWord(s),
                          child: Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: p.accentSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              s,
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 12.0,
                                fontWeight: FontWeight.w500,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () {
                          final word = _spellcheckWord;
                          widget.store?.spellcheckAction(<String, dynamic>{
                            'action': 'add_word',
                            'word': word,
                          });
                          setState(() {
                            _dismissedSpellcheckWord = word;
                            _spellcheckMisspelled = false;
                            _spellcheckSuggestions = const <String>[];
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: p.hoverRow,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Add',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11.4,
                              fontWeight: FontWeight.w500,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => setState(() {
                  _dismissedSpellcheckWord = _spellcheckWord;
                  _spellcheckMisspelled = false;
                  _spellcheckSuggestions = const <String>[];
                }),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: SolarIcon('close', size: 13, color: p.textSecondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _onCurrencyRatesUpdated() {
    if (!mounted) {
      return;
    }
    _evaluateInlineCurrency();
  }

  void _evaluateInlineCurrency() {
    final cfg = widget.config;
    final text = widget.controller.text;
    if (!cfg.inlineCurrencyEnabled ||
        widget.editingMessage != null ||
        text.isEmpty ||
        text == _dismissedInlineCurrencyText ||
        !text.trimRight().endsWith('=')) {
      if (_inlineCurrencyResult != null) {
        setState(() => _inlineCurrencyResult = null);
      }
      return;
    }
    final tonUsd = widget.store?.walletState.tonUsdRate ?? 0.0;
    CurrencyConverterService.instance.ensureFresh(
      tonUsd: tonUsd > 0 ? tonUsd : null,
    );
    final targetCurr = CurrencyConverterService.instance.resolveTargetCurrency(
      cfg,
      selfPhone: widget.store?.session.selfPhone,
    );
    final nextEval =
        CurrencyConverterService.instance.evaluateComposerTrailingEquals(
      text,
      targetCurrency: targetCurr,
    );
    if (nextEval?.formattedResult != _inlineCurrencyResult?.formattedResult ||
        nextEval?.expressionStart != _inlineCurrencyResult?.expressionStart ||
        nextEval?.expressionEnd != _inlineCurrencyResult?.expressionEnd ||
        nextEval?.insertText != _inlineCurrencyResult?.insertText) {
      setState(() => _inlineCurrencyResult = nextEval);
    }
  }

  void _applyInlineCurrencyEval(InlineEvalResult eval) {
    final text = widget.controller.text;
    final start = eval.expressionStart.clamp(0, text.length);
    final end = eval.expressionEnd.clamp(start, text.length);
    final hasTrailingEq = end > start && text[end - 1] == '=';
    final replaceStart =
        (hasTrailingEq && eval.insertText.startsWith('=')) ? end - 1 : start;
    final nextText = text.replaceRange(replaceStart, end, eval.insertText);
    final nextOffset = replaceStart + eval.insertText.length;
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
    setState(() {
      _inlineCurrencyResult = null;
      _dismissedInlineCurrencyText = nextText;
    });
    widget.focusNode.requestFocus();
  }

  void _onControllerChangedForInline() {
    if (widget.controller.text != _dismissedInlineCurrencyText) {
      _dismissedInlineCurrencyText = '';
    }
    _evaluateInlineCurrency();
    _scheduleSpellcheck();
    final store = widget.store;
    final peerId = widget.peerInfo?.peerId ?? store?.activePeerId ?? 0;
    if (store == null || peerId == 0 || widget.editingMessage != null) {
      if (_inlinePopupActive) {
        _inlinePopupActive = false;
        _lastInlineQueryKey = '';
        _inlineDebounceTimer?.cancel();
        store?.clearInlineBotResults();
      }
      return;
    }
    final text = widget.controller.text;
    final match = _kInlineBotPattern.firstMatch(text);
    if (match == null) {
      if (_inlinePopupActive) {
        _inlinePopupActive = false;
        _lastInlineQueryKey = '';
        _inlineDebounceTimer?.cancel();
        store.clearInlineBotResults();
      }
      return;
    }
    final bot = match.group(1)!;
    final query = match.group(2) ?? '';
    final key = '$peerId:$bot:$query';
    _inlinePopupActive = true;
    if (key == _lastInlineQueryKey) {
      return;
    }
    _lastInlineQueryKey = key;
    _inlineDebounceTimer?.cancel();
    _inlineDebounceTimer = Timer(const Duration(milliseconds: 320), () {
      if (!mounted) return;
      store.queryInlineBot(peerId, bot, query);
    });
  }

  void _toggleReplyKeyboard() {
    setState(() => _replyKeyboardExpanded = !_replyKeyboardExpanded);
  }

  List<_AutocompleteItem> _resolveAutocompleteItems(
    _AutocompleteToken? token,
  ) {
    if (token == null) {
      return const <_AutocompleteItem>[];
    }
    final store = widget.store;
    final info = widget.peerInfo ?? store?.peerInfo;
    final q = token.query.toLowerCase();
    final items = <_AutocompleteItem>[];
    final seen = <String>{};

    if (token.trigger == '/') {
      final cmds = info?.botCommands ?? const [];
      for (final c in cmds) {
        if (q.isEmpty ||
            c.command.toLowerCase().contains(q) ||
            c.description.toLowerCase().contains(q)) {
          final insert = '/${c.command}';
          if (seen.add(insert.toLowerCase())) {
            items.add(
              _AutocompleteItem(
                insertText: insert,
                title: insert,
                subtitle: c.description,
                icon: 'bot',
              ),
            );
          }
          if (items.length >= 8) break;
        }
      }
      return items;
    }

    if (token.trigger == '@') {
      final peerId = info?.peerId ?? store?.activePeerId ?? 0;
      if (store != null && peerId != 0) {
        final cachedParticipants = <ChatParticipantItem>[
          ...store.chatParticipantsFor(peerId, 'recent'),
          ...store.chatParticipantsFor(peerId, 'admins'),
        ];
        final seenPeerIds = <int>{};
        final participantById = <int, ChatParticipantItem>{};
        for (final pt in cachedParticipants) {
          if (pt.peerId != 0) {
            participantById.putIfAbsent(pt.peerId, () => pt);
          }
        }
        String mentionInsertFor(int id, String username, String displayName) {
          if (username.isNotEmpty) {
            return '@$username';
          }
          final clean = displayName.trim().isNotEmpty
              ? displayName.trim()
              : 'User';
          final bareId = ((id >> 48) & 0xFF) == 0 ? (id & 0xFFFFFFFFFFFF) : 0;
          if (bareId != 0) {
            final safeLabel = clean.replaceAll('[', '(').replaceAll(']', ')');
            return '[$safeLabel](tg://user?id=$bareId)';
          }
          return '@$clean';
        }
        for (final pt in cachedParticipants) {
          final insert = mentionInsertFor(pt.peerId, pt.username, pt.name);
          final dedupeKey = pt.username.isNotEmpty
              ? '@${pt.username.toLowerCase()}'
              : 'id:${pt.peerId != 0 ? pt.peerId : pt.name.toLowerCase()}';
          final hay = '${pt.username} ${pt.name}'.toLowerCase();
          if (q.isEmpty || hay.contains(q)) {
            if ((pt.peerId == 0 || seenPeerIds.add(pt.peerId)) &&
                seen.add(dedupeKey)) {
              items.add(
                _AutocompleteItem(
                  insertText: insert,
                  title: pt.name.isNotEmpty ? pt.name : insert,
                  subtitle: pt.username.isNotEmpty ? '@${pt.username}' : '',
                  icon: 'profile',
                ),
              );
            }
            if (items.length >= 8) break;
          }
        }
        if (items.length < 8) {
          final msgs = store.messages;
          for (var i = msgs.length - 1; i >= 0 && items.length < 8; i--) {
            final m = msgs[i];
            if (m.isService || m.fromName.trim().isEmpty) continue;
            if (m.fromId != 0 && seenPeerIds.contains(m.fromId)) continue;
            final known = m.fromId != 0 ? participantById[m.fromId] : null;
            final uname = known?.username ?? '';
            final display = m.fromName.trim();
            final insert = mentionInsertFor(m.fromId, uname, display);
            final dedupeKey = uname.isNotEmpty
                ? '@${uname.toLowerCase()}'
                : 'id:${m.fromId != 0 ? m.fromId : display.toLowerCase()}';
            if (q.isEmpty ||
                display.toLowerCase().contains(q) ||
                uname.toLowerCase().contains(q)) {
              if ((m.fromId == 0 || seenPeerIds.add(m.fromId)) &&
                  seen.add(dedupeKey)) {
                items.add(
                  _AutocompleteItem(
                    insertText: insert,
                    title: display,
                    subtitle: uname.isNotEmpty ? '@$uname' : '',
                    icon: 'profile',
                  ),
                );
              }
            }
          }
        }
      }
      return items;
    }

    if (token.trigger == '#' && store != null) {
      final msgs = store.messages;
      final re = RegExp(r'#([A-Za-z0-9_\u0400-\u04FF]{1,40})');
      final lowerBound = msgs.length > 250 ? msgs.length - 250 : 0;
      for (var i = msgs.length - 1; i >= lowerBound; i--) {
        final txt = msgs[i].text;
        if (!txt.contains('#')) continue;
        for (final m in re.allMatches(txt)) {
          final tag = '#${m.group(1)!}';
          if (q.isEmpty || m.group(1)!.toLowerCase().startsWith(q)) {
            if (seen.add(tag.toLowerCase())) {
              items.add(
                _AutocompleteItem(
                  insertText: tag,
                  title: tag,
                  subtitle: '',
                  icon: 'search',
                ),
              );
              if (items.length >= 8) return items;
            }
          }
        }
      }
    }
    return items;
  }

  void _applyAutocompleteItem(_AutocompleteToken token, _AutocompleteItem item) {
    final text = widget.controller.text;
    final safeStart = token.start.clamp(0, text.length);
    final safeEnd = token.end.clamp(safeStart, text.length);
    final replacement = '${item.insertText} ';
    final nextText = text.replaceRange(safeStart, safeEnd, replacement);
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection:
          TextSelection.collapsed(offset: safeStart + replacement.length),
    );
    setState(() {
      _autocompleteIndex = 0;
      _dismissedAutocompleteSignature = '';
    });
    widget.focusNode.requestFocus();
  }

  KeyEventResult _handleAutocompleteKey(KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final inlineEval = _inlineCurrencyResult;
    if (inlineEval != null) {
      final pk = event.physicalKey;
      final hw = HardwareKeyboard.instance;
      if (pk == PhysicalKeyboardKey.space &&
          !hw.isControlPressed &&
          !hw.isMetaPressed &&
          !hw.isAltPressed) {
        final val = widget.controller.value;
        final caret = val.selection.isValid && val.selection.isCollapsed
            ? val.selection.start
            : val.text.length;
        if (caret == val.text.length && val.text.trimRight().endsWith('=')) {
          _applyInlineCurrencyEval(inlineEval);
          return KeyEventResult.handled;
        }
      }
      if (pk == PhysicalKeyboardKey.escape) {
        setState(() {
          _dismissedInlineCurrencyText = widget.controller.text;
          _inlineCurrencyResult = null;
        });
        return KeyEventResult.handled;
      }
    }
    final tok = _ComposerAutocompleteHelper.match(
      widget.controller.value.text,
      widget.controller.value.selection,
    );
    if (tok == null || tok.signature == _dismissedAutocompleteSignature) {
      return KeyEventResult.ignored;
    }
    final items = _resolveAutocompleteItems(tok);
    if (items.isEmpty) {
      return KeyEventResult.ignored;
    }
    final pk = event.physicalKey;
    final hw = HardwareKeyboard.instance;
    if (pk == PhysicalKeyboardKey.arrowUp) {
      setState(() {
        _autocompleteIndex =
            (_autocompleteIndex - 1 + items.length) % items.length;
      });
      return KeyEventResult.handled;
    }
    if (pk == PhysicalKeyboardKey.arrowDown) {
      setState(() {
        _autocompleteIndex = (_autocompleteIndex + 1) % items.length;
      });
      return KeyEventResult.handled;
    }
    if (pk == PhysicalKeyboardKey.escape) {
      setState(() {
        _dismissedAutocompleteSignature = tok.signature;
        _autocompleteIndex = 0;
      });
      return KeyEventResult.handled;
    }
    if ((pk == PhysicalKeyboardKey.tab ||
            ((pk == PhysicalKeyboardKey.enter ||
                    pk == PhysicalKeyboardKey.numpadEnter) &&
                !hw.isShiftPressed &&
                !hw.isControlPressed &&
                !hw.isMetaPressed))) {
      final idx = _autocompleteIndex.clamp(0, items.length - 1);
      _applyAutocompleteItem(tok, items[idx]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _toggleFormattingBar() {
    setState(() => _formattingBarOpen = !_formattingBarOpen);
    widget.focusNode.requestFocus();
  }

  void _applyWrapFormat(String prefix, String suffix) {
    final value = widget.controller.value;
    final text = value.text;
    final sel = value.selection;
    final rawStart = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final rawEnd = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final start = rawStart <= rawEnd ? rawStart : rawEnd;
    final end = rawStart <= rawEnd ? rawEnd : rawStart;

    if (start == end) {
      final inserted = '$prefix$suffix';
      final nextText = text.replaceRange(start, end, inserted);
      widget.controller.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: start + prefix.length),
      );
    } else {
      final selected = text.substring(start, end);
      final alreadyWrappedInside = selected.startsWith(prefix) &&
          selected.endsWith(suffix) &&
          selected.length >= prefix.length + suffix.length;
      final alreadyWrappedOutside = start >= prefix.length &&
          end + suffix.length <= text.length &&
          text.substring(start - prefix.length, start) == prefix &&
          text.substring(end, end + suffix.length) == suffix;

      if (alreadyWrappedInside) {
        final inner = selected.substring(
          prefix.length,
          selected.length - suffix.length,
        );
        final nextText = text.replaceRange(start, end, inner);
        widget.controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection(
            baseOffset: start,
            extentOffset: start + inner.length,
          ),
        );
      } else if (alreadyWrappedOutside) {
        final nextText = text.replaceRange(
          start - prefix.length,
          end + suffix.length,
          selected,
        );
        widget.controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection(
            baseOffset: start - prefix.length,
            extentOffset: end - prefix.length,
          ),
        );
      } else {
        final wrapped = '$prefix$selected$suffix';
        final nextText = text.replaceRange(start, end, wrapped);
        widget.controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection(
            baseOffset: start + prefix.length,
            extentOffset: start + prefix.length + selected.length,
          ),
        );
      }
    }
    widget.focusNode.requestFocus();
  }

  void _toggleLinePrefix(String prefix, {String? alternatePrefix}) {
    final value = widget.controller.value;
    final text = value.text;
    final sel = value.selection;
    final rawStart = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final rawEnd = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final start = rawStart <= rawEnd ? rawStart : rawEnd;
    final end = rawStart <= rawEnd ? rawEnd : rawStart;

    if (start == end) {
      final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
      final tail = text.substring(lineStart);
      if (tail.startsWith(prefix)) {
        final nextText =
            text.replaceRange(lineStart, lineStart + prefix.length, '');
        final nextCursor =
            (start - prefix.length).clamp(lineStart, nextText.length);
        widget.controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextCursor),
        );
      } else if (alternatePrefix != null && tail.startsWith(alternatePrefix)) {
        final nextText = text.replaceRange(
          lineStart,
          lineStart + alternatePrefix.length,
          prefix,
        );
        final nextCursor =
            (start - alternatePrefix.length + prefix.length).clamp(
          lineStart,
          nextText.length,
        );
        widget.controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextCursor),
        );
      } else {
        final nextText = text.replaceRange(lineStart, lineStart, prefix);
        widget.controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: start + prefix.length),
        );
      }
    } else {
      final selected = text.substring(start, end);
      final lines = selected.split('\n');
      final allPrefixed = lines.every((l) => l.startsWith(prefix));
      final transformed = lines.map((l) {
        if (allPrefixed) {
          return l.substring(prefix.length);
        }
        if (alternatePrefix != null && l.startsWith(alternatePrefix)) {
          return '$prefix${l.substring(alternatePrefix.length)}';
        }
        return '$prefix$l';
      }).join('\n');
      final nextText = text.replaceRange(start, end, transformed);
      widget.controller.value = TextEditingValue(
        text: nextText,
        selection: TextSelection(
          baseOffset: start,
          extentOffset: start + transformed.length,
        ),
      );
    }
    widget.focusNode.requestFocus();
  }

  void _applyQuoteFormat() =>
      _toggleLinePrefix('> ', alternatePrefix: '>** ');

  void _applyCollapsedQuoteFormat() =>
      _toggleLinePrefix('>** ', alternatePrefix: '> ');

  void _applyCodeBlockFormat() {
    final value = widget.controller.value;
    final text = value.text;
    final sel = value.selection;
    final rawStart = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final rawEnd = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final start = rawStart <= rawEnd ? rawStart : rawEnd;
    final end = rawStart <= rawEnd ? rawEnd : rawStart;

    if (start == end) {
      const inserted = '```\n\n```';
      final nextText = text.replaceRange(start, end, inserted);
      widget.controller.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: start + 4),
      );
    } else {
      final selected = text.substring(start, end);
      final innerMatch = RegExp(
        r'^```(?:[a-zA-Z0-9_+-]*\n)?([\s\S]*?)\n?```$',
      ).firstMatch(selected);
      if (innerMatch != null) {
        final inner = innerMatch.group(1)!;
        final nextText = text.replaceRange(start, end, inner);
        widget.controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection(
            baseOffset: start,
            extentOffset: start + inner.length,
          ),
        );
      } else if (start >= 4 &&
          end + 4 <= text.length &&
          text.substring(start - 4, start) == '```\n' &&
          text.substring(end, end + 4) == '\n```') {
        final nextText = text.replaceRange(start - 4, end + 4, selected);
        widget.controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection(
            baseOffset: start - 4,
            extentOffset: end - 4,
          ),
        );
      } else if (start >= 3 &&
          end + 3 <= text.length &&
          text.substring(start - 3, start) == '```' &&
          text.substring(end, end + 3) == '```') {
        final nextText = text.replaceRange(start - 3, end + 3, selected);
        widget.controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection(
            baseOffset: start - 3,
            extentOffset: end - 3,
          ),
        );
      } else {
        final wrapped = '```\n$selected\n```';
        final nextText = text.replaceRange(start, end, wrapped);
        widget.controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection(
            baseOffset: start + 4,
            extentOffset: start + 4 + selected.length,
          ),
        );
      }
    }
    widget.focusNode.requestFocus();
  }

  void _applyLinkFormat() {
    final value = widget.controller.value;
    final text = value.text;
    final sel = value.selection;
    final rawStart = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final rawEnd = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final start = rawStart <= rawEnd ? rawStart : rawEnd;
    final end = rawStart <= rawEnd ? rawEnd : rawStart;
    final selected = start < end ? text.substring(start, end) : 'link';
    final inserted = '[$selected](https://)';
    final nextText = text.replaceRange(start, end, inserted);
    final urlStart = start + selected.length + 3;
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection(
        baseOffset: urlStart,
        extentOffset: urlStart + 8,
      ),
    );
    widget.focusNode.requestFocus();
  }

  void _clearFormatting() {
    final value = widget.controller.value;
    final text = value.text;
    final sel = value.selection;
    final rawStart = sel.isValid ? sel.start.clamp(0, text.length) : 0;
    final rawEnd = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final start = rawStart <= rawEnd ? rawStart : rawEnd;
    final end = rawStart <= rawEnd ? rawEnd : rawStart;
    final targetStart = start < end ? start : 0;
    final targetEnd = start < end ? end : text.length;
    final slice = text.substring(targetStart, targetEnd);
    final stripped = slice
        .replaceAll(RegExp(r'^>\*\* |^> ', multiLine: true), '')
        .replaceAllMapped(
          RegExp(r'```(?:[a-zA-Z0-9_+-]*\n)?([\s\S]*?)\n?```'),
          (m) => m[1]!,
        )
        .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^\s)]+\)'), (m) => m[1]!)
        .replaceAllMapped(RegExp(r'\*\*(.+?)\*\*', dotAll: true), (m) => m[1]!)
        .replaceAllMapped(RegExp(r'__(.+?)__', dotAll: true), (m) => m[1]!)
        .replaceAllMapped(RegExp(r'~~(.+?)~~', dotAll: true), (m) => m[1]!)
        .replaceAllMapped(RegExp(r'\|\|(.+?)\|\|', dotAll: true), (m) => m[1]!)
        .replaceAllMapped(RegExp(r'<u>(.*?)</u>', dotAll: true), (m) => m[1]!)
        .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m[1]!);
    final nextText = text.replaceRange(targetStart, targetEnd, stripped);
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: start < end
          ? TextSelection(
              baseOffset: targetStart,
              extentOffset: targetStart + stripped.length,
            )
          : TextSelection.collapsed(offset: stripped.length),
    );
    widget.focusNode.requestFocus();
  }

  Future<void> _openSendOptionsMenu(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final hasText = widget.controller.text.trim().isNotEmpty;
    if (!hasText || widget.editingMessage != null) {
      return;
    }
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final anchor = Offset(globalPosition.dx + 8, globalPosition.dy - 140);

    final choice = await showExteraGlassMenu<String>(
      context: context,
      anchorGlobal: anchor,
      palette: p,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: fontFamily,
      width: 214.0,
      options: <({String value, String label, bool selected, String? icon})>[
        const (value: 'send', label: 'Send', selected: false, icon: 'send'),
        if (widget.store != null)
          (
            value: 'effects',
            label: _selectedEffect != null
                ? 'Message Effect (${_selectedEffect!.emoticon})'
                : 'Send with Effect…',
            selected: _selectedEffect != null,
            icon: 'star',
          ),
        const (
          value: 'silent',
          label: 'Send Without Sound',
          selected: false,
          icon: 'mute',
        ),
        if (widget.onScheduleSend != null)
          const (
            value: 'schedule',
            label: 'Schedule Message',
            selected: false,
            icon: 'history',
          ),
        if (widget.onOpenScheduled != null)
          const (
            value: 'open_scheduled',
            label: 'Scheduled Messages',
            selected: false,
            icon: 'history',
          ),
        if (widget.onCreatePoll != null)
          const (
            value: 'create_poll',
            label: 'Create Poll',
            selected: false,
            icon: 'info',
          ),
        if (widget.onToggleDisableWebPreview != null)
          (
            value: 'toggle_web_preview',
            label: 'Disable Link Preview',
            selected: widget.disableWebPreview,
            icon: 'link',
          ),
        if (widget.onToggleInvertMedia != null)
          (
            value: 'toggle_invert_media',
            label: 'Media Above Text',
            selected: widget.invertMedia,
            icon: 'photo',
          ),
        const (
          value: 'copy_draft',
          label: 'Copy Draft',
          selected: false,
          icon: 'copy',
        ),
      ],
    );
    if (!mounted || choice == null) {
      return;
    }
    switch (choice) {
      case 'send':
        _handleSend();
        break;
      case 'effects':
        await _openMessageEffectsPopup(context, globalPosition);
        break;
      case 'silent':
        if (widget.onSendSilent != null) {
          widget.onSendSilent!();
        } else {
          _handleSend();
          widget.onToast?.call('Sent without sound');
        }
        break;
      case 'schedule':
        widget.onScheduleSend?.call();
        break;
      case 'open_scheduled':
        widget.onOpenScheduled?.call();
        break;
      case 'create_poll':
        widget.onCreatePoll?.call();
        break;
      case 'toggle_web_preview':
        widget.onToggleDisableWebPreview?.call(!widget.disableWebPreview);
        break;
      case 'toggle_invert_media':
        widget.onToggleInvertMedia?.call(!widget.invertMedia);
        break;
      case 'copy_draft':
        Clipboard.setData(ClipboardData(text: widget.controller.text));
        widget.onToast?.call('Copied draft to clipboard');
        break;
    }
  }

  Future<void> _openEffectsForAnchor(BuildContext anchorContext) async {
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null) {
      return;
    }
    final center = box.localToGlobal(
      Offset(box.size.width * 0.5, box.size.height * 0.5),
    );
    await _openMessageEffectsPopup(anchorContext, center);
  }

  Future<void> _openMessageEffectsPopup(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final store = widget.store;
    if (store == null || widget.editingMessage != null) {
      return;
    }
    store.loadAvailableEffects();
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlayBox == null) {
      return;
    }
    const popupWidth = 304.0;
    const estHeight = 236.0;
    final maxLeft =
        (overlayBox.size.width - popupWidth - 12.0).clamp(12.0, double.infinity);
    final left = (globalPosition.dx - popupWidth + 24.0).clamp(12.0, maxLeft);
    final top = (globalPosition.dy - estHeight - 16.0)
        .clamp(12.0, overlayBox.size.height - 160.0);
    final enabledMotion = ExteraMotion.animationsEnabled(context);

    await showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close message effects',
      barrierColor: Colors.transparent,
      transitionDuration:
          enabledMotion ? ExteraSprings.snappyDuration : Duration.zero,
      reverseTransitionDuration:
          enabledMotion ? ExteraSprings.dismissDuration : Duration.zero,
      transitionBuilder: (_, animation, __, child) {
        if (!enabledMotion) {
          return child;
        }
        final isClosing = animation.status == AnimationStatus.reverse;
        final curved = CurvedAnimation(
          parent: animation,
          curve: isClosing ? Curves.easeIn : ExteraSprings.snappy,
        );
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: isClosing ? Curves.easeIn : Curves.easeOutCubic,
          ),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
            alignment: Alignment.bottomRight,
            child: child,
          ),
        );
      },
      builder: (dialogCtx) {
        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(dialogCtx).pop(),
                onSecondaryTap: () => Navigator.of(dialogCtx).pop(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: popupWidth,
              child: Material(
                type: MaterialType.transparency,
                child: GlassSurface(
                  palette: p,
                  baseColor: p.elevatedBg,
                  surfaceStyle: surfaceStyle,
                  outlineStyle: outlineStyle,
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  shadows: <BoxShadow>[
                    BoxShadow(
                      color: p.isDark
                          ? const Color(0x48000000)
                          : const Color(0x20000000),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                  child: ListenableBuilder(
                    listenable: Listenable.merge(<Listenable>[
                      store.composerTick,
                      store.shellTick,
                    ]),
                    builder: (context, _) {
                      final effects = store.availableEffects;
                      final isSelfPremium = store.session.selfIsPremium;
                      final hasText =
                          widget.controller.text.trim().isNotEmpty;
                      final peerId =
                          widget.peerInfo?.peerId ?? store.activePeerId;

                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              SolarIcon('star', size: 15, color: p.accent),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Message Effects',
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
                              if (_selectedEffect != null)
                                ExteraSpringTap(
                                  pressScale: 0.94,
                                  onTap: () {
                                    setState(() => _selectedEffect = null);
                                    Navigator.of(dialogCtx).pop();
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      'Clear',
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (effects.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Center(
                                child: ExteraM3Loader(
                                  color: p.accent,
                                  size: 22,
                                  enabled: config.newLoadingStyle,
                                ),
                              ),
                            )
                          else
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 170),
                              child: SingleChildScrollView(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: <Widget>[
                                    for (final eff in effects)
                                      _MessageEffectTile(
                                        palette: p,
                                        effect: eff,
                                        selected: _selectedEffect?.effectId ==
                                            eff.effectId,
                                        locked: eff.premiumRequired &&
                                            !isSelfPremium,
                                        onTap: () {
                                          if (eff.premiumRequired &&
                                              !isSelfPremium) {
                                            widget.onToast?.call(
                                              'Telegram Premium required for this effect',
                                            );
                                            return;
                                          }
                                          if (_slowmodeRemaining > 0) {
                                            setState(
                                                () => _selectedEffect = eff);
                                            Navigator.of(dialogCtx).pop();
                                            return;
                                          }
                                          if (hasText && peerId != 0) {
                                            store.sendMessageWithEffect(
                                              peerId,
                                              widget.controller.text,
                                              replyToMsgId:
                                                  widget.replyingTo?.msgId ?? 0,
                                              effectId: eff.effectId,
                                            );
                                            widget.controller.clear();
                                            setState(
                                                () => _selectedEffect = null);
                                            final sm = widget
                                                    .peerInfo?.slowmodeSeconds ??
                                                0;
                                            if (sm > 0) {
                                              setState(
                                                  () => _slowmodeRemaining = sm);
                                              _startSlowmodeTimer();
                                            }
                                            Navigator.of(dialogCtx).pop();
                                          } else {
                                            setState(
                                                () => _selectedEffect = eff);
                                            Navigator.of(dialogCtx).pop();
                                          }
                                        },
                                        onSecondaryTap: () {
                                          if (eff.premiumRequired &&
                                              !isSelfPremium) {
                                            widget.onToast?.call(
                                              'Telegram Premium required for this effect',
                                            );
                                            return;
                                          }
                                          setState(() => _selectedEffect = eff);
                                          Navigator.of(dialogCtx).pop();
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Border? _floatingBorder(ExteraPalette p) {
    switch (widget.config.glassOutlineStyle) {
      case GlassOutlineStyle.hidden:
        return null;
      case GlassOutlineStyle.solid:
        return Border.all(color: p.divider, width: 1.0);
      case GlassOutlineStyle.glare:
        return Border.all(color: p.hairlineGlare, width: 1.0);
    }
  }

  Widget _buildTextField(ExteraPalette p, {required double verticalPadding}) {
    return _ComposerTextField(
      palette: p,
      config: widget.config,
      controller: widget.controller,
      focusNode: widget.focusNode,
      replyingTo: widget.replyingTo,
      editingMessage: widget.editingMessage,
      onCancelReply: widget.onCancelReply,
      onCancelEdit: widget.onCancelEdit,
      onSend: _handleSend,
      onPasteImage: widget.store != null
          ? widget.store!.pasteClipboardRich
          : widget.onPasteImage,
      onTyping: widget.onTyping,
      onFormatWrap: _applyWrapFormat,
      onFormatCodeBlock: _applyCodeBlockFormat,
      onFormatQuote: _applyQuoteFormat,
      onFormatCollapsedQuote: _applyCollapsedQuoteFormat,
      onFormatLink: _applyLinkFormat,
      onClearFormat: _clearFormatting,
      onEditLastMessage: widget.onEditLastMessage,
      onAutocompleteKeyEvent: _handleAutocompleteKey,
      sendWithCtrlEnter: widget.sendWithCtrlEnter,
      verticalPadding: verticalPadding,
      hintPlaceholder: (widget.store?.replyKeyboardRich.placeholder ?? '')
              .isNotEmpty
          ? widget.store!.replyKeyboardRich.placeholder
          : ((widget.peerInfo?.starsPerMessage ?? 0) > 0
              ? 'Message for ${widget.peerInfo!.starsPerMessage} Stars...'
              : ''),
    );
  }

  Widget? _buildReplyKeyboardToggle(ExteraPalette p, {required double height}) {
    final store = widget.store;
    final hasKb = (store?.replyKeyboardRich.isNotEmpty ?? false) ||
        (store?.replyKeyboard.isNotEmpty ?? false);
    if (!hasKb) {
      return null;
    }
    return _ComposerIconButton(
      icon: 'menu',
      tooltip: _replyKeyboardExpanded ? 'Hide bot keyboard' : 'Show bot keyboard',
      palette: p,
      height: height,
      active: _replyKeyboardExpanded,
      iconSize: 18,
      onTap: _toggleReplyKeyboard,
    );
  }

  Widget _buildFormattingBar(
    ExteraPalette p, {
    required bool floating,
    bool skipBackdropBlur = false,
  }) {
    if (!_formattingBarOpen) {
      return const SizedBox(width: double.infinity, height: 0);
    }
    return _FormattingToolbar(
      palette: p,
      config: widget.config,
      floating: floating,
      skipBackdropBlur: skipBackdropBlur,
      onBold: () => _applyWrapFormat('**', '**'),
      onItalic: () => _applyWrapFormat('__', '__'),
      onUnderline: () => _applyWrapFormat('<u>', '</u>'),
      onStrike: () => _applyWrapFormat('~~', '~~'),
      onMono: () => _applyWrapFormat('`', '`'),
      onCodeBlock: _applyCodeBlockFormat,
      onSpoiler: () => _applyWrapFormat('||', '||'),
      onQuote: _applyQuoteFormat,
      onCollapsedQuote: _applyCollapsedQuoteFormat,
      onLink: _applyLinkFormat,
      onClearFormat: _clearFormatting,
      onClose: () => setState(() => _formattingBarOpen = false),
    );
  }

  Widget _buildStagedCustomEmojiStrip(
    ExteraPalette p, {
    required bool floating,
  }) {
    final store = widget.store;
    if (store == null || widget.stagedCustomEmojis.isEmpty) {
      return const SizedBox.shrink();
    }
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final animateCe =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);
    return Padding(
      padding: floating
          ? const EdgeInsets.fromLTRB(14, 6, 14, 0)
          : const EdgeInsets.fromLTRB(14, 6, 14, 4),
      child: Row(
        children: <Widget>[
          for (final item in widget.stagedCustomEmojis.take(8)) ...<Widget>[
            AnimatedCustomEmoji(
              store: store,
              docId: item.docId,
              fallbackEmoji: item.fallback,
              size: 18,
              animate: animateCe,
            ),
            const SizedBox(width: 4),
          ],
          if (widget.stagedCustomEmojis.length > 8)
            Text(
              '+${widget.stagedCustomEmojis.length - 8}',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPendingStrip(
    ExteraPalette p, {
    required bool floating,
    bool hasTopDivider = false,
    bool skipBackdropBlur = false,
  }) {
    if (widget.pendingAttachments.isEmpty) {
      return const SizedBox(width: double.infinity, height: 0);
    }
    return _PendingAttachmentsStrip(
      palette: p,
      config: widget.config,
      paths: widget.pendingAttachments,
      floating: floating,
      hasTopDivider: hasTopDivider,
      skipBackdropBlur: skipBackdropBlur,
      onRemoveAt: widget.onRemoveAttachment,
      onClearAll: widget.onClearAttachments,
    );
  }

  Widget _buildAttachButton(ExteraPalette p, {required double height}) {
    return Builder(
      builder: (anchorCtx) => _ComposerIconButton(
        icon: 'attach',
        tooltip: 'Attach (right-click for file picker)',
        palette: p,
        height: height,
        active: _attachMenuOpen,
        onTap: () => _openAttachMenu(anchorCtx),
        onSecondaryTapUp: (_) => widget.onPickFile?.call(),
      ),
    );
  }

  Future<void> _openAttachMenu(BuildContext anchorCtx) async {
    final anchorBox = anchorCtx.findRenderObject() as RenderBox?;
    final overlayBox = Overlay.of(anchorCtx, rootOverlay: true)
        .context
        .findRenderObject() as RenderBox?;
    if (anchorBox == null || overlayBox == null) {
      widget.onPickFile?.call();
      return;
    }
    final anchorTopLeft =
        anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final p = widget.palette;
    final config = widget.config;
    final store = widget.store;
    final peerId = widget.peerInfo?.peerId ?? store?.activePeerId ?? 0;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    const popupWidth = 224.0;
    final left = anchorTopLeft.dx.clamp(
      12.0,
      (overlayBox.size.width - popupWidth - 12.0).clamp(12.0, double.infinity),
    );
    final bottom = (overlayBox.size.height - anchorTopLeft.dy + 8.0)
        .clamp(12.0, overlayBox.size.height - 120.0);
    final enabledMotion = ExteraMotion.animationsEnabled(context);

    final items = <({String icon, String label, VoidCallback onTap})>[
      (
        icon: 'photo',
        label: 'Photo or Video',
        onTap: () {
          if (store != null) {
            store.pickFileAndSend(mediaOnly: true);
          } else {
            widget.onPickFile?.call();
          }
        },
      ),
      (
        icon: 'file',
        label: 'File',
        onTap: () {
          if (store != null) {
            store.pickFileAndSend(mediaOnly: false);
          } else {
            widget.onPickFile?.call();
          }
        },
      ),
      if (widget.onCreatePoll != null)
        (
          icon: 'filter_note',
          label: 'Poll',
          onTap: () => widget.onCreatePoll?.call(),
        ),
      (
        icon: 'check_circle',
        label: 'Checklist',
        onTap: () =>
            widget.onToast?.call('Checklists are not yet supported on desktop'),
      ),
      (
        icon: 'filter_travel',
        label: 'Location',
        onTap: () => widget.onToast
            ?.call('Location sharing is not yet supported on desktop'),
      ),
      (
        icon: 'contacts',
        label: 'Contact',
        onTap: () => widget.onToast
            ?.call('Contact sharing is not yet supported on desktop'),
      ),
      if (store != null && peerId != 0)
        (
          icon: 'gift',
          label: 'Send a Gift',
          onTap: () => showSendStarGiftModal(
            context,
            store,
            peerId: peerId,
            peerTitle: widget.peerInfo?.title,
          ),
        ),
    ];

    setState(() => _attachMenuOpen = true);
    try {
      await showExteraDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close attach menu',
        barrierColor: Colors.transparent,
        transitionDuration:
            enabledMotion ? ExteraSprings.snappyDuration : Duration.zero,
        reverseTransitionDuration:
            enabledMotion ? ExteraSprings.dismissDuration : Duration.zero,
        transitionBuilder: (_, animation, __, child) {
          if (!enabledMotion) {
            return child;
          }
          final isClosing = animation.status == AnimationStatus.reverse;
          final curved = CurvedAnimation(
            parent: animation,
            curve: isClosing ? Curves.easeIn : ExteraSprings.snappy,
          );
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: isClosing ? Curves.easeIn : Curves.easeOutCubic,
            ),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
              alignment: Alignment.bottomLeft,
              child: child,
            ),
          );
        },
        builder: (dialogCtx) {
          return Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(dialogCtx).pop(),
                  onSecondaryTap: () => Navigator.of(dialogCtx).pop(),
                ),
              ),
              Positioned(
                left: left,
                bottom: bottom,
                width: popupWidth,
                child: Material(
                  type: MaterialType.transparency,
                  child: GlassSurface(
                    palette: p,
                    baseColor: p.elevatedBg,
                    surfaceStyle: surfaceStyle,
                    outlineStyle: outlineStyle,
                    borderRadius: BorderRadius.circular(18),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (final item in items)
                          _AttachMenuRow(
                            icon: item.icon,
                            label: item.label,
                            palette: p,
                            fontFamily: fontFamily,
                            onTap: () {
                              Navigator.of(dialogCtx).pop();
                              item.onTap();
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    } finally {
      if (mounted) {
        setState(() => _attachMenuOpen = false);
      }
    }
  }

  Widget _buildFormattingToggleSlot(ExteraPalette p, {required double height}) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (_, value, __) {
        final hasContent = value.text.isNotEmpty ||
            (value.selection.isValid && !value.selection.isCollapsed);
        if (!_formattingBarOpen && !hasContent) {
          return const SizedBox.shrink();
        }
        return _ComposerIconButton(
          icon: 'code',
          tooltip: 'Text formatting',
          palette: p,
          height: height,
          active: _formattingBarOpen,
          iconSize: 19,
          onTap: _toggleFormattingBar,
        );
      },
    );
  }

  Widget _buildModeIconMorph(
    BuildContext context, {
    required String keyPrefix,
    required Widget child,
  }) {
    final enabled = ExteraMotion.animationsEnabled(context);
    return AnimatedSwitcher(
      duration: enabled ? ExteraSprings.snappyDuration : Duration.zero,
      reverseDuration:
          enabled ? const Duration(milliseconds: 120) : Duration.zero,
      switchInCurve: Curves.linear,
      switchOutCurve: Curves.linear,
      transitionBuilder: (c, anim) {
        final spring = CurvedAnimation(
          parent: anim,
          curve: enabled ? ExteraSprings.snappy : Curves.linear,
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeIn,
          ),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.72, end: 1.0).animate(spring),
            child: c,
          ),
        );
      },
      child: KeyedSubtree(
        key: ValueKey<String>('${keyPrefix}_${_videoNoteMode ? 'vnote' : 'mic'}'),
        child: child,
      ),
    );
  }

  void _handleMicHoldStart() {
    if (_videoNoteMode) {
      _micHoldTimer?.cancel();
      _micPointerId = null;
      _micHoldStarted = false;
      _voiceLocked = false;
      widget.onToast
          ?.call('Video note recording is not yet supported on desktop');
      return;
    }
    setState(() {
      _micHoldStarted = true;
      _voiceLocked = false;
    });
    widget.onStartVoiceRecord?.call();
  }

  Widget? _buildBotCommandsButton(
    ExteraPalette p, {
    required double rowHeight,
  }) {
    final store = widget.store;
    if (store == null || widget.editingMessage != null) {
      return null;
    }
    final peerId = widget.peerInfo?.peerId ?? store.activePeerId;
    final storeCmds =
        peerId != 0 ? store.botCommandsFor(peerId) : const <BotCommandItem>[];
    final cmds = storeCmds.isNotEmpty
        ? storeCmds
        : (widget.peerInfo?.botCommands ?? const <BotCommandItem>[]);
    if (cmds.isEmpty) {
      return null;
    }
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    return SizedBox(
      height: rowHeight,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(left: 4, right: 2),
          child: Builder(
            builder: (btnCtx) => Tooltip(
              message: 'Bot commands (/)',
              child: ExteraSpringTap(
                pressScale: 0.92,
                onTap: () => _openBotCommandsMenu(btnCtx, cmds),
                child: SizedBox(
                  width: 34,
                  height: rowHeight < 36 ? rowHeight : 36,
                  child: Center(
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '/',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openBotCommandsMenu(
    BuildContext anchorContext,
    List<BotCommandItem> commands,
  ) async {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    final box = anchorContext.findRenderObject() as RenderBox?;
    final overlayBox = Overlay.of(anchorContext, rootOverlay: true)
        .context
        .findRenderObject() as RenderBox?;
    if (box == null || overlayBox == null) {
      return;
    }

    const menuWidth = 310.0;
    const menuMaxHeight = 280.0;
    final anchorTopLeft = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    final maxLeft =
        (overlayBox.size.width - menuWidth - 12.0).clamp(12.0, double.infinity);
    final left = anchorTopLeft.dx.clamp(12.0, maxLeft);
    final maxBottom =
        (overlayBox.size.height - 80.0) < 12.0 ? 12.0 : (overlayBox.size.height - 80.0);
    final bottom = (overlayBox.size.height - anchorTopLeft.dy + 8.0)
        .clamp(12.0, maxBottom);
    final enabledMotion = ExteraMotion.animationsEnabled(anchorContext);

    final picked = await showExteraDialog<BotCommandItem>(
      context: anchorContext,
      barrierDismissible: true,
      barrierLabel: 'Close bot commands',
      barrierColor: Colors.transparent,
      transitionDuration:
          enabledMotion ? ExteraSprings.snappyDuration : Duration.zero,
      reverseTransitionDuration:
          enabledMotion ? ExteraSprings.dismissDuration : Duration.zero,
      transitionBuilder: (_, animation, __, child) {
        if (!enabledMotion) {
          return child;
        }
        final isClosing = animation.status == AnimationStatus.reverse;
        final curved = CurvedAnimation(
          parent: animation,
          curve: isClosing ? Curves.easeIn : ExteraSprings.snappy,
        );
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: isClosing ? Curves.easeIn : Curves.easeOutCubic,
          ),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
            alignment: Alignment.bottomLeft,
            child: child,
          ),
        );
      },
      builder: (dialogCtx) {
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Positioned(
              left: left,
              bottom: bottom,
              width: menuWidth,
              child: Material(
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: menuMaxHeight),
                  child: GlassSurface(
                    palette: p,
                    baseColor: p.elevatedBg,
                    surfaceStyle: surfaceStyle,
                    outlineStyle: outlineStyle,
                    borderRadius: BorderRadius.circular(18),
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                    shadows: <BoxShadow>[
                      BoxShadow(
                        color: p.isDark
                            ? const Color(0x48000000)
                            : const Color(0x20000000),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
                          child: Row(
                            children: <Widget>[
                              SolarIcon('bot', size: 15, color: p.accent),
                              const SizedBox(width: 6),
                              Text(
                                'Bot Commands',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Flexible(
                          child: ListView.builder(
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            itemCount: commands.length,
                            itemBuilder: (context, idx) {
                              final cmd = commands[idx];
                              return _BotCommandMenuRow(
                                palette: p,
                                fontFamily: fontFamily,
                                command: cmd,
                                onTap: () => Navigator.of(dialogCtx).pop(cmd),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    if (!mounted || picked == null) {
      return;
    }
    final cmdText = '/${picked.command}';
    final store = widget.store;
    if (widget.controller.text.trim().isEmpty && store != null) {
      store.sendText(cmdText);
    } else {
      final insert = '$cmdText ';
      widget.controller.value = TextEditingValue(
        text: insert,
        selection: TextSelection.collapsed(offset: insert.length),
      );
      widget.focusNode.requestFocus();
    }
  }

  Widget _wrapMicGesture(Widget child) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kPrimaryMouseButton) == 0) {
          return;
        }
        if (widget.voiceRecord.recording) {
          return;
        }
        _micHoldTimer?.cancel();
        _micPointerId = event.pointer;
        _micOrigin = event.position;
        _micHoldStarted = false;
        _voiceLocked = false;
        _voiceDragOffset = Offset.zero;
        _micHoldTimer = Timer(const Duration(milliseconds: 220), () {
          if (!mounted || _micPointerId != event.pointer) {
            return;
          }
          _handleMicHoldStart();
        });
      },
      child: child,
    );
  }

  void _onGlobalVoicePointerMove(PointerMoveEvent event) {
    if (_micPointerId != event.pointer) {
      return;
    }
    final dx = event.position.dx - _micOrigin.dx;
    final dy = event.position.dy - _micOrigin.dy;
    if (!_micHoldStarted && (dx < -14.0 || dy < -14.0)) {
      _micHoldTimer?.cancel();
      _handleMicHoldStart();
      if (_videoNoteMode) {
        return;
      }
    }
    if (_micHoldStarted && !_voiceLocked) {
      if (-dy > 44.0) {
        setState(() {
          _voiceLocked = true;
          _micHoldStarted = false;
          _micPointerId = null;
          _voiceDragOffset = Offset.zero;
        });
        return;
      }
      if (-dx > 70.0) {
        _micHoldTimer?.cancel();
        setState(() {
          _micHoldStarted = false;
          _micPointerId = null;
          _voiceDragOffset = Offset.zero;
          _voiceLocked = false;
        });
        widget.onStopVoiceRecord?.call(false);
        return;
      }
      setState(() {
        _voiceDragOffset = Offset(
          dx.clamp(-110.0, 0.0),
          dy.clamp(-76.0, 0.0),
        );
      });
    }
  }

  void _onGlobalVoicePointerUp(PointerUpEvent event) {
    if (_micPointerId != event.pointer) {
      return;
    }
    _micHoldTimer?.cancel();
    _micPointerId = null;
    if (_micHoldStarted && !_voiceLocked) {
      setState(() {
        _micHoldStarted = false;
        _voiceDragOffset = Offset.zero;
      });
      widget.onStopVoiceRecord?.call(true);
    } else if (!_micHoldStarted && !widget.voiceRecord.recording) {
      setState(() {
        _videoNoteMode = !_videoNoteMode;
        _voiceDragOffset = Offset.zero;
      });
    }
  }

  void _onGlobalVoicePointerCancel(PointerCancelEvent event) {
    if (_micPointerId != event.pointer) {
      return;
    }
    _micHoldTimer?.cancel();
    _micPointerId = null;
    if (_micHoldStarted && !_voiceLocked) {
      setState(() {
        _micHoldStarted = false;
        _voiceDragOffset = Offset.zero;
      });
      widget.onStopVoiceRecord?.call(false);
    }
  }

  Widget? _buildBotMenuPill(ExteraPalette p, {required double rowHeight}) {
    final store = widget.store;
    final info = widget.peerInfo ?? store?.peerInfo;
    if (store == null || info == null || info.peerKind != 'bot') {
      return null;
    }
    if (info.botMenuButtonUrl.isEmpty && !info.hasMainApp) {
      return null;
    }
    final label = info.botMenuButtonText.isNotEmpty
        ? info.botMenuButtonText
        : 'Open App';
    return SizedBox(
      height: rowHeight,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(left: 4, right: 2),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 148),
            child: BotMenuAppPill(
              label: label,
              palette: p,
              fontFamily: ExteraTypography.fontFamily(widget.config.fontMode),
              onTap: () {
                if (info.botMenuButtonUrl.isNotEmpty) {
                  launchInlineWebApp(
                    store,
                    botPeerId: info.peerId,
                    chatPeerId: info.peerId,
                    url: info.botMenuButtonUrl,
                  );
                } else {
                  launchBotMainWebApp(
                    store,
                    botPeerId: info.peerId,
                    chatPeerId: info.peerId,
                  );
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSendMicMorphTransition(Widget child, Animation<double> animation) {
    final spring = CurvedAnimation(
      parent: animation,
      curve: ExteraSprings.bouncy,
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
        child: RotationTransition(
          turns: Tween<double>(begin: -0.25, end: 0.0).animate(spring),
          child: child,
        ),
      ),
    );
  }

  Widget _buildClassic(
    BuildContext context,
    ExteraPalette p,
    Duration animDuration,
    Curve animCurve,
  ) {
    final config = widget.config;
    final hasTopDivider = config.dividerStyle == DividerStyle.line;
    final hasTopStrip =
        widget.editingMessage != null || widget.replyingTo != null;
    final isEditing = widget.editingMessage != null;
    final dockDuration = ExteraMotion.duration(
      context,
      ExteraSprings.smoothDuration,
    );

    Widget topStripChild = const SizedBox(
      key: ValueKey<String>('classic_dock_empty'),
      width: double.infinity,
      height: 0,
    );
    if (widget.editingMessage != null) {
      topStripChild = _EditDockStrip(
        key: ValueKey<String>('classic_edit_${widget.editingMessage!.msgId}'),
        palette: p,
        config: config,
        message: widget.editingMessage!,
        hasTopDivider: hasTopDivider,
        onCancel: widget.onCancelEdit,
      );
    } else if (widget.replyingTo != null) {
      topStripChild = _ReplyDockStrip(
        key: ValueKey<String>('classic_reply_${widget.replyingTo!.msgId}'),
        palette: p,
        config: config,
        store: widget.store,
        message: widget.replyingTo!,
        replyThumb: widget.replyThumb,
        replyQuote: widget.replyQuote,
        onClearQuote: widget.onClearReplyQuote,
        floating: false,
        hasTopDivider: hasTopDivider,
        onCancel: widget.onCancelReply,
      );
    }

    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AnimatedSize(
            duration: animDuration,
            curve: animCurve,
            alignment: Alignment.bottomCenter,
            child: _buildFormattingBar(p, floating: false),
          ),
          AnimatedSize(
            duration: animDuration,
            curve: animCurve,
            alignment: Alignment.bottomCenter,
            child: widget.pendingAttachments.isEmpty
                ? const SizedBox(width: double.infinity, height: 0)
                : _buildPendingStrip(
                    p,
                    floating: false,
                    hasTopDivider: hasTopDivider,
                  ),
          ),
          AnimatedSize(
            duration: dockDuration,
            curve: ExteraSprings.smooth,
            alignment: Alignment.bottomCenter,
            child: AnimatedSwitcher(
              duration: dockDuration,
              reverseDuration: ExteraMotion.duration(
                context,
                ExteraSprings.dismissDuration,
              ),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeIn,
              child: topStripChild,
            ),
          ),
          _buildStagedCustomEmojiStrip(p, floating: false),
          Container(
            constraints: const BoxConstraints(
              minHeight: ExteraTokens.classicComposerHeight,
              maxHeight: 164,
            ),
            decoration: BoxDecoration(
              color: p.composerBg,
              border: hasTopDivider && !hasTopStrip && !_formattingBarOpen
                  ? Border(top: BorderSide(color: p.divider, width: 1.0))
                  : null,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                _buildSendAsSlot(p, height: ExteraTokens.classicComposerHeight),
                if (_buildBotMenuPill(
                  p,
                  rowHeight: ExteraTokens.classicComposerHeight,
                )
                    case final botPill?)
                  botPill,
                if (_buildBotCommandsButton(
                  p,
                  rowHeight: ExteraTokens.classicComposerHeight,
                )
                    case final cmdBtn?)
                  cmdBtn,
                _buildAttachButton(p, height: ExteraTokens.classicComposerHeight),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildTextField(p, verticalPadding: 14),
                ),
                const SizedBox(width: 2),
                if (_buildReplyKeyboardToggle(
                  p,
                  height: ExteraTokens.classicComposerHeight,
                )
                    case final rkBtn?)
                  rkBtn,
                _buildFormattingToggleSlot(
                  p,
                  height: ExteraTokens.classicComposerHeight,
                ),
                _ComposerIconButton(
                  icon: 'emoji',
                  tooltip: 'Emoji & stickers',
                  palette: p,
                  height: ExteraTokens.classicComposerHeight,
                  active: widget.emojiPickerOpen,
                  onTap: widget.onToggleEmojiPicker,
                ),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: widget.controller,
                  builder: (ctx, value, _) {
                    final hasText = value.text.trim().isNotEmpty;
                    final showSend = hasText ||
                        isEditing ||
                        widget.pendingAttachments.isNotEmpty;
                    return SizedBox(
                      width: 42,
                      height: ExteraTokens.classicComposerHeight,
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 240),
                          ),
                          reverseDuration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 180),
                          ),
                          switchInCurve: Curves.linear,
                          switchOutCurve: Curves.linear,
                          transitionBuilder: _buildSendMicMorphTransition,
                          child: showSend
                              ? _ClassicSendButton(
                                  key: ValueKey<String>(
                                    'classic_send_$isEditing',
                                  ),
                                  palette: p,
                                  icon: isEditing ? 'check' : 'send',
                                  tooltip: (_slowmodeRemaining > 0 && !isEditing)
                                      ? 'Slowmode ${_formatSlowmode(_slowmodeRemaining)}'
                                      : (isEditing
                                          ? 'Save changes'
                                          : 'Send (right-click for options)'),
                                  onTap: (_slowmodeRemaining > 0 && !isEditing)
                                      ? null
                                      : _handleSend,
                                  onLongPress: hasText && !isEditing
                                      ? () => _openEffectsForAnchor(ctx)
                                      : null,
                                  onSecondaryTapUp: hasText && !isEditing
                                      ? (d) => _openSendOptionsMenu(
                                            ctx,
                                            d.globalPosition,
                                          )
                                      : null,
                                )
                              : _wrapMicGesture(
                                  _buildModeIconMorph(
                                    context,
                                    keyPrefix: 'classic',
                                    child: _ComposerIconButton(
                                      key: const ValueKey<String>('classic_mic'),
                                      icon: _videoNoteMode ? 'video' : 'mic',
                                      tooltip: _videoNoteMode
                                          ? 'Hold to record video note (tap for voice)'
                                          : 'Hold to record voice message (tap for video note)',
                                      palette: p,
                                      height: ExteraTokens.classicComposerHeight,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFloating(
    BuildContext context,
    ExteraPalette p,
    Duration animDuration,
    Curve animCurve,
  ) {
    final config = widget.config;
    final pillBg = p.composerBg.withValues(alpha: 0.88);
    final pillBorder = _floatingBorder(p);
    final isEditing = widget.editingMessage != null;

    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedSize(
              duration: animDuration,
              curve: animCurve,
              alignment: Alignment.bottomCenter,
              child: _buildFormattingBar(p, floating: true),
            ),
            AnimatedSize(
              duration: animDuration,
              curve: animCurve,
              alignment: Alignment.bottomCenter,
              child: widget.pendingAttachments.isEmpty
                  ? const SizedBox(width: double.infinity, height: 0)
                  : _buildPendingStrip(p, floating: true),
            ),
            AnimatedSize(
              duration: ExteraMotion.duration(
                context,
                ExteraSprings.smoothDuration,
              ),
              curve: ExteraSprings.smooth,
              alignment: Alignment.bottomCenter,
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
                child: widget.replyingTo == null || isEditing
                    ? const SizedBox(
                        key: ValueKey<String>('float_reply_empty'),
                        width: double.infinity,
                        height: 0,
                      )
                    : _ReplyDockStrip(
                        key: ValueKey<String>(
                          'float_reply_${widget.replyingTo!.msgId}',
                        ),
                        palette: p,
                        config: config,
                        store: widget.store,
                        message: widget.replyingTo!,
                        replyThumb: widget.replyThumb,
                        replyQuote: widget.replyQuote,
                        onClearQuote: widget.onClearReplyQuote,
                        floating: true,
                        onCancel: widget.onCancelReply,
                      ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: GlassSurface(
                    palette: p,
                    baseColor: p.composerBg,
                    surfaceStyle: config.glassSurfaceStyle,
                    outlineStyle: config.glassOutlineStyle,
                    borderRadius: BorderRadius.circular(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: ExteraTokens.floatingComposerHeight,
                        maxHeight: 210,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          AnimatedSize(
                            duration: ExteraMotion.duration(
                              context,
                              ExteraSprings.smoothDuration,
                            ),
                            curve: ExteraSprings.smooth,
                            alignment: Alignment.bottomCenter,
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
                              child: widget.editingMessage == null
                                  ? const SizedBox(
                                      key: ValueKey<String>('float_edit_empty'),
                                      width: double.infinity,
                                      height: 0,
                                    )
                                  : _IntegratedEditBanner(
                                      key: ValueKey<String>(
                                        'float_edit_${widget.editingMessage!.msgId}',
                                      ),
                                      palette: p,
                                      config: config,
                                      message: widget.editingMessage!,
                                      onCancel: widget.onCancelEdit,
                                    ),
                            ),
                          ),
                          _buildStagedCustomEmojiStrip(p, floating: true),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                _buildSendAsSlot(
                                  p,
                                  height: ExteraTokens.floatingComposerHeight,
                                ),
                                if (_buildBotMenuPill(
                                  p,
                                  rowHeight:
                                      ExteraTokens.floatingComposerHeight,
                                )
                                    case final botPill?)
                                  botPill,
                                if (_buildBotCommandsButton(
                                  p,
                                  rowHeight:
                                      ExteraTokens.floatingComposerHeight,
                                )
                                    case final cmdBtn?)
                                  cmdBtn,
                                _buildAttachButton(
                                  p,
                                  height: ExteraTokens.floatingComposerHeight,
                                ),
                                Expanded(
                                  child: _buildTextField(
                                    p,
                                    verticalPadding: 13.0,
                                  ),
                                ),
                                if (_buildReplyKeyboardToggle(
                                  p,
                                  height: ExteraTokens.floatingComposerHeight,
                                )
                                    case final rkBtn?)
                                  rkBtn,
                                _buildFormattingToggleSlot(
                                  p,
                                  height: ExteraTokens.floatingComposerHeight,
                                ),
                                _ComposerIconButton(
                                  icon: 'emoji',
                                  tooltip: 'Emoji & stickers',
                                  palette: p,
                                  height: ExteraTokens.floatingComposerHeight,
                                  active: widget.emojiPickerOpen,
                                  onTap: widget.onToggleEmojiPicker,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: widget.controller,
                    builder: (ctx, value, _) {
                      final hasText = value.text.trim().isNotEmpty;
                      final showSend = hasText ||
                          isEditing ||
                          widget.pendingAttachments.isNotEmpty;
                      return SizedBox(
                        width: 44,
                        height: 44,
                        child: AnimatedSwitcher(
                          duration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 240),
                          ),
                          reverseDuration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 180),
                          ),
                          switchInCurve: Curves.linear,
                          switchOutCurve: Curves.linear,
                          transitionBuilder: _buildSendMicMorphTransition,
                          child: showSend
                              ? _FloatingSendCircle(
                                  key: ValueKey<String>(
                                    'float_send_$isEditing',
                                  ),
                                  accentColor: p.accent,
                                  icon: isEditing ? 'check' : 'send',
                                  tooltip: (_slowmodeRemaining > 0 && !isEditing)
                                      ? 'Slowmode ${_formatSlowmode(_slowmodeRemaining)}'
                                      : (isEditing
                                          ? 'Save changes'
                                          : 'Send (right-click for options)'),
                                  onTap: (_slowmodeRemaining > 0 && !isEditing)
                                      ? null
                                      : _handleSend,
                                  onLongPress: hasText && !isEditing
                                      ? () => _openEffectsForAnchor(ctx)
                                      : null,
                                  onSecondaryTapUp: hasText && !isEditing
                                      ? (d) => _openSendOptionsMenu(
                                            ctx,
                                            d.globalPosition,
                                          )
                                      : null,
                                )
                              : _wrapMicGesture(
                                  _buildModeIconMorph(
                                    context,
                                    keyPrefix: 'float',
                                    child: _FloatingMicCircle(
                                      key: const ValueKey<String>('float_mic'),
                                      palette: p,
                                      bgColor: pillBg,
                                      border: pillBorder,
                                      icon: _videoNoteMode ? 'video' : 'mic',
                                      tooltip: _videoNoteMode
                                          ? 'Hold to record video note (tap for voice)'
                                          : 'Hold to record voice message (tap for video note)',
                                    ),
                                  ),
                                ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingOverBlur(
    BuildContext context,
    ExteraPalette p,
    Duration animDuration,
    Curve animCurve,
  ) {
    final config = widget.config;
    final pillSurfaceStyle =
        config.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : config.glassSurfaceStyle;
    final pillOutlineStyle =
        config.glassOutlineStyle == GlassOutlineStyle.hidden
            ? GlassOutlineStyle.glare
            : config.glassOutlineStyle;
    final isEditing = widget.editingMessage != null;
    final hasTopStrip = widget.replyingTo != null || isEditing;
    final fadeHeight = (hasTopStrip ? 120.0 : 76.0) +
        (widget.pendingAttachments.isNotEmpty ? 68.0 : 0.0) +
        (_formattingBarOpen ? 44.0 : 0.0) +
        ((((widget.store?.replyKeyboardRich.isNotEmpty ?? false) ||
                    (widget.store?.replyKeyboard.isNotEmpty ?? false)) &&
                _replyKeyboardExpanded)
            ? 148.0
            : 0.0);

    Widget bannerChild = const SizedBox(
      key: ValueKey<String>('blur_dock_empty'),
      width: double.infinity,
      height: 0,
    );
    if (widget.editingMessage != null) {
      bannerChild = _IntegratedEditBanner(
        key: ValueKey<String>('blur_edit_${widget.editingMessage!.msgId}'),
        palette: p,
        config: config,
        message: widget.editingMessage!,
        onCancel: widget.onCancelEdit,
      );
    } else if (widget.replyingTo != null) {
      bannerChild = _IntegratedReplyBanner(
        key: ValueKey<String>('blur_reply_${widget.replyingTo!.msgId}'),
        palette: p,
        config: config,
        store: widget.store,
        message: widget.replyingTo!,
        replyThumb: widget.replyThumb,
        replyQuote: widget.replyQuote,
        onClearQuote: widget.onClearReplyQuote,
        onCancel: widget.onCancelReply,
      );
    }

    return SelectionContainer.disabled(
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: <Widget>[
          GlassProgressiveFade(
            palette: p,
            height: fadeHeight,
            isBottom: true,
            surfaceStyle: config.glassSurfaceStyle,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AnimatedSize(
                  duration: animDuration,
                  curve: animCurve,
                  alignment: Alignment.bottomCenter,
                  child: _buildFormattingBar(
                    p,
                    floating: true,
                    skipBackdropBlur: false,
                  ),
                ),
                AnimatedSize(
                  duration: animDuration,
                  curve: animCurve,
                  alignment: Alignment.bottomCenter,
                  child: widget.pendingAttachments.isEmpty
                      ? const SizedBox(width: double.infinity, height: 0)
                      : _buildPendingStrip(
                          p,
                          floating: true,
                          skipBackdropBlur: false,
                        ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: GlassSurface(
                        palette: p,
                        baseColor: p.composerBg,
                        surfaceStyle: pillSurfaceStyle,
                        outlineStyle: pillOutlineStyle,
                        borderRadius: BorderRadius.circular(24),
                        skipBackdropBlur: false,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: ExteraTokens.floatingComposerHeight,
                            maxHeight: 210,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              AnimatedSize(
                                duration: ExteraMotion.duration(
                                  context,
                                  ExteraSprings.smoothDuration,
                                ),
                                curve: ExteraSprings.smooth,
                                alignment: Alignment.bottomCenter,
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
                                  child: bannerChild,
                                ),
                              ),
                              _buildStagedCustomEmojiStrip(p, floating: true),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: <Widget>[
                                    _buildSendAsSlot(
                                      p,
                                      height: ExteraTokens.floatingComposerHeight,
                                    ),
                                    if (_buildBotMenuPill(
                                      p,
                                      rowHeight:
                                          ExteraTokens.floatingComposerHeight,
                                    )
                                        case final botPill?)
                                      botPill,
                                    if (_buildBotCommandsButton(
                                      p,
                                      rowHeight:
                                          ExteraTokens.floatingComposerHeight,
                                    )
                                        case final cmdBtn?)
                                      cmdBtn,
                                    _buildAttachButton(
                                      p,
                                      height:
                                          ExteraTokens.floatingComposerHeight,
                                    ),
                                    Expanded(
                                      child: _buildTextField(
                                        p,
                                        verticalPadding: 13.0,
                                      ),
                                    ),
                                    if (_buildReplyKeyboardToggle(
                                      p,
                                      height:
                                          ExteraTokens.floatingComposerHeight,
                                    )
                                        case final rkBtn?)
                                      rkBtn,
                                    _buildFormattingToggleSlot(
                                      p,
                                      height:
                                          ExteraTokens.floatingComposerHeight,
                                    ),
                                    _ComposerIconButton(
                                      icon: 'emoji',
                                      tooltip: 'Emoji & stickers',
                                      palette: p,
                                      height:
                                          ExteraTokens.floatingComposerHeight,
                                      active: widget.emojiPickerOpen,
                                      onTap: widget.onToggleEmojiPicker,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: widget.controller,
                        builder: (ctx, value, _) {
                          final hasText = value.text.trim().isNotEmpty;
                          final showSend = hasText ||
                              isEditing ||
                              widget.pendingAttachments.isNotEmpty;
                          return SizedBox(
                            width: 44,
                            height: 44,
                            child: AnimatedSwitcher(
                              duration: ExteraMotion.duration(
                                context,
                                const Duration(milliseconds: 240),
                              ),
                              reverseDuration: ExteraMotion.duration(
                                context,
                                const Duration(milliseconds: 180),
                              ),
                              switchInCurve: Curves.linear,
                              switchOutCurve: Curves.linear,
                              transitionBuilder: _buildSendMicMorphTransition,
                              child: showSend
                                  ? _GlassActionCircle(
                                      key: ValueKey<String>(
                                        'glass_send_$isEditing',
                                      ),
                                      palette: p,
                                      config: config,
                                      icon: isEditing ? 'check' : 'send',
                                      tooltip: (_slowmodeRemaining > 0 &&
                                              !isEditing)
                                          ? 'Slowmode ${_formatSlowmode(_slowmodeRemaining)}'
                                          : (isEditing
                                              ? 'Save changes'
                                              : 'Send (right-click for options)'),
                                      accentTinted:
                                          !(_slowmodeRemaining > 0 && !isEditing),
                                      surfaceStyleOverride: pillSurfaceStyle,
                                      outlineStyleOverride: pillOutlineStyle,
                                      skipBackdropBlur: false,
                                      onTap: (_slowmodeRemaining > 0 &&
                                              !isEditing)
                                          ? null
                                          : _handleSend,
                                      onLongPress: hasText && !isEditing
                                          ? () => _openEffectsForAnchor(ctx)
                                          : null,
                                      onSecondaryTapUp: hasText && !isEditing
                                          ? (d) => _openSendOptionsMenu(
                                                ctx,
                                                d.globalPosition,
                                              )
                                          : null,
                                    )
                                  : _wrapMicGesture(
                                      _buildModeIconMorph(
                                        context,
                                        keyPrefix: 'glass',
                                        child: _GlassActionCircle(
                                          key: const ValueKey<String>('glass_mic'),
                                          palette: p,
                                          config: config,
                                          icon: _videoNoteMode ? 'video' : 'mic',
                                          tooltip: _videoNoteMode
                                              ? 'Hold to record video note (tap for voice)'
                                              : 'Hold to record voice message (tap for video note)',
                                          accentTinted: false,
                                          surfaceStyleOverride: pillSurfaceStyle,
                                          outlineStyleOverride: pillOutlineStyle,
                                          skipBackdropBlur: false,
                                          onTap: null,
                                        ),
                                      ),
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final animDuration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 210,
      standardMs: 140,
    );
    final animCurve = Material3Tokens.curveFor(config.transitionMode);

    Widget body;
    if (widget.voiceRecord.recording) {
      body = _VoiceRecordingBar(
        palette: p,
        config: config,
        voiceRecord: widget.voiceRecord,
        floating: config.composerStyle != ComposerStyle.classic,
        floatingBorder: _floatingBorder(p),
        locked: _voiceLocked || !_micHoldStarted,
        dragOffset: _voiceDragOffset,
        onCancel: () => widget.onStopVoiceRecord?.call(false),
        onSend: () => widget.onStopVoiceRecord?.call(true),
      );
      return Listener(
        onPointerMove: _onGlobalVoicePointerMove,
        onPointerUp: _onGlobalVoicePointerUp,
        onPointerCancel: _onGlobalVoicePointerCancel,
        child: body,
      );
    }

    final Widget coreBar;
    switch (config.composerStyle) {
      case ComposerStyle.classic:
        coreBar = _buildClassic(context, p, animDuration, animCurve);
        break;
      case ComposerStyle.floating:
        coreBar = _buildFloating(context, p, animDuration, animCurve);
        break;
      case ComposerStyle.floatingOverBlur:
        coreBar = _buildFloatingOverBlur(context, p, animDuration, animCurve);
        break;
    }

    final richKb = widget.store?.replyKeyboardRich ??
        const ReplyKeyboardRich.empty();
    final legacyKbRows = widget.store?.replyKeyboard ?? const <List<String>>[];
    final effectiveKb = richKb.isNotEmpty
        ? richKb
        : ReplyKeyboardRich(
            rows: legacyKbRows
                .map(
                  (row) => row
                      .map((label) => ReplyKeyboardButtonModel(text: label))
                      .toList(growable: false),
                )
                .toList(growable: false),
          );
    final showReplyKb = effectiveKb.isNotEmpty && _replyKeyboardExpanded;
    final Widget withReplyKb = showReplyKb
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              coreBar,
              _ReplyKeyboardPanel(
                palette: p,
                config: config,
                keyboard: effectiveKb,
                floating: config.composerStyle != ComposerStyle.classic,
                onPressButton: (btn) {
                  widget.store?.handleReplyKeyboardButton(btn);
                  if (effectiveKb.singleUse) {
                    setState(() => _replyKeyboardExpanded = false);
                  }
                },
              ),
            ],
          )
        : coreBar;

    final Widget withSpellcheck = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildSpellcheckBar(
          p,
          floating: config.composerStyle != ComposerStyle.classic,
        ),
        withReplyKb,
      ],
    );

    final hasModifiers =
        (_slowmodeRemaining > 0 && widget.editingMessage == null) ||
            widget.disableWebPreview ||
            widget.invertMedia ||
            _selectedEffect != null;
    final Widget withModifiers = hasModifiers
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _ComposerStatusStrip(
                palette: p,
                config: config,
                slowmodeLabel: _slowmodeRemaining > 0
                    ? 'Slowmode ${_formatSlowmode(_slowmodeRemaining)}'
                    : '',
                disableWebPreview: widget.disableWebPreview,
                onClearWebPreview: widget.onToggleDisableWebPreview != null
                    ? () => widget.onToggleDisableWebPreview!(false)
                    : null,
                invertMedia: widget.invertMedia,
                onClearInvertMedia: widget.onToggleInvertMedia != null
                    ? () => widget.onToggleInvertMedia!(false)
                    : null,
                selectedEffect: _selectedEffect,
                onClearEffect: () => setState(() => _selectedEffect = null),
              ),
              withSpellcheck,
            ],
          )
        : withSpellcheck;

    return Listener(
      onPointerMove: _onGlobalVoicePointerMove,
      onPointerUp: _onGlobalVoicePointerUp,
      onPointerCancel: _onGlobalVoicePointerCancel,
      child: ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, child) {
        final evalResult = _inlineCurrencyResult;
        final Widget? inlineCurrencyBanner = evalResult != null
            ? _InlineCurrencyEvalBanner(
                palette: p,
                config: config,
                result: evalResult,
                floating: config.composerStyle != ComposerStyle.classic,
                onApply: () => _applyInlineCurrencyEval(evalResult),
                onDismiss: () {
                  setState(() {
                    _dismissedInlineCurrencyText = widget.controller.text;
                    _inlineCurrencyResult = null;
                  });
                },
              )
            : null;
        final Widget effectiveChild = inlineCurrencyBanner != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  inlineCurrencyBanner,
                  child!,
                ],
              )
            : child!;

        final store = widget.store;
        final inlineMatch = _kInlineBotPattern.firstMatch(value.text);
        final inlineState = store?.inlineBotResults;
        final showInlinePopup = store != null &&
            inlineMatch != null &&
            widget.editingMessage == null &&
            inlineState != null &&
            (inlineState.loading ||
                inlineState.results.isNotEmpty ||
                inlineState.botUsername.isNotEmpty);
        if (showInlinePopup) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AnimatedSize(
                duration: ExteraMotion.duration(
                  context,
                  ExteraSprings.smoothDuration,
                ),
                curve: ExteraSprings.smooth,
                alignment: Alignment.bottomCenter,
                child: AnimatedSwitcher(
                  duration: ExteraMotion.duration(
                    context,
                    ExteraSprings.smoothDuration,
                  ),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeIn,
                  child: _InlineBotPopup(
                    key: ValueKey<String>(
                      'inline_bot_${inlineState.botUsername}',
                    ),
                    palette: p,
                    config: config,
                    store: store,
                    state: inlineState,
                    onPick: (item) {
                      final peerId =
                          widget.peerInfo?.peerId ?? store.activePeerId;
                      store.sendInlineResult(
                        peerId,
                        inlineState.botId,
                        inlineState.queryId,
                        item.id,
                      );
                      widget.controller.clear();
                      widget.focusNode.requestFocus();
                    },
                    onLoadMore: inlineState.nextOffset.isNotEmpty
                        ? () {
                            final peerId =
                                widget.peerInfo?.peerId ?? store.activePeerId;
                            store.queryInlineBot(
                              peerId,
                              inlineState.botUsername,
                              inlineState.query,
                              offset: inlineState.nextOffset,
                            );
                          }
                        : null,
                    onClose: () => store.clearInlineBotResults(),
                  ),
                ),
              ),
              effectiveChild,
            ],
          );
        }

        final tok = _ComposerAutocompleteHelper.match(
          value.text,
          value.selection,
        );
        final acItems = (tok != null &&
                tok.signature != _dismissedAutocompleteSignature)
            ? _resolveAutocompleteItems(tok)
            : const <_AutocompleteItem>[];
        if (tok != null && acItems.isNotEmpty) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _ComposerAutocompleteOverlay(
                palette: p,
                config: config,
                items: acItems,
                selectedIndex: _autocompleteIndex.clamp(0, acItems.length - 1),
                onPick: (item) => _applyAutocompleteItem(tok, item),
              ),
              effectiveChild,
            ],
          );
        }

        if (!widget.suggestEmoji) {
          return effectiveChild;
        }
        final suggestions =
            _EmojiSuggestionHelper.match(value.text, value.selection);
        if (suggestions.isEmpty) {
          return effectiveChild;
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _EmojiSuggestionStrip(
              palette: p,
              config: config,
              suggestions: suggestions,
              onPick: (emoji) {
                _EmojiSuggestionHelper.apply(widget.controller, emoji);
                widget.focusNode.requestFocus();
              },
            ),
            effectiveChild,
          ],
        );
      },
      child: withModifiers,
    ),
    );
  }
}

class _ComposerTextField extends StatefulWidget {
  const _ComposerTextField({
    required this.palette,
    required this.config,
    required this.controller,
    required this.focusNode,
    required this.replyingTo,
    required this.editingMessage,
    required this.onCancelReply,
    required this.onCancelEdit,
    required this.onSend,
    required this.onPasteImage,
    this.onTyping,
    this.onFormatWrap,
    this.onFormatCodeBlock,
    this.onFormatQuote,
    this.onFormatCollapsedQuote,
    this.onFormatLink,
    this.onClearFormat,
    this.onEditLastMessage,
    this.onAutocompleteKeyEvent,
    required this.sendWithCtrlEnter,
    required this.verticalPadding,
    this.hintPlaceholder = '',
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ChatMessage? replyingTo;
  final ChatMessage? editingMessage;
  final VoidCallback onCancelReply;
  final VoidCallback? onCancelEdit;
  final VoidCallback onSend;
  final VoidCallback? onPasteImage;
  final VoidCallback? onTyping;
  final void Function(String prefix, String suffix)? onFormatWrap;
  final VoidCallback? onFormatCodeBlock;
  final VoidCallback? onFormatQuote;
  final VoidCallback? onFormatCollapsedQuote;
  final VoidCallback? onFormatLink;
  final VoidCallback? onClearFormat;
  final VoidCallback? onEditLastMessage;
  final KeyEventResult Function(KeyEvent)? onAutocompleteKeyEvent;
  final bool sendWithCtrlEnter;
  final double verticalPadding;
  final String hintPlaceholder;

  @override
  State<_ComposerTextField> createState() => _ComposerTextFieldState();
}

class _ComposerTextFieldState extends State<_ComposerTextField> {
  FocusNode? _hookedFocusNode;
  FocusOnKeyEventCallback? _chainedOnKeyEvent;
  EditableTextState? _toolbarEditableState;
  bool _contextMenuOpen = false;

  @override
  void initState() {
    super.initState();
    _attachFocusNode(widget.focusNode);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  @override
  void didUpdateWidget(_ComposerTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.focusNode, widget.focusNode)) {
      _attachFocusNode(widget.focusNode);
    }
  }

  @override
  void dispose() {
    _detachFocusNode();
    _toolbarEditableState = null;
    _contextMenuOpen = false;
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    super.dispose();
  }

  void _attachFocusNode(FocusNode node) {
    if (identical(_hookedFocusNode, node) &&
        identical(node.onKeyEvent, _handleFocusNodeKeyEvent)) {
      return;
    }
    _detachFocusNode();
    _hookedFocusNode = node;
    final prev = node.onKeyEvent;
    _chainedOnKeyEvent = identical(prev, _handleFocusNodeKeyEvent) ? null : prev;
    node.onKeyEvent = _handleFocusNodeKeyEvent;
  }

  void _detachFocusNode() {
    final node = _hookedFocusNode;
    if (node != null && identical(node.onKeyEvent, _handleFocusNodeKeyEvent)) {
      node.onKeyEvent = _chainedOnKeyEvent;
    }
    _hookedFocusNode = null;
    _chainedOnKeyEvent = null;
  }

  // Handle Escape (context menu / edit / reply) and empty-composer ArrowUp
  // directly on focusNode before EditableText's internal Actions consume them.
  KeyEventResult _handleFocusNodeKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.physicalKey == PhysicalKeyboardKey.escape &&
        _contextMenuOpen) {
      _toolbarEditableState?.hideToolbar();
      ContextMenuController.removeAny();
      _toolbarEditableState = null;
      _contextMenuOpen = false;
      return KeyEventResult.handled;
    }
    if (widget.onAutocompleteKeyEvent != null) {
      final acRes = widget.onAutocompleteKeyEvent!(event);
      if (acRes == KeyEventResult.handled) {
        return KeyEventResult.handled;
      }
    }
    if (event is KeyDownEvent) {
      final pk = event.physicalKey;
      final hw = HardwareKeyboard.instance;
      final ctrlOrMeta = hw.isControlPressed || hw.isMetaPressed;
      if (pk == PhysicalKeyboardKey.escape) {
        if (widget.editingMessage != null) {
          widget.onCancelEdit?.call();
          return KeyEventResult.handled;
        }
        if (widget.replyingTo != null) {
          widget.onCancelReply();
          return KeyEventResult.handled;
        }
      }
      if (pk == PhysicalKeyboardKey.arrowUp &&
          !ctrlOrMeta &&
          !hw.isAltPressed &&
          !hw.isShiftPressed &&
          widget.controller.text.isEmpty &&
          widget.editingMessage == null &&
          widget.onEditLastMessage != null) {
        widget.onEditLastMessage!();
        return KeyEventResult.handled;
      }
    }
    if (_chainedOnKeyEvent != null) {
      return _chainedOnKeyEvent!(node, event);
    }
    return KeyEventResult.ignored;
  }

  // HardwareKeyboard runs before TextField's PasteTextIntent consumes Ctrl+V,
  // allowing clipboard image/file paste even when text/plain carries a path.
  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted ||
        widget.onPasteImage == null ||
        !widget.focusNode.hasFocus ||
        event is! KeyDownEvent) {
      return false;
    }
    final hw = HardwareKeyboard.instance;
    final ctrlOrMeta = hw.isControlPressed || hw.isMetaPressed;
    if (ctrlOrMeta && event.physicalKey == PhysicalKeyboardKey.keyV) {
      widget.onPasteImage?.call();
    }
    return false;
  }

  static bool _looksLikeFilePathText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList(growable: false);
    if (lines.isEmpty) {
      return false;
    }
    for (final line in lines) {
      if (line.startsWith('file://')) {
        continue;
      }
      if (line.startsWith('/') || RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(line)) {
        try {
          if (FileSystemEntity.typeSync(line) !=
              FileSystemEntityType.notFound) {
            continue;
          }
        } catch (_) {}
      }
      return false;
    }
    return true;
  }

  Future<void> _handleToolbarPaste(EditableTextState editableTextState) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final plain = data?.text ?? '';
    final pathLike = _looksLikeFilePathText(plain);
    if (plain.isEmpty || pathLike) {
      if (widget.onPasteImage != null) {
        widget.onPasteImage!.call();
        return;
      }
    }
    if (editableTextState.mounted) {
      editableTextState.pasteText(SelectionChangedCause.toolbar);
    }
    widget.onPasteImage?.call();
  }

  Widget _buildContextMenu(
    BuildContext menuContext,
    EditableTextState editableTextState,
  ) {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final anchor = editableTextState.contextMenuAnchors.primaryAnchor;
    final hasSelection = !widget.controller.selection.isCollapsed;
    final hasText = widget.controller.text.isNotEmpty;
    final canFormat = widget.onFormatWrap != null;

    void closeMenu() => editableTextState.hideToolbar();

    final items = <_ComposerContextMenuItem>[
      if (hasSelection)
        _ComposerContextMenuItem(
          icon: 'edit',
          label: 'Cut',
          shortcut: 'Ctrl+X',
          onTap: () {
            editableTextState.cutSelection(SelectionChangedCause.toolbar);
          },
        ),
      if (hasSelection)
        _ComposerContextMenuItem(
          icon: 'copy',
          label: 'Copy',
          shortcut: 'Ctrl+C',
          onTap: () {
            editableTextState.copySelection(SelectionChangedCause.toolbar);
          },
        ),
      _ComposerContextMenuItem(
        icon: 'attach',
        label: 'Paste',
        shortcut: 'Ctrl+V',
        onTap: () {
          closeMenu();
          unawaited(_handleToolbarPaste(editableTextState));
        },
      ),
      if (hasText)
        _ComposerContextMenuItem(
          icon: 'check_circle',
          label: 'Select All',
          shortcut: 'Ctrl+A',
          onTap: () {
            editableTextState.selectAll(SelectionChangedCause.toolbar);
          },
        ),
    ];

    final formatItems = <_ComposerContextMenuItem>[
      if (canFormat) ...<_ComposerContextMenuItem>[
        _ComposerContextMenuItem(
          glyph: 'B',
          glyphWeight: FontWeight.w800,
          label: 'Bold',
          shortcut: 'Ctrl+B',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('**', '**');
          },
        ),
        _ComposerContextMenuItem(
          glyph: 'I',
          glyphWeight: FontWeight.w600,
          glyphItalic: true,
          label: 'Italic',
          shortcut: 'Ctrl+I',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('__', '__');
          },
        ),
        _ComposerContextMenuItem(
          glyph: 'U',
          glyphWeight: FontWeight.w600,
          glyphUnderline: true,
          label: 'Underline',
          shortcut: 'Ctrl+U',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('<u>', '</u>');
          },
        ),
        _ComposerContextMenuItem(
          glyph: 'S',
          glyphWeight: FontWeight.w600,
          glyphStrike: true,
          label: 'Strikethrough',
          shortcut: 'Ctrl+Shift+X',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('~~', '~~');
          },
        ),
        _ComposerContextMenuItem(
          icon: 'code',
          label: 'Monospace',
          shortcut: 'Ctrl+Shift+M',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('`', '`');
          },
        ),
        if (widget.onFormatCodeBlock != null)
          _ComposerContextMenuItem(
            glyph: '{}',
            glyphWeight: FontWeight.w700,
            glyphMono: true,
            label: 'Code Block',
            shortcut: 'Ctrl+Shift+C',
            onTap: () {
              closeMenu();
              widget.onFormatCodeBlock!();
            },
          ),
        _ComposerContextMenuItem(
          icon: 'eye_off',
          label: 'Spoiler',
          shortcut: 'Ctrl+Shift+P',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('||', '||');
          },
        ),
        if (widget.onFormatQuote != null)
          _ComposerContextMenuItem(
            icon: 'mini_quote',
            label: 'Quote',
            shortcut: 'Ctrl+Shift+.',
            onTap: () {
              closeMenu();
              widget.onFormatQuote!();
            },
          ),
        if (widget.onFormatCollapsedQuote != null)
          _ComposerContextMenuItem(
            icon: 'mini_quote',
            subIcon: 'arrow_down',
            label: 'Expandable Quote',
            onTap: () {
              closeMenu();
              widget.onFormatCollapsedQuote!();
            },
          ),
        if (widget.onFormatLink != null)
          _ComposerContextMenuItem(
            icon: 'link',
            label: 'Create Link',
            shortcut: 'Ctrl+K',
            onTap: () {
              closeMenu();
              widget.onFormatLink!();
            },
          ),
        if (widget.onClearFormat != null)
          _ComposerContextMenuItem(
            icon: 'clear',
            label: 'Clear Formatting',
            shortcut: 'Ctrl+Shift+N',
            onTap: () {
              closeMenu();
              widget.onClearFormat!();
            },
          ),
      ],
    ];

    final effectiveSurface = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;

    return _ToolbarLifecycleHost(
      onMount: () {
        _toolbarEditableState = editableTextState;
        _contextMenuOpen = true;
        DesktopShortcutController.setActiveTransientMenuDismiss(closeMenu);
      },
      onUnmount: () {
        if (identical(_toolbarEditableState, editableTextState)) {
          _toolbarEditableState = null;
          _contextMenuOpen = false;
          DesktopShortcutController.setActiveTransientMenuDismiss(null);
        }
      },
      child: TextSelectionToolbar(
        anchorAbove: anchor,
        anchorBelow: anchor,
        toolbarBuilder: (ctx, child) {
          final maxMenuH = (MediaQuery.sizeOf(ctx).height * 0.72)
              .clamp(200.0, 440.0)
              .toDouble();
          return Material(
            type: MaterialType.transparency,
            child: DefaultTextStyle(
              style: TextStyle(
                decoration: TextDecoration.none,
                color: p.textPrimary,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
              child: GlassSurface(
                palette: p,
                baseColor: p.elevatedBg,
                surfaceStyle: effectiveSurface,
                outlineStyle:
                    config.glassOutlineStyle == GlassOutlineStyle.hidden
                        ? GlassOutlineStyle.glare
                        : config.glassOutlineStyle,
                borderRadius: BorderRadius.circular(18),
                width: 236,
                padding: const EdgeInsets.symmetric(vertical: 6),
                shadows: <BoxShadow>[
                  BoxShadow(
                    color: p.isDark
                        ? const Color(0x46000000)
                        : const Color(0x26000000),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxMenuH),
                  child: Scrollbar(
                    thickness: 3.0,
                    radius: const Radius.circular(99),
                    child: SingleChildScrollView(
                      primary: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (final item in items)
                            _ComposerMenuRow(
                              palette: p,
                              fontFamily: fontFamily,
                              item: item,
                            ),
                          if (items.isNotEmpty && formatItems.isNotEmpty)
                            Container(
                              height: 0.75,
                              margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                              color: p.divider.withValues(
                                alpha: p.isDark ? 0.42 : 0.72,
                              ),
                            ),
                          for (final item in formatItems)
                            _ComposerMenuRow(
                              palette: p,
                              fontFamily: fontFamily,
                              item: item,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        children: const <Widget>[SizedBox.shrink()],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: widget.verticalPadding),
      child: Focus(
        onKeyEvent: (_, event) {
          if (widget.onAutocompleteKeyEvent != null) {
            final acRes = widget.onAutocompleteKeyEvent!(event);
            if (acRes == KeyEventResult.handled) {
              return KeyEventResult.handled;
            }
          }
          if (event is KeyDownEvent) {
            final pk = event.physicalKey;
            final hw = HardwareKeyboard.instance;
            final ctrlOrMeta = hw.isControlPressed || hw.isMetaPressed;

            if (pk == PhysicalKeyboardKey.escape) {
              if (widget.editingMessage != null) {
                widget.onCancelEdit?.call();
                return KeyEventResult.handled;
              }
              if (widget.replyingTo != null) {
                widget.onCancelReply();
                return KeyEventResult.handled;
              }
            }
            if (pk == PhysicalKeyboardKey.arrowUp &&
                !ctrlOrMeta &&
                !hw.isAltPressed &&
                !hw.isShiftPressed &&
                widget.controller.text.isEmpty &&
                widget.editingMessage == null &&
                widget.onEditLastMessage != null) {
              widget.onEditLastMessage!();
              return KeyEventResult.handled;
            }
            if (pk == PhysicalKeyboardKey.enter ||
                pk == PhysicalKeyboardKey.numpadEnter) {
              final shouldSend =
                  widget.sendWithCtrlEnter ? ctrlOrMeta : !hw.isShiftPressed;
              if (shouldSend) {
                widget.onSend();
                return KeyEventResult.handled;
              }
            }
            if (widget.onFormatWrap != null && ctrlOrMeta && !hw.isAltPressed) {
              final shift = hw.isShiftPressed;
              if (!shift && pk == PhysicalKeyboardKey.keyB) {
                widget.onFormatWrap!('**', '**');
                return KeyEventResult.handled;
              }
              if (!shift && pk == PhysicalKeyboardKey.keyI) {
                widget.onFormatWrap!('__', '__');
                return KeyEventResult.handled;
              }
              if (!shift && pk == PhysicalKeyboardKey.keyU) {
                widget.onFormatWrap!('<u>', '</u>');
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.keyX) {
                widget.onFormatWrap!('~~', '~~');
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.keyM) {
                widget.onFormatWrap!('`', '`');
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.keyC) {
                widget.onFormatCodeBlock?.call();
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.keyP) {
                widget.onFormatWrap!('||', '||');
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.period) {
                widget.onFormatQuote?.call();
                return KeyEventResult.handled;
              }
              if (!shift && pk == PhysicalKeyboardKey.keyK) {
                widget.onFormatLink?.call();
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.keyN) {
                widget.onClearFormat?.call();
                return KeyEventResult.handled;
              }
            }
            if (ctrlOrMeta &&
                hw.isAltPressed &&
                hw.isShiftPressed &&
                pk == PhysicalKeyboardKey.period) {
              widget.onFormatCollapsedQuote?.call();
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: TextField(
          controller: widget.controller,
          focusNode: widget.focusNode,
          onChanged: (_) => widget.onTyping?.call(),
          contextMenuBuilder: _buildContextMenu,
          minLines: 1,
          maxLines: 5,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 14,
            height: 1.35,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
          cursorColor: p.accent,
          decoration: InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            hintText: widget.editingMessage != null
                ? 'Edit message'
                : (widget.hintPlaceholder.isNotEmpty
                    ? widget.hintPlaceholder
                    : 'Message'),
            hintStyle: TextStyle(
              color: p.textSecondary,
              fontSize: 14,
              height: 1.35,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerCloseButton extends StatefulWidget {
  const _BannerCloseButton({
    required this.palette,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  State<_BannerCloseButton> createState() => _BannerCloseButtonState();
}

class _BannerCloseButtonState extends State<_BannerCloseButton> {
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
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              'close',
              size: 16,
              color: _hovered ? p.iconPrimary : p.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _IntegratedEditBanner extends StatelessWidget {
  const _IntegratedEditBanner({
    super.key,
    required this.palette,
    required this.config,
    required this.message,
    required this.onCancel,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatMessage message;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final preview = message.text.isNotEmpty
        ? message.text.replaceAll('\n', ' ')
        : (message.mediaLabel.isNotEmpty
            ? message.mediaLabel
            : message.mediaType);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 10, 6),
          child: Row(
            children: <Widget>[
              SolarIcon('edit', size: 17, color: p.accent),
              const SizedBox(width: 9),
              Container(
                width: 2.5,
                height: 28.0,
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(1.25),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      'Edit message',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (preview.isNotEmpty)
                      Text.rich(
                        TextSpan(
                          children: buildAppleEmojiSpans(
                            preview,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              _BannerCloseButton(
                palette: p,
                tooltip: 'Cancel edit',
                onTap: onCancel,
              ),
            ],
          ),
        ),
        Container(
          height: 1.0,
          margin: const EdgeInsets.symmetric(horizontal: 14),
          color: p.divider.withValues(alpha: p.isDark ? 0.35 : 0.65),
        ),
      ],
    );
  }
}

class _EditDockStrip extends StatelessWidget {
  const _EditDockStrip({
    super.key,
    required this.palette,
    required this.config,
    required this.message,
    required this.hasTopDivider,
    required this.onCancel,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatMessage message;
  final bool hasTopDivider;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final preview = message.text.isNotEmpty
        ? message.text.replaceAll('\n', ' ')
        : (message.mediaLabel.isNotEmpty
            ? message.mediaLabel
            : message.mediaType);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 7, 10, 5),
      decoration: BoxDecoration(
        color: p.composerBg,
        border: hasTopDivider
            ? Border(top: BorderSide(color: p.divider, width: 1.0))
            : null,
      ),
      child: Row(
        children: <Widget>[
          SolarIcon('edit', size: 17, color: p.accent),
          const SizedBox(width: 9),
          Container(
            width: 2.5,
            height: 28.0,
            decoration: BoxDecoration(
              color: p.accent,
              borderRadius: BorderRadius.circular(1.25),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'Edit message',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                if (preview.isNotEmpty)
                  Text.rich(
                    TextSpan(
                      children: buildAppleEmojiSpans(
                        preview,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          _BannerCloseButton(
            palette: p,
            tooltip: 'Cancel edit',
            onTap: onCancel,
          ),
        ],
      ),
    );
  }
}

class _MessageEffectTile extends StatefulWidget {
  const _MessageEffectTile({
    required this.palette,
    required this.effect,
    required this.selected,
    required this.locked,
    required this.onTap,
    required this.onSecondaryTap,
  });

  final ExteraPalette palette;
  final MessageEffectItem effect;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;
  final VoidCallback onSecondaryTap;

  @override
  State<_MessageEffectTile> createState() => _MessageEffectTileState();
}

class _MessageEffectTileState extends State<_MessageEffectTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final emoji = widget.effect.emoticon;
    return ExteraSpringTap(
      pressScale: 0.92,
      onTap: widget.onTap,
      onSecondaryTapUp: (_) => widget.onSecondaryTap(),
      onHoverChanged: (h) => setState(() => _hovered = h),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: widget.selected
              ? p.accentSoft
              : (_hovered ? p.hoverRow : p.searchBg.withValues(alpha: 0.55)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: widget.selected
                ? p.accent.withValues(alpha: 0.7)
                : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Opacity(
              opacity: widget.locked ? 0.55 : 1.0,
              child: emoji.isNotEmpty
                  ? AppleEmojiGlyph(emoji: emoji, size: 22)
                  : SolarIcon(
                      'star',
                      size: 18,
                      color: widget.selected ? p.accent : p.iconSecondary,
                    ),
            ),
            if (widget.locked)
              Positioned(
                right: 3,
                bottom: 3,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: p.elevatedBg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon('premium', size: 9.5, color: p.accent),
                ),
              )
            else if (widget.selected)
              Positioned(
                right: 3,
                top: 3,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: p.accent,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon('check', size: 8, color: p.onAccent),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BotCommandMenuRow extends StatefulWidget {
  const _BotCommandMenuRow({
    required this.palette,
    required this.fontFamily,
    required this.command,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final BotCommandItem command;
  final VoidCallback onTap;

  @override
  State<_BotCommandMenuRow> createState() => _BotCommandMenuRowState();
}

class _BotCommandMenuRowState extends State<_BotCommandMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.985,
      onTap: widget.onTap,
      onHoverChanged: (h) => setState(() => _hovered = h),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: _hovered ? p.hoverRow : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: <Widget>[
            Text(
              '/${widget.command.command}',
              style: TextStyle(
                color: p.accent,
                fontSize: 12.6,
                fontWeight: FontWeight.w600,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            if (widget.command.description.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.command.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.0,
                    fontFamily: widget.fontFamily,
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
}

class _IntegratedReplyBanner extends StatelessWidget {
  const _IntegratedReplyBanner({
    super.key,
    required this.palette,
    required this.config,
    required this.message,
    required this.onCancel,
    this.store,
    this.replyThumb,
    this.replyQuote = '',
    this.onClearQuote,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore? store;
  final ChatMessage message;
  final VoidCallback onCancel;
  final Uint8List? replyThumb;
  final String replyQuote;
  final VoidCallback? onClearQuote;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final msg = message;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final authorColor = config.replyColors
        ? ExteraTokens.peerColor(msg.fromColorIndex)
        : p.accent;
    final authorName = msg.fromName.isNotEmpty ? msg.fromName : 'Message';
    final hasQuote = replyQuote.trim().isNotEmpty;
    final snippet = hasQuote
        ? replyQuote.trim()
        : (msg.text.isNotEmpty
            ? msg.text
            : (msg.mediaLabel.isNotEmpty ? msg.mediaLabel : msg.mediaType));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 10, 6),
          child: Row(
            children: <Widget>[
              Container(
                width: 3.0,
                height: 30.0,
                decoration: BoxDecoration(
                  color: authorColor,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
              const SizedBox(width: 9),
              _ReactiveReplyThumb(
                store: store,
                message: msg,
                fallbackThumb: replyThumb,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                hasQuote
                                    ? 'Quote from $authorName'
                                    : 'Reply to $authorName',
                                style: TextStyle(
                                  color: authorColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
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
                        if (hasQuote) ...<Widget>[
                          const SizedBox(width: 5),
                          SolarIcon('mini_quote', size: 11, color: authorColor),
                        ],
                      ],
                    ),
                    if (snippet.isNotEmpty)
                      Text.rich(
                        TextSpan(
                          children: buildAppleEmojiSpans(
                            snippet.replaceAll('\n', ' '),
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                              fontStyle: hasQuote
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              if (hasQuote && onClearQuote != null) ...<Widget>[
                const SizedBox(width: 4),
                _BannerCloseButton(
                  palette: p,
                  tooltip: 'Clear quote',
                  onTap: onClearQuote!,
                ),
              ],
              const SizedBox(width: 4),
              _BannerCloseButton(
                palette: p,
                tooltip: 'Cancel reply',
                onTap: onCancel,
              ),
            ],
          ),
        ),
        Container(
          height: 1.0,
          margin: const EdgeInsets.symmetric(horizontal: 14),
          color: p.divider.withValues(alpha: p.isDark ? 0.35 : 0.65),
        ),
      ],
    );
  }
}

class _ReactiveReplyThumb extends StatelessWidget {
  const _ReactiveReplyThumb({
    required this.store,
    required this.message,
    required this.fallbackThumb,
  });

  final ChatStore? store;
  final ChatMessage message;
  final Uint8List? fallbackThumb;

  @override
  Widget build(BuildContext context) {
    final st = store;
    final isPhoto = message.mediaType == 'photo';
    final hasThumbMedia = isPhoto ||
        message.mediaType == 'video' ||
        message.mediaType == 'gif' ||
        message.mediaType == 'video_note';
    if (st == null || !hasThumbMedia) {
      if (fallbackThumb == null) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(right: 9),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(ExteraTokens.replyRadius),
          child: Image.memory(
            fallbackThumb!,
            width: 30,
            height: 30,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
        ),
      );
    }
    final listenable = isPhoto
        ? st.photoNotifier(message.peerId, message.msgId)
        : st.docThumbNotifier(message.peerId, message.msgId);
    return ValueListenableBuilder<int>(
      valueListenable: listenable,
      builder: (context, _, __) {
        final bytes = isPhoto
            ? st.photoFor(message.peerId, message.msgId)
            : st.docThumbFor(message.peerId, message.msgId);
        final resolved = bytes ?? fallbackThumb;
        if (resolved == null) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(right: 9),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(ExteraTokens.replyRadius),
            child: Image.memory(
              resolved,
              width: 30,
              height: 30,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          ),
        );
      },
    );
  }
}

class _ReplyDockStrip extends StatelessWidget {
  const _ReplyDockStrip({
    super.key,
    required this.palette,
    required this.config,
    required this.message,
    required this.floating,
    required this.onCancel,
    this.store,
    this.replyThumb,
    this.replyQuote = '',
    this.onClearQuote,
    this.hasTopDivider = true,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore? store;
  final ChatMessage message;
  final bool floating;
  final VoidCallback onCancel;
  final Uint8List? replyThumb;
  final String replyQuote;
  final VoidCallback? onClearQuote;
  final bool hasTopDivider;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final msg = message;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final authorColor = config.replyColors
        ? ExteraTokens.peerColor(msg.fromColorIndex)
        : p.accent;
    final authorName = msg.fromName.isNotEmpty ? msg.fromName : 'Message';
    final hasQuote = replyQuote.trim().isNotEmpty;
    final snippet = hasQuote
        ? replyQuote.trim()
        : (msg.text.isNotEmpty
            ? msg.text
            : (msg.mediaLabel.isNotEmpty ? msg.mediaLabel : msg.mediaType));

    final row = Row(
      children: <Widget>[
        Container(
          width: 3.0,
          height: 30.0,
          decoration: BoxDecoration(
            color: authorColor,
            borderRadius: BorderRadius.circular(1.5),
          ),
        ),
        const SizedBox(width: 9),
        _ReactiveReplyThumb(
          store: store,
          message: msg,
          fallbackThumb: replyThumb,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          hasQuote
                              ? 'Quote from $authorName'
                              : 'Reply to $authorName',
                          style: TextStyle(
                            color: authorColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (hasQuote) ...<Widget>[
                    const SizedBox(width: 5),
                    SolarIcon('mini_quote', size: 11, color: authorColor),
                  ],
                ],
              ),
              if (snippet.isNotEmpty)
                Text.rich(
                  TextSpan(
                    children: buildAppleEmojiSpans(
                      snippet.replaceAll('\n', ' '),
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontStyle:
                            hasQuote ? FontStyle.italic : FontStyle.normal,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        if (hasQuote && onClearQuote != null) ...<Widget>[
          const SizedBox(width: 4),
          _BannerCloseButton(
            palette: p,
            tooltip: 'Clear quote',
            onTap: onClearQuote!,
          ),
        ],
        const SizedBox(width: 4),
        _BannerCloseButton(
          palette: p,
          tooltip: 'Cancel reply',
          onTap: onCancel,
        ),
      ],
    );

    if (!floating) {
      return Container(
        padding: const EdgeInsets.fromLTRB(14, 7, 10, 5),
        decoration: BoxDecoration(
          color: p.composerBg,
          border: hasTopDivider
              ? Border(top: BorderSide(color: p.divider, width: 1.0))
              : null,
        ),
        child: row,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GlassSurface(
        palette: p,
        baseColor: p.composerBg,
        surfaceStyle: config.glassSurfaceStyle,
        outlineStyle: config.glassOutlineStyle,
        borderRadius: BorderRadius.circular(18),
        padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
        child: row,
      ),
    );
  }
}

class _GlassActionCircle extends StatefulWidget {
  const _GlassActionCircle({
    super.key,
    required this.palette,
    required this.config,
    required this.icon,
    required this.tooltip,
    required this.accentTinted,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTapUp,
    this.skipBackdropBlur = false,
    this.surfaceStyleOverride,
    this.outlineStyleOverride,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String icon;
  final String tooltip;
  final bool accentTinted;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final GestureTapUpCallback? onSecondaryTapUp;
  final bool skipBackdropBlur;
  final GlassSurfaceStyle? surfaceStyleOverride;
  final GlassOutlineStyle? outlineStyleOverride;

  @override
  State<_GlassActionCircle> createState() => _GlassActionCircleState();
}

class _GlassActionCircleState extends State<_GlassActionCircle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final baseBg = widget.accentTinted
        ? Color.lerp(p.composerBg, p.accent, _hovered ? 0.30 : 0.22)!
        : (_hovered
            ? Color.lerp(p.composerBg, p.textPrimary, 0.08)!
            : p.composerBg);
    final iconColor = widget.accentTinted
        ? p.accent
        : (_hovered
            ? p.textPrimary
            : Color.lerp(p.textPrimary, p.textSecondary, 0.32)!);

    return Tooltip(
      message: widget.tooltip,
      child: ExteraSpringTap(
        pressScale: 0.92,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.06 : 1.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 140),
          ),
          curve: ExteraSprings.snappy,
          child: GlassSurface(
            palette: p,
            baseColor: baseBg,
            surfaceStyle:
                widget.surfaceStyleOverride ?? widget.config.glassSurfaceStyle,
            outlineStyle:
                widget.outlineStyleOverride ?? widget.config.glassOutlineStyle,
            borderRadius: BorderRadius.circular(22),
            width: 44,
            height: 44,
            skipBackdropBlur: widget.skipBackdropBlur,
            child: Center(
              child: SolarIcon(
                widget.icon,
                size: 20,
                color: iconColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerIconButton extends StatefulWidget {
  const _ComposerIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.palette,
    required this.height,
    this.active = false,
    this.iconSize = 21,
    this.onTap,
    this.onSecondaryTapUp,
  });

  final String icon;
  final String tooltip;
  final ExteraPalette palette;
  final double height;
  final bool active;
  final double iconSize;
  final VoidCallback? onTap;
  final GestureTapUpCallback? onSecondaryTapUp;

  @override
  State<_ComposerIconButton> createState() => _ComposerIconButtonState();
}

class _ComposerIconButtonState extends State<_ComposerIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bgColor = widget.active
        ? p.accentSoft
        : (_hovered ? p.hoverRow : Colors.transparent);
    final iconColor = widget.active
        ? p.accent
        : (_hovered
            ? p.textPrimary
            : Color.lerp(p.textPrimary, p.textSecondary, 0.32)!);

    final tapChild = ExteraSpringTap(
      pressScale: 0.90,
      onTap: widget.onTap,
      onSecondaryTapUp: widget.onSecondaryTapUp,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: SizedBox(
        width: 38,
        height: widget.height,
        child: Center(
          child: AnimatedContainer(
            duration: ExteraMotion.duration(
              context,
              const Duration(milliseconds: 130),
            ),
            curve: Curves.easeOutCubic,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: widget.iconSize,
              color: iconColor,
            ),
          ),
        ),
      ),
    );

    if (widget.active || widget.tooltip.isEmpty) {
      return tapChild;
    }
    return Tooltip(
      message: widget.tooltip,
      child: tapChild,
    );
  }
}

class _ClassicSendButton extends StatefulWidget {
  const _ClassicSendButton({
    super.key,
    required this.palette,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTapUp,
    this.icon = 'send',
    this.tooltip = 'Send',
  });

  final ExteraPalette palette;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final GestureTapUpCallback? onSecondaryTapUp;
  final String icon;
  final String tooltip;

  @override
  State<_ClassicSendButton> createState() => _ClassicSendButtonState();
}

class _ClassicSendButtonState extends State<_ClassicSendButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final enabled = widget.onTap != null;
    return Tooltip(
      message: widget.tooltip,
      child: ExteraSpringTap(
        enabled: enabled,
        pressScale: 0.90,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        onHoverChanged: enabled
            ? (hovered) => setState(() => _hovered = hovered)
            : null,
        child: AnimatedContainer(
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 130),
          ),
          curve: Curves.easeOutCubic,
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: enabled && _hovered ? p.accentSoft : Colors.transparent,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: SolarIcon(
            widget.icon,
            size: 20,
            color: enabled ? p.accent : p.textMuted.withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }
}

class _FloatingMicCircle extends StatefulWidget {
  const _FloatingMicCircle({
    super.key,
    required this.palette,
    required this.bgColor,
    this.border,
    this.icon = 'mic',
    this.tooltip = 'Record voice message',
  });

  final ExteraPalette palette;
  final Color bgColor;
  final Border? border;
  final String icon;
  final String tooltip;

  @override
  State<_FloatingMicCircle> createState() => _FloatingMicCircleState();
}

class _FloatingMicCircleState extends State<_FloatingMicCircle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: widget.tooltip,
      child: ExteraSpringTap(
        pressScale: 0.92,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.04 : 1.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 140),
          ),
          curve: ExteraSprings.snappy,
          child: ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: AnimatedContainer(
                duration: ExteraMotion.duration(
                  context,
                  const Duration(milliseconds: 140),
                ),
                curve: Curves.easeOutCubic,
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _hovered
                      ? Color.lerp(widget.bgColor, p.textPrimary, 0.08)!
                      : widget.bgColor,
                  shape: BoxShape.circle,
                  border: widget.border,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  widget.icon,
                  size: 20,
                  color: _hovered
                      ? p.textPrimary
                      : Color.lerp(p.textPrimary, p.textSecondary, 0.32)!,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingSendCircle extends StatefulWidget {
  const _FloatingSendCircle({
    super.key,
    required this.accentColor,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTapUp,
    this.icon = 'send',
    this.tooltip = 'Send',
  });

  final Color accentColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final GestureTapUpCallback? onSecondaryTapUp;
  final String icon;
  final String tooltip;

  @override
  State<_FloatingSendCircle> createState() => _FloatingSendCircleState();
}

class _FloatingSendCircleState extends State<_FloatingSendCircle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final bg = enabled
        ? (_hovered
            ? Color.lerp(widget.accentColor, Colors.white, 0.12)!
            : widget.accentColor)
        : widget.accentColor.withValues(alpha: 0.42);
    return Tooltip(
      message: widget.tooltip,
      child: ExteraSpringTap(
        enabled: enabled,
        pressScale: 0.92,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        onHoverChanged: enabled
            ? (hovered) => setState(() => _hovered = hovered)
            : null,
        child: AnimatedScale(
          scale: enabled && _hovered ? 1.06 : 1.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 140),
          ),
          curve: ExteraSprings.snappy,
          child: AnimatedContainer(
            duration: ExteraMotion.duration(
              context,
              const Duration(milliseconds: 140),
            ),
            curve: Curves.easeOutCubic,
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 19,
              color: Colors.white.withValues(alpha: enabled ? 1.0 : 0.65),
            ),
          ),
        ),
      ),
    );
  }
}

class _PendingAttachmentsStrip extends StatelessWidget {
  const _PendingAttachmentsStrip({
    required this.palette,
    required this.config,
    required this.paths,
    required this.floating,
    this.hasTopDivider = false,
    this.skipBackdropBlur = false,
    this.onRemoveAt,
    this.onClearAll,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final List<String> paths;
  final bool floating;
  final bool hasTopDivider;
  final bool skipBackdropBlur;
  final ValueChanged<int>? onRemoveAt;
  final VoidCallback? onClearAll;

  static bool _isImage(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp');
  }

  static String _basename(String path) {
    final idx = path.lastIndexOf('/');
    return idx >= 0 && idx + 1 < path.length ? path.substring(idx + 1) : path;
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final rowContent = Row(
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: <Widget>[
                for (var i = 0; i < paths.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 8),
                  _PendingAttachmentTile(
                    palette: p,
                    path: paths[i],
                    isImage: _isImage(paths[i]),
                    filename: _basename(paths[i]),
                    fontFamily: fontFamily,
                    onRemove: onRemoveAt == null ? null : () => onRemoveAt!(i),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (paths.length > 1 && onClearAll != null) ...<Widget>[
          const SizedBox(width: 6),
          _BannerCloseButton(
            palette: p,
            tooltip: 'Clear attachments',
            onTap: onClearAll,
          ),
        ],
      ],
    );

    if (!floating) {
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
        decoration: BoxDecoration(
          color: p.composerBg,
          border: hasTopDivider
              ? Border(top: BorderSide(color: p.divider, width: 1.0))
              : null,
        ),
        child: rowContent,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GlassSurface(
        palette: p,
        baseColor: p.composerBg,
        surfaceStyle: config.glassSurfaceStyle,
        outlineStyle: config.glassOutlineStyle,
        borderRadius: BorderRadius.circular(18),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        skipBackdropBlur: skipBackdropBlur,
        child: rowContent,
      ),
    );
  }
}

class _PendingAttachmentTile extends StatelessWidget {
  const _PendingAttachmentTile({
    required this.palette,
    required this.path,
    required this.isImage,
    required this.filename,
    required this.fontFamily,
    this.onRemove,
  });

  final ExteraPalette palette;
  final String path;
  final bool isImage;
  final String filename;
  final String? fontFamily;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final file = File(path);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Container(
          height: 52,
          constraints: BoxConstraints(
            minWidth: isImage ? 52 : 112,
            maxWidth: isImage ? 52 : 188,
          ),
          decoration: BoxDecoration(
            color: p.searchBg.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: isImage && file.existsSync()
              ? Image.file(
                  file,
                  fit: BoxFit.cover,
                  width: 52,
                  height: 52,
                  errorBuilder: (_, __, ___) => Center(
                    child: SolarIcon('photo', size: 20, color: p.accent),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon('file', size: 18, color: p.accent),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          filename,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 12.5,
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
        if (onRemove != null)
          Positioned(
            top: -5,
            right: -5,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: p.elevatedBg,
                    shape: BoxShape.circle,
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon('close', size: 13, color: p.iconPrimary),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _FormattingToolbar extends StatelessWidget {
  const _FormattingToolbar({
    required this.palette,
    required this.config,
    required this.floating,
    this.skipBackdropBlur = false,
    required this.onBold,
    required this.onItalic,
    required this.onUnderline,
    required this.onStrike,
    required this.onMono,
    required this.onCodeBlock,
    required this.onSpoiler,
    required this.onQuote,
    required this.onCollapsedQuote,
    required this.onLink,
    required this.onClearFormat,
    required this.onClose,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final bool floating;
  final bool skipBackdropBlur;
  final VoidCallback onBold;
  final VoidCallback onItalic;
  final VoidCallback onUnderline;
  final VoidCallback onStrike;
  final VoidCallback onMono;
  final VoidCallback onCodeBlock;
  final VoidCallback onSpoiler;
  final VoidCallback onQuote;
  final VoidCallback onCollapsedQuote;
  final VoidCallback onLink;
  final VoidCallback onClearFormat;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final row = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Bold (**text**) · Ctrl+B',
            label: 'B',
            fontWeight: FontWeight.w800,
            onTap: onBold,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Italic (__text__) · Ctrl+I',
            label: 'I',
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w600,
            onTap: onItalic,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Underline (<u>text</u>) · Ctrl+U',
            label: 'U',
            fontUnderline: true,
            fontWeight: FontWeight.w600,
            onTap: onUnderline,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Strikethrough (~~text~~) · Ctrl+Shift+X',
            label: 'S',
            fontStrike: true,
            fontWeight: FontWeight.w600,
            onTap: onStrike,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Monospace (`text`) · Ctrl+Shift+M',
            icon: 'code',
            onTap: onMono,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Code block (```) · Ctrl+Shift+C',
            label: '{}',
            fontMono: true,
            fontWeight: FontWeight.w700,
            onTap: onCodeBlock,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Spoiler (||text||) · Ctrl+Shift+P',
            icon: 'eye_off',
            onTap: onSpoiler,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Quote (> text) · Ctrl+Shift+.',
            icon: 'mini_quote',
            onTap: onQuote,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Expandable quote (>** text)',
            icon: 'mini_quote',
            subIcon: 'arrow_down',
            onTap: onCollapsedQuote,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Create link ([text](url)) · Ctrl+K',
            icon: 'link',
            onTap: onLink,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Clear formatting · Ctrl+Shift+N',
            icon: 'clear',
            onTap: onClearFormat,
          ),
          Container(
            width: 1,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            color: p.divider.withValues(alpha: p.isDark ? 0.45 : 0.75),
          ),
          _BannerCloseButton(
            palette: p,
            tooltip: 'Hide formatting',
            onTap: onClose,
          ),
        ],
      ),
    );

    if (!floating) {
      return Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: p.composerBg,
          border: config.dividerStyle == DividerStyle.line
              ? Border(top: BorderSide(color: p.divider, width: 1.0))
              : null,
        ),
        alignment: Alignment.centerLeft,
        child: row,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: GlassSurface(
          palette: p,
          baseColor: p.composerBg,
          surfaceStyle: config.glassSurfaceStyle,
          outlineStyle: config.glassOutlineStyle,
          borderRadius: BorderRadius.circular(18),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          skipBackdropBlur: skipBackdropBlur,
          child: row,
        ),
      ),
    );
  }
}

class _FormatChip extends StatefulWidget {
  const _FormatChip({
    required this.palette,
    required this.fontFamily,
    required this.tooltip,
    required this.onTap,
    this.label,
    this.icon,
    this.subIcon,
    this.fontWeight = FontWeight.w600,
    this.fontStyle = FontStyle.normal,
    this.fontUnderline = false,
    this.fontStrike = false,
    this.fontMono = false,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String tooltip;
  final VoidCallback onTap;
  final String? label;
  final String? icon;
  final String? subIcon;
  final FontWeight fontWeight;
  final FontStyle fontStyle;
  final bool fontUnderline;
  final bool fontStrike;
  final bool fontMono;

  @override
  State<_FormatChip> createState() => _FormatChipState();
}

class _FormatChipState extends State<_FormatChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fgColor = _hovered ? p.accent : p.textPrimary;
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
            duration: const Duration(milliseconds: 110),
            width: 30,
            height: 28,
            decoration: BoxDecoration(
              color: _hovered ? p.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: widget.icon != null
                ? (widget.subIcon != null
                    ? SizedBox(
                        width: 20,
                        height: 18,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: <Widget>[
                            Positioned(
                              left: 1,
                              top: 1,
                              child: SolarIcon(
                                widget.icon!,
                                size: 13,
                                color: fgColor,
                              ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: SolarIcon(
                                widget.subIcon!,
                                size: 10,
                                color: fgColor,
                              ),
                            ),
                          ],
                        ),
                      )
                    : SolarIcon(
                        widget.icon!,
                        size: 16,
                        color: fgColor,
                      ))
                : Text(
                    widget.label ?? '',
                    style: TextStyle(
                      color: fgColor,
                      fontSize: widget.fontMono ? 11.5 : 13.5,
                      fontWeight: widget.fontWeight,
                      fontStyle: widget.fontStyle,
                      decoration: widget.fontStrike
                          ? TextDecoration.lineThrough
                          : (widget.fontUnderline
                              ? TextDecoration.underline
                              : TextDecoration.none),
                      fontFamily: widget.fontMono
                          ? ExteraTypography.monoFamily
                          : widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _VoiceRecordingBar extends StatefulWidget {
  const _VoiceRecordingBar({
    required this.palette,
    required this.config,
    required this.voiceRecord,
    required this.floating,
    this.floatingBorder,
    required this.locked,
    required this.dragOffset,
    required this.onCancel,
    required this.onSend,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final VoiceRecordState voiceRecord;
  final bool floating;
  final Border? floatingBorder;
  final bool locked;
  final Offset dragOffset;
  final VoidCallback onCancel;
  final VoidCallback onSend;

  @override
  State<_VoiceRecordingBar> createState() => _VoiceRecordingBarState();
}

class _VoiceRecordingBarState extends State<_VoiceRecordingBar> {
  final List<double> _levels = List<double>.filled(24, 0.12);

  @override
  void didUpdateWidget(covariant _VoiceRecordingBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.voiceRecord.durationMs != oldWidget.voiceRecord.durationMs ||
        widget.voiceRecord.level != oldWidget.voiceRecord.level) {
      _levels.removeAt(0);
      _levels.add(widget.voiceRecord.level.clamp(0.08, 1.0));
    }
  }

  String _formatElapsed(int ms) {
    final sec = (ms ~/ 1000).clamp(0, 36000);
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final slideCancel01 = (-widget.dragOffset.dx / 70.0).clamp(0.0, 1.0);
    final lock01 = (-widget.dragOffset.dy / 44.0).clamp(0.0, 1.0);

    final inner = Transform.translate(
      offset: widget.locked
          ? Offset.zero
          : Offset(widget.dragOffset.dx * 0.45, 0),
      child: Container(
        height: ExteraTokens.floatingComposerHeight,
        decoration: widget.floating
            ? BoxDecoration(
                color: p.composerBg.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(24),
                border: widget.floatingBorder,
              )
            : BoxDecoration(
                color: p.composerBg,
                border: Border(top: BorderSide(color: p.divider, width: 1.0)),
              ),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: <Widget>[
            Container(
              width: 9,
              height: 9,
              decoration: const BoxDecoration(
                color: Color(0xFFE5484D),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 9),
            Text(
              _formatElapsed(widget.voiceRecord.durationMs),
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: widget.locked
                  ? SizedBox(
                      height: 22,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          for (final lvl in _levels)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 90),
                              width: 2.8,
                              height: 4.0 + (lvl * 16.0),
                              decoration: BoxDecoration(
                                color: p.accent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                        ],
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        SolarIcon(
                          'back',
                          size: 13,
                          color: Color.lerp(
                            p.textSecondary,
                            p.danger,
                            slideCancel01,
                          )!,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Slide left to cancel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color.lerp(
                                p.textSecondary,
                                p.danger,
                                slideCancel01,
                              ),
                              fontSize: 12.2,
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
            const SizedBox(width: 10),
            if (widget.locked)
              ExteraSpringTap(
                pressScale: 0.94,
                onTap: widget.onCancel,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon('delete', size: 15, color: p.danger),
                      const SizedBox(width: 4),
                      Text(
                        'Cancel',
                        style: TextStyle(
                          color: p.danger,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final lockIndicator = widget.locked
        ? const SizedBox.shrink()
        : Transform.translate(
            offset: Offset(0, widget.dragOffset.dy * 0.45 - 6),
            child: GlassSurface(
              palette: p,
              baseColor: p.elevatedBg,
              surfaceStyle: widget.config.glassSurfaceStyle,
              outlineStyle: widget.config.glassOutlineStyle,
              borderRadius: BorderRadius.circular(999),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SolarIcon(
                    'privacy',
                    size: 13,
                    color: Color.lerp(p.textSecondary, p.accent, lock01)!,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Slide up to lock',
                    style: TextStyle(
                      color: Color.lerp(p.textSecondary, p.accent, lock01),
                      fontSize: 11.2,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
            ),
          );

    if (!widget.floating) {
      return SelectionContainer.disabled(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            if (!widget.locked)
              Padding(
                padding: const EdgeInsets.only(right: 10, bottom: 4),
                child: lockIndicator,
              ),
            Row(
              children: <Widget>[
                Expanded(child: inner),
                _ClassicSendButton(
                  palette: p,
                  icon: 'send',
                  tooltip: 'Send voice message',
                  onTap: widget.onSend,
                ),
              ],
            ),
          ],
        ),
      );
    }

    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            if (!widget.locked)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: lockIndicator,
              ),
            Row(
              children: <Widget>[
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                      child: inner,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _FloatingSendCircle(
                  accentColor: p.accent,
                  icon: 'send',
                  tooltip: 'Send voice message',
                  onTap: widget.onSend,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

abstract final class _EmojiSuggestionHelper {
  static const Map<String, String> _map = <String, String>{
    'smile': '😊',
    'laugh': '😂',
    'joy': '😂',
    'lol': '🤣',
    'heart': '❤️',
    'love': '😍',
    'fire': '🔥',
    'lit': '🔥',
    'thumbs': '👍',
    'like': '👍',
    'ok': '👌',
    'sad': '😢',
    'cry': '😭',
    'angry': '😡',
    'star': '⭐',
    'party': '🎉',
    'clap': '👏',
    'think': '🤔',
    'eyes': '👀',
    'check': '✅',
    'skull': '💀',
    'cat': '🐱',
    'rocket': '🚀',
    '100': '💯',
    'pray': '🙏',
  };

  static ({int start, int end, String query})? _token(
    String text,
    TextSelection sel,
  ) {
    final pos = sel.isValid ? sel.baseOffset.clamp(0, text.length) : text.length;
    if (pos == 0) {
      return null;
    }
    var i = pos - 1;
    while (i >= 0 && text[i] != ' ' && text[i] != '\n' && text[i] != ':') {
      i--;
    }
    if (i < 0 || text[i] != ':') {
      return null;
    }
    if (i > 0 && text[i - 1] != ' ' && text[i - 1] != '\n') {
      return null;
    }
    final q = text.substring(i + 1, pos).toLowerCase();
    if (q.length < 2) {
      return null;
    }
    return (start: i, end: pos, query: q);
  }

  static List<MapEntry<String, String>> match(String text, TextSelection sel) {
    final tok = _token(text, sel);
    if (tok == null) {
      return const <MapEntry<String, String>>[];
    }
    final out = <MapEntry<String, String>>[];
    for (final e in _map.entries) {
      if (e.key.contains(tok.query)) {
        out.add(e);
        if (out.length >= 8) {
          break;
        }
      }
    }
    return out;
  }

  static void apply(TextEditingController controller, String emoji) {
    final v = controller.value;
    final tok = _token(v.text, v.selection);
    if (tok == null) {
      return;
    }
    final nextText = v.text.replaceRange(tok.start, tok.end, '$emoji ');
    controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: tok.start + emoji.length + 1),
    );
  }
}

class _EmojiSuggestionStrip extends StatelessWidget {
  const _EmojiSuggestionStrip({
    required this.palette,
    required this.config,
    required this.suggestions,
    required this.onPick,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final List<MapEntry<String, String>> suggestions;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: GlassSurface(
        palette: p,
        baseColor: p.composerBg,
        surfaceStyle: config.glassSurfaceStyle,
        outlineStyle: config.glassOutlineStyle,
        borderRadius: BorderRadius.circular(18),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final entry in suggestions)
              Tooltip(
                message: ':${entry.key}',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onPick(entry.value),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      child: AppleEmojiGlyph(
                        emoji: entry.value,
                        size: 20,
                      ),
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

class _ReplyKeyboardPanel extends StatelessWidget {
  const _ReplyKeyboardPanel({
    required this.palette,
    required this.config,
    required this.keyboard,
    required this.floating,
    required this.onPressButton,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final ReplyKeyboardRich keyboard;
  final bool floating;
  final ValueChanged<ReplyKeyboardButtonModel> onPressButton;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final rows = keyboard.rows;
    final panel = GlassSurface(
      palette: p,
      baseColor: p.composerBg,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      borderRadius: BorderRadius.circular(floating ? 18 : 0),
      padding: const EdgeInsets.all(6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 168),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var r = 0; r < rows.length; r++) ...<Widget>[
                if (r > 0) const SizedBox(height: 5),
                Row(
                  children: <Widget>[
                    for (var c = 0; c < rows[r].length; c++) ...<Widget>[
                      if (c > 0) const SizedBox(width: 5),
                      Expanded(
                        child: _ReplyKeyButton(
                          button: rows[r][c],
                          palette: p,
                          fontFamily: fontFamily,
                          onTap: () => onPressButton(rows[r][c]),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!floating) {
      return SelectionContainer.disabled(child: panel);
    }
    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        child: panel,
      ),
    );
  }
}

class _ReplyKeyButton extends StatefulWidget {
  const _ReplyKeyButton({
    required this.button,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final ReplyKeyboardButtonModel button;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_ReplyKeyButton> createState() => _ReplyKeyButtonState();
}

class _ReplyKeyButtonState extends State<_ReplyKeyButton> {
  bool _hovered = false;

  String? _trailingIconFor(String type) {
    switch (type) {
      case 'url':
      case 'webview':
      case 'simple_webview':
        return 'external';
      case 'copy':
        return 'copy';
      case 'request_phone':
        return 'calls';
      case 'request_location':
        return 'info';
      case 'request_poll':
        return 'list_channel';
      case 'switch_inline':
        return 'share';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final trailingIcon = _trailingIconFor(widget.button.type);
    return ExteraSpringTap(
      pressScale: 0.96,
      onTap: widget.onTap,
      onHoverChanged: (h) => setState(() => _hovered = h),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: _hovered ? p.hoverRow : p.searchBg,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: Text(
                widget.button.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            if (trailingIcon != null) ...<Widget>[
              const SizedBox(width: 5),
              SolarIcon(
                trailingIcon,
                size: 12.5,
                color: p.textSecondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AutocompleteToken {
  const _AutocompleteToken({
    required this.start,
    required this.end,
    required this.trigger,
    required this.query,
  });

  final int start;
  final int end;
  final String trigger;
  final String query;

  String get signature => '$start:$trigger:$query';
}

class _AutocompleteItem {
  const _AutocompleteItem({
    required this.insertText,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String insertText;
  final String title;
  final String subtitle;
  final String icon;
}

class _ComposerAutocompleteHelper {
  static _AutocompleteToken? match(String text, TextSelection selection) {
    if (!selection.isValid || !selection.isCollapsed) {
      return null;
    }
    final cursor = selection.baseOffset.clamp(0, text.length);
    if (cursor == 0) {
      return null;
    }
    var tokenStart = cursor;
    while (tokenStart > 0) {
      final ch = text.codeUnitAt(tokenStart - 1);
      if (ch == 0x20 || ch == 0x0A || ch == 0x09) {
        break;
      }
      tokenStart--;
    }
    if (tokenStart >= cursor) {
      return null;
    }
    final token = text.substring(tokenStart, cursor);
    final trigger = token[0];
    if (trigger != '/' && trigger != '@' && trigger != '#') {
      return null;
    }
    if (trigger == '/' && tokenStart != 0) {
      return null;
    }
    return _AutocompleteToken(
      start: tokenStart,
      end: cursor,
      trigger: trigger,
      query: token.substring(1),
    );
  }
}

class _ComposerAutocompleteOverlay extends StatelessWidget {
  const _ComposerAutocompleteOverlay({
    required this.palette,
    required this.config,
    required this.items,
    required this.selectedIndex,
    required this.onPick,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final List<_AutocompleteItem> items;
  final int selectedIndex;
  final ValueChanged<_AutocompleteItem> onPick;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380, maxHeight: 240),
            child: GlassSurface(
              palette: p,
              baseColor: p.elevatedBg,
              surfaceStyle: config.glassSurfaceStyle,
              outlineStyle: config.glassOutlineStyle,
              borderRadius: BorderRadius.circular(18),
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (var i = 0; i < items.length; i++)
                      _AutocompleteRow(
                        palette: p,
                        fontFamily: fontFamily,
                        item: items[i],
                        selected: i == selectedIndex,
                        onTap: () => onPick(items[i]),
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

class _AutocompleteRow extends StatefulWidget {
  const _AutocompleteRow({
    required this.palette,
    required this.fontFamily,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final _AutocompleteItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AutocompleteRow> createState() => _AutocompleteRowState();
}

class _AutocompleteRowState extends State<_AutocompleteRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final highlight = widget.selected || _hovered;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: highlight ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              SolarIcon(
                widget.item.icon,
                size: 16,
                color: highlight ? p.accent : p.iconSecondary,
              ),
              const SizedBox(width: 9),
              Text(
                widget.item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (widget.item.subtitle.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.item.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.2,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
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

class _ComposerContextMenuItem {
  const _ComposerContextMenuItem({
    this.icon,
    this.subIcon,
    this.glyph,
    this.glyphWeight = FontWeight.w600,
    this.glyphItalic = false,
    this.glyphUnderline = false,
    this.glyphStrike = false,
    this.glyphMono = false,
    required this.label,
    this.shortcut = '',
    required this.onTap,
  });

  final String? icon;
  final String? subIcon;
  final String? glyph;
  final FontWeight glyphWeight;
  final bool glyphItalic;
  final bool glyphUnderline;
  final bool glyphStrike;
  final bool glyphMono;
  final String label;
  final String shortcut;
  final VoidCallback onTap;
}

class _ComposerMenuRow extends StatefulWidget {
  const _ComposerMenuRow({
    required this.palette,
    required this.fontFamily,
    required this.item,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final _ComposerContextMenuItem item;

  @override
  State<_ComposerMenuRow> createState() => _ComposerMenuRowState();
}

class _ComposerMenuRowState extends State<_ComposerMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: item.onTap,
        child: Container(
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 18,
                height: 18,
                child: Center(
                  child: item.icon != null
                      ? (item.subIcon != null
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: <Widget>[
                                  Positioned(
                                    left: 0,
                                    top: 1,
                                    child: SolarIcon(
                                      item.icon!,
                                      size: 13,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: SolarIcon(
                                      item.subIcon!,
                                      size: 9.5,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : SolarIcon(item.icon!, size: 17, color: p.textPrimary))
                      : Text(
                          item.glyph ?? '',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: item.glyphMono ? 11.5 : 13.5,
                            fontWeight: item.glyphWeight,
                            fontStyle: item.glyphItalic
                                ? FontStyle.italic
                                : FontStyle.normal,
                            decoration: item.glyphStrike
                                ? TextDecoration.lineThrough
                                : (item.glyphUnderline
                                    ? TextDecoration.underline
                                    : TextDecoration.none),
                            fontFamily: item.glyphMono
                                ? ExteraTypography.monoFamily
                                : widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    decoration: TextDecoration.none,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              if (item.shortcut.isNotEmpty) ...<Widget>[
                const SizedBox(width: 6),
                Text(
                  item.shortcut,
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 11.0,
                    decoration: TextDecoration.none,
                    fontFamily: widget.fontFamily,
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

class _ToolbarLifecycleHost extends StatefulWidget {
  const _ToolbarLifecycleHost({
    required this.onMount,
    required this.onUnmount,
    required this.child,
  });

  final VoidCallback onMount;
  final VoidCallback onUnmount;
  final Widget child;

  @override
  State<_ToolbarLifecycleHost> createState() => _ToolbarLifecycleHostState();
}

class _ToolbarLifecycleHostState extends State<_ToolbarLifecycleHost> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onUnmount();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ComposerStatusStrip extends StatelessWidget {
  const _ComposerStatusStrip({
    required this.palette,
    required this.config,
    required this.slowmodeLabel,
    required this.disableWebPreview,
    this.onClearWebPreview,
    required this.invertMedia,
    this.onClearInvertMedia,
    this.selectedEffect,
    this.onClearEffect,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String slowmodeLabel;
  final bool disableWebPreview;
  final VoidCallback? onClearWebPreview;
  final bool invertMedia;
  final VoidCallback? onClearInvertMedia;
  final MessageEffectItem? selectedEffect;
  final VoidCallback? onClearEffect;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          if (slowmodeLabel.isNotEmpty)
            GlassSurface(
              palette: p,
              baseColor: p.elevatedBg,
              surfaceStyle: surfaceStyle,
              outlineStyle: outlineStyle,
              borderRadius: BorderRadius.circular(999),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SolarIcon('history', size: 12.5, color: p.danger),
                  const SizedBox(width: 5),
                  Text(
                    slowmodeLabel,
                    style: TextStyle(
                      color: p.danger,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
            ),
          if (selectedEffect != null)
            ExteraSpringTap(
              pressScale: 0.94,
              onTap: onClearEffect,
              child: GlassSurface(
                palette: p,
                baseColor: p.elevatedBg,
                surfaceStyle: surfaceStyle,
                outlineStyle: outlineStyle,
                borderRadius: BorderRadius.circular(999),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (selectedEffect!.emoticon.isNotEmpty)
                      AppleEmojiGlyph(
                        emoji: selectedEffect!.emoticon,
                        size: 14,
                      )
                    else
                      SolarIcon('star', size: 13, color: p.accent),
                    const SizedBox(width: 5),
                    Text(
                      'Message effect',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (onClearEffect != null) ...<Widget>[
                      const SizedBox(width: 5),
                      SolarIcon('close', size: 11, color: p.textSecondary),
                    ],
                  ],
                ),
              ),
            ),
          if (disableWebPreview)
            _StatusModifierChip(
              palette: p,
              surfaceStyle: surfaceStyle,
              outlineStyle: outlineStyle,
              fontFamily: fontFamily,
              icon: 'link',
              label: 'No link preview',
              onClear: onClearWebPreview,
            ),
          if (invertMedia)
            _StatusModifierChip(
              palette: p,
              surfaceStyle: surfaceStyle,
              outlineStyle: outlineStyle,
              fontFamily: fontFamily,
              icon: 'photo',
              label: 'Media above text',
              onClear: onClearInvertMedia,
            ),
        ],
      ),
    );
  }
}

class _StatusModifierChip extends StatelessWidget {
  const _StatusModifierChip({
    required this.palette,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.fontFamily,
    required this.icon,
    required this.label,
    this.onClear,
  });

  final ExteraPalette palette;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final String? fontFamily;
  final String icon;
  final String label;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return MouseRegion(
      cursor: onClear != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onClear,
        child: GlassSurface(
          palette: p,
          baseColor: p.elevatedBg,
          surfaceStyle: surfaceStyle,
          outlineStyle: outlineStyle,
          borderRadius: BorderRadius.circular(999),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(icon, size: 12.5, color: p.accent),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (onClear != null) ...<Widget>[
                const SizedBox(width: 5),
                SolarIcon('close', size: 11, color: p.textSecondary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineBotPopup extends StatelessWidget {
  const _InlineBotPopup({
    super.key,
    required this.palette,
    required this.config,
    required this.store,
    required this.state,
    required this.onPick,
    this.onLoadMore,
    required this.onClose,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final InlineBotResultsState state;
  final ValueChanged<InlineBotResultItem> onPick;
  final VoidCallback? onLoadMore;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: GlassSurface(
          palette: p,
          baseColor: p.elevatedBg,
          surfaceStyle: surfaceStyle,
          outlineStyle: outlineStyle,
          borderRadius: BorderRadius.circular(18),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          shadows: <BoxShadow>[
            BoxShadow(
              color: p.isDark
                  ? const Color(0x42000000)
                  : const Color(0x1E000000),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  SolarIcon('bot', size: 15, color: p.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      state.botUsername.isNotEmpty
                          ? '@${state.botUsername}'
                          : 'Inline Bot',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  if (state.loading) ...<Widget>[
                    ExteraM3Loader(
                      color: p.accent,
                      size: 14,
                      enabled: config.newLoadingStyle,
                    ),
                    const SizedBox(width: 8),
                  ],
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onClose,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: SolarIcon(
                          'close',
                          size: 14,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (state.switchPmText.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (state.botId != 0) {
                      store.openChat(state.botId);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      state.switchPmText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              if (state.results.isEmpty && !state.loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No results',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontFamily: fontFamily,
                    ),
                  ),
                )
              else if (state.isGallery)
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      childAspectRatio: 1.0,
                    ),
                    itemCount: state.results.length,
                    itemBuilder: (context, idx) {
                      final item = state.results[idx];
                      return _InlineGalleryTile(
                        palette: p,
                        store: store,
                        item: item,
                        fontFamily: fontFamily,
                        onTap: () => onPick(item),
                      );
                    },
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: state.results.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (context, idx) {
                      final item = state.results[idx];
                      return _InlineListRow(
                        palette: p,
                        store: store,
                        item: item,
                        fontFamily: fontFamily,
                        onTap: () => onPick(item),
                      );
                    },
                  ),
                ),
              if (onLoadMore != null && !state.loading) ...<Widget>[
                const SizedBox(height: 6),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onLoadMore,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(
                        color: p.searchBg.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Load more',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ),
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

class _InlineGalleryTile extends StatefulWidget {
  const _InlineGalleryTile({
    required this.palette,
    required this.store,
    required this.item,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatStore store;
  final InlineBotResultItem item;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_InlineGalleryTile> createState() => _InlineGalleryTileState();
}

class _InlineGalleryTileState extends State<_InlineGalleryTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              color: p.searchBg.withValues(alpha: 0.7),
              border: Border.all(
                color: _hovered ? p.accent : Colors.transparent,
                width: 1.5,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: item.docId != 0
                ? ValueListenableBuilder<int>(
                    valueListenable:
                        widget.store.docThumbByIdNotifier(item.docId),
                    builder: (context, _, __) {
                      final bytes = widget.store.docThumbById(item.docId);
                      if (bytes != null) {
                        return Image.memory(
                          bytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        );
                      }
                      return Center(
                        child: SolarIcon(
                          item.type == 'gif' ? 'gif' : 'photo',
                          size: 20,
                          color: p.textSecondary,
                        ),
                      );
                    },
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        item.title.isNotEmpty ? item.title : item.type,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 11,
                          fontFamily: widget.fontFamily,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _InlineListRow extends StatefulWidget {
  const _InlineListRow({
    required this.palette,
    required this.store,
    required this.item,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatStore store;
  final InlineBotResultItem item;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_InlineListRow> createState() => _InlineListRowState();
}

class _InlineListRowState extends State<_InlineListRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final title = item.title.isNotEmpty
        ? item.title
        : (item.sendText.isNotEmpty ? item.sendText : item.type);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              if (item.docId != 0) ...<Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: ValueListenableBuilder<int>(
                      valueListenable:
                          widget.store.docThumbByIdNotifier(item.docId),
                      builder: (context, _, __) {
                        final bytes = widget.store.docThumbById(item.docId);
                        if (bytes != null) {
                          return Image.memory(
                            bytes,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          );
                        }
                        return ColoredBox(
                          color: p.accentSoft,
                          child: Center(
                            child: SolarIcon(
                              'photo',
                              size: 16,
                              color: p.accent,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (item.description.isNotEmpty)
                      Text(
                        item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.8,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttachMenuRow extends StatefulWidget {
  const _AttachMenuRow({
    required this.icon,
    required this.label,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final String icon;
  final String label;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_AttachMenuRow> createState() => _AttachMenuRowState();
}

class _AttachMenuRowState extends State<_AttachMenuRow> {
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
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              SolarIcon(
                widget.icon,
                size: 18,
                color: _hovered ? p.accent : p.iconSecondary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.3,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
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

class _SendAsPeerRow extends StatefulWidget {
  const _SendAsPeerRow({
    required this.item,
    required this.isChosen,
    required this.palette,
    required this.store,
    required this.fontFamily,
    required this.onTap,
  });

  final SendAsPeerItem item;
  final bool isChosen;
  final ExteraPalette palette;
  final ChatStore store;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_SendAsPeerRow> createState() => _SendAsPeerRowState();
}

class _SendAsPeerRowState extends State<_SendAsPeerRow> {
  bool _hovered = false;

  static String _initials(String title) {
    final parts = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .toList();
    if (parts.isEmpty) {
      return '?';
    }
    return parts.map((p) => p[0].toUpperCase()).join();
  }

  static String _formatSubscribers(int count) {
    if (count == 1) {
      return '1 subscriber';
    }
    if (count >= 1000000) {
      final m = count / 1000000.0;
      final str = m >= 10 ? m.toStringAsFixed(0) : m.toStringAsFixed(1);
      return '${str.endsWith('.0') ? str.substring(0, str.length - 2) : str}M subscribers';
    }
    if (count >= 1000) {
      final k = count / 1000.0;
      final str = k >= 10 ? k.toStringAsFixed(0) : k.toStringAsFixed(1);
      return '${str.endsWith('.0') ? str.substring(0, str.length - 2) : str}K subscribers';
    }
    return '$count subscribers';
  }

  String _resolveSubtitle(SendAsPeerItem item) {
    final selfId = widget.store.session.selfId;
    if (selfId != 0 && item.peerId == selfId) {
      return 'Personal account';
    }
    final members = widget.store.profileFor(item.peerId)?.membersCount ?? 0;
    if (members > 0) {
      return _formatSubscribers(members);
    }
    final raw = item.subtitle.trim();
    final lower = raw.toLowerCase();
    if (lower.contains('subscriber') || lower.contains('member')) {
      return raw;
    }
    if (raw.isEmpty || raw.startsWith('@')) {
      return 'Channel';
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final title = item.title.trim().isNotEmpty ? item.title.trim() : 'Account';
    final subtitle = _resolveSubtitle(item);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          color: _hovered ? p.hoverRow : Colors.transparent,
          child: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: widget.isChosen
                      ? Border.all(color: p.accent, width: 1.8)
                      : Border.all(color: Colors.transparent, width: 1.8),
                ),
                child: PeerAvatar(
                  size: 36,
                  colorIndex: item.peerId,
                  initials: _initials(title),
                  avatarCorners: 28.0,
                  store: widget.store,
                  peerId: item.peerId,
                  hasAvatar: item.peerId != 0,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          title,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w500,
                            height: 1.18,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1.5),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.8,
                          height: 1.15,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (item.isPremiumRequired) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: SolarIcon(
                      'premium',
                      size: 12,
                      color: p.accent,
                    ),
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

class _InlineCurrencyEvalBanner extends StatefulWidget {
  const _InlineCurrencyEvalBanner({
    required this.palette,
    required this.config,
    required this.result,
    required this.floating,
    required this.onApply,
    required this.onDismiss,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final InlineEvalResult result;
  final bool floating;
  final VoidCallback onApply;
  final VoidCallback onDismiss;

  @override
  State<_InlineCurrencyEvalBanner> createState() =>
      _InlineCurrencyEvalBannerState();
}

class _InlineCurrencyEvalBannerState extends State<_InlineCurrencyEvalBanner> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final surfaceStyle = cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : cfg.glassSurfaceStyle;
    final outlineStyle = cfg.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : cfg.glassOutlineStyle;

    final pill = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onApply,
        child: GlassSurface(
          palette: p,
          baseColor: _hovered
              ? Color.lerp(p.elevatedBg, p.accent, 0.12)!
              : p.elevatedBg,
          surfaceStyle: surfaceStyle,
          outlineStyle: outlineStyle,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.fromLTRB(11, 6, 8, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('filter_money', size: 15, color: p.accent),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  '= ${widget.result.formattedResult}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w600,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Space / Click to insert',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 11.4,
                  fontWeight: FontWeight.w500,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onDismiss,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: SolarIcon('close', size: 13, color: p.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return SelectionContainer.disabled(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          widget.floating ? 14 : 10,
          0,
          widget.floating ? 14 : 10,
          6,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: pill,
        ),
      ),
    );
  }
}
