part of '../composer_bar.dart';

extension _ComposerBarFormattingAutocomplete on _ComposerBarState {
  void _toggleReplyKeyboard() {
    _setState(() => _replyKeyboardExpanded = !_replyKeyboardExpanded);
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
      final peerId = info?.peerId ?? store?.activePeerId ?? 0;
      final storeCmds = (store != null && peerId != 0)
          ? store.botCommandsFor(peerId)
          : const <BotCommandItem>[];
      final cmds = storeCmds.isNotEmpty
          ? storeCmds
          : (info?.botCommands ?? const <BotCommandItem>[]);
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
    final suffix =
        (token.trigger == '@' && widget.config.addCommaAfterMention)
            ? ', '
            : ' ';
    final replacement = '${item.insertText}$suffix';
    final nextText = text.replaceRange(safeStart, safeEnd, replacement);
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection:
          TextSelection.collapsed(offset: safeStart + replacement.length),
    );
    _setState(() {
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
        _setState(() {
          _dismissedInlineCurrencyText = widget.controller.text;
          _inlineCurrencyResult = null;
        });
        return KeyEventResult.handled;
      }
    }
    if (_inlineCalcResults.isNotEmpty &&
        event.physicalKey == PhysicalKeyboardKey.escape) {
      _setState(() {
        _dismissedInlineCalcText = widget.controller.text;
        _inlineCalcResults = const <InlineCalcResult>[];
      });
      return KeyEventResult.handled;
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
      _setState(() {
        _autocompleteIndex =
            (_autocompleteIndex - 1 + items.length) % items.length;
      });
      return KeyEventResult.handled;
    }
    if (pk == PhysicalKeyboardKey.arrowDown) {
      _setState(() {
        _autocompleteIndex = (_autocompleteIndex + 1) % items.length;
      });
      return KeyEventResult.handled;
    }
    if (pk == PhysicalKeyboardKey.escape) {
      _setState(() {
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
    _setState(() => _formattingBarOpen = !_formattingBarOpen);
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
}
