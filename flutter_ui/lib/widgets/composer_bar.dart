import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../services/currency_converter_service.dart';
import '../services/inline_results_service.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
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

part 'composer_parts/composer_send_and_slowmode.dart';
part 'composer_parts/composer_spellcheck_inline.dart';
part 'composer_parts/composer_formatting_autocomplete.dart';
part 'composer_parts/composer_popups.dart';
part 'composer_parts/composer_attach_dialogs.dart';
part 'composer_parts/composer_controls_and_voice.dart';
part 'composer_parts/composer_layouts.dart';
part 'composer_parts/composer_text_field.dart';
part 'composer_parts/composer_banners.dart';
part 'composer_parts/composer_action_buttons.dart';
part 'composer_parts/composer_attachments_and_formatting.dart';
part 'composer_parts/composer_voice_and_emoji.dart';
part 'composer_parts/composer_autocomplete_and_menus.dart';
part 'composer_parts/composer_inline_popups.dart';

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
  static final RegExp _kSpellWordChar = RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿА-Яа-яЁё'-]");

  bool _formattingBarOpen = false;
  bool _replyKeyboardExpanded = true;
  int _lastReplyKbPeerId = 0;
  int _lastFocusedPeerId = 0;
  int _lastFocusedTopicRootId = 0;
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
  List<InlineCalcResult> _inlineCalcResults = const <InlineCalcResult>[];
  String _dismissedInlineCalcText = '';

  MessageEffectItem? _selectedEffect;

  int? _micPointerId;
  Offset _micOrigin = Offset.zero;
  Timer? _micHoldTimer;
  bool _micHoldStarted = false;
  bool _voiceLocked = false;
  Offset _voiceDragOffset = Offset.zero;

  void _setState(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChangedForInline);
    CurrencyConverterService.instance.addListener(_onCurrencyRatesUpdated);
    widget.store?.spellcheckSuggestionsNotifier
        .addListener(_onSpellcheckSuggestions);
    _syncSlowmodeFromPeerInfo(force: true);
    _maybeLoadSendAsPeers();
    _lastFocusedPeerId =
        widget.peerInfo?.peerId ?? widget.store?.activePeerId ?? 0;
    _lastReplyKbPeerId = _lastFocusedPeerId;
    _lastFocusedTopicRootId = widget.store?.activeTopicRootId ?? 0;
    _scheduleComposerFocus();
  }

  void _scheduleComposerFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !widget.focusNode.canRequestFocus ||
          widget.store?.infoPanelOpen == true) {
        return;
      }
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) {
        return;
      }
      widget.focusNode.requestFocus();
    });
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
    final nextTopicRootId = widget.store?.activeTopicRootId ?? 0;
    if (nextPeerId != _lastFocusedPeerId ||
        nextTopicRootId != _lastFocusedTopicRootId) {
      _lastFocusedPeerId = nextPeerId;
      _lastFocusedTopicRootId = nextTopicRootId;
      _scheduleComposerFocus();
    }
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
      _micHoldTimer?.cancel();
      _micPointerId = null;
      _micHoldStarted = false;
      _voiceLocked = false;
      _voiceDragOffset = Offset.zero;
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
    if (oldWidget.config.inlineResults != widget.config.inlineResults) {
      _evaluateInlineCalc(
        hasTrailingEval: _inlineCurrencyResult != null,
        notify: false,
      );
    }
    _syncSlowmodeFromPeerInfo(
      force: nextPeerId != _lastSyncedSlowmodePeerId ||
          oldWidget.peerInfo?.slowmodeSecondsLeft !=
              widget.peerInfo?.slowmodeSecondsLeft,
    );
    _maybeLoadSendAsPeers();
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

  static String _formatSlowmode(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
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
        final calcResults = _inlineCalcResults;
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
            : (config.inlineResults && calcResults.isNotEmpty
                ? _InlineCalcResultBanner(
                    palette: p,
                    config: config,
                    results: calcResults,
                    floating: config.composerStyle != ComposerStyle.classic,
                    onApply: _applyInlineCalcResult,
                    onDismiss: () {
                      setState(() {
                        _dismissedInlineCalcText = widget.controller.text;
                        _inlineCalcResults = const <InlineCalcResult>[];
                      });
                    },
                  )
                : null);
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
