part of '../composer_bar.dart';

extension _ComposerBarSpellcheckInline on _ComposerBarState {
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
        _setState(() {
          _spellcheckMisspelled = false;
          _spellcheckSuggestions = const <String>[];
        });
      }
      return;
    }
    _setState(() {
      _spellcheckMisspelled = true;
      _spellcheckSuggestions = suggestions;
    });
  }

  void _scheduleSpellcheck() {
    final store = widget.store;
    if (store == null || !store.coreSettings.spellcheckerEnabled) {
      if (_spellcheckMisspelled || _spellcheckSuggestions.isNotEmpty) {
        _setState(() {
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
        _setState(() {
          _spellcheckMisspelled = false;
          _spellcheckSuggestions = const <String>[];
        });
      }
      return;
    }

    var probe = cursor - 1;
    // If user just typed whitespace/punctuation, inspect the finished word before it.
    if (!_ComposerBarState._kSpellWordChar.hasMatch(text[probe])) {
      while (probe >= 0 && !_ComposerBarState._kSpellWordChar.hasMatch(text[probe])) {
        probe--;
      }
    }
    if (probe < 0) {
      return;
    }
    var start = probe;
    while (start > 0 && _ComposerBarState._kSpellWordChar.hasMatch(text[start - 1])) {
      start--;
    }
    var end = probe + 1;
    while (end < text.length && _ComposerBarState._kSpellWordChar.hasMatch(text[end])) {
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
        _setState(() {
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
    _setState(() {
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
                          _setState(() {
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
                behavior: HitTestBehavior.opaque,
                onTap: () => _setState(() {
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
        _setState(() => _inlineCurrencyResult = null);
      }
      _evaluateInlineCalc(hasTrailingEval: false);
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
      _setState(() => _inlineCurrencyResult = nextEval);
    }
    _evaluateInlineCalc(hasTrailingEval: nextEval != null);
  }

  void _evaluateInlineCalc({
    required bool hasTrailingEval,
    bool notify = true,
  }) {
    final text = widget.controller.text;
    final next = (!widget.config.inlineResults ||
            hasTrailingEval ||
            widget.editingMessage != null ||
            text.isEmpty ||
            text == _dismissedInlineCalcText)
        ? const <InlineCalcResult>[]
        : InlineResultsService.evaluate(
            text,
            includeCurrency: widget.config.inlineCurrencyEnabled,
          );
    final changed = next.length != _inlineCalcResults.length ||
        (next.isNotEmpty &&
            (next.first.label != _inlineCalcResults.first.label ||
                next.first.expression != _inlineCalcResults.first.expression));
    if (changed) {
      if (notify) {
        _setState(() => _inlineCalcResults = next);
      } else {
        _inlineCalcResults = next;
      }
    }
  }

  void _applyInlineCalcResult(InlineCalcResult result) {
    final nextText = result.insertText;
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
    );
    _setState(() {
      _inlineCalcResults = const <InlineCalcResult>[];
      _dismissedInlineCalcText = nextText;
    });
    widget.focusNode.requestFocus();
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
    _setState(() {
      _inlineCurrencyResult = null;
      _dismissedInlineCurrencyText = nextText;
    });
    widget.focusNode.requestFocus();
  }

  void _onControllerChangedForInline() {
    if (widget.controller.text != _dismissedInlineCurrencyText) {
      _dismissedInlineCurrencyText = '';
    }
    if (widget.controller.text != _dismissedInlineCalcText) {
      _dismissedInlineCalcText = '';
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
    final match = _ComposerBarState._kInlineBotPattern.firstMatch(text);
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
}
