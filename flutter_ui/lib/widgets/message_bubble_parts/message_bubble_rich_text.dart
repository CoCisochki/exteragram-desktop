part of '../message_bubble.dart';

extension _MessageBubbleRichText on _MessageBubbleState {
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
              _setState(() {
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
                _setState(() {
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
                    _setState(() => _hoveredLinkEntityIndex = activeLinkIdx);
                  }
                }
              : null,
          onExit: activeLinkIdx != null
              ? (_) {
                  if (!mounted) return;
                  if (_hoveredLinkEntityIndex == activeLinkIdx) {
                    _setState(() => _hoveredLinkEntityIndex = null);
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
}
