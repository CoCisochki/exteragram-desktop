part of '../chat_view.dart';

({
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

  var virtualLen = cur.length;

  void shiftRemainingEdits(int fromIndex, int pos, int delta) {
    if (delta == 0) {
      return;
    }
    virtualLen += delta;
    if (virtualLen < 0) {
      virtualLen = 0;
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
          length: (nextEnd - nextOffset).clamp(0, virtualLen),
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

String _applyEmoticonReplacements(String input) {
  final tokenRe = RegExp(
    r'```[\s\S]*?```|`[^`\n]+`|https?://\S+|www\.\S+|(^|\s)(:\)|:\(|:D|;\)|<3|:P)(?=\s|$)',
  );
  return input.replaceAllMapped(tokenRe, (m) {
    final token = m.group(2);
    if (token == null) {
      return m.group(0)!;
    }
    final lead = m.group(1) ?? '';
    final replacement = switch (token) {
      ':)' => '😊',
      ':(' => '😞',
      ':D' => '😄',
      ';)' => '😉',
      '<3' => '❤️',
      ':P' => '😛',
      _ => token,
    };
    return '$lead$replacement';
  });
}

({String text, List<Map<String, dynamic>> entities})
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
  final preRe = RegExp(r'(```([a-zA-Z0-9_+-]*)[ \t]*\n?)([\s\S]*?)\n?```');
  var minPreStart = 0;
  while (true) {
    RegExpMatch? match;
    for (final m in preRe.allMatches(cur, minPreStart)) {
      if (!inAtomic(m.start, m.end)) {
        match = m;
        break;
      }
    }
    if (match == null) {
      break;
    }
    final openingFence = match.group(1) ?? '';
    final lang = (match.group(2) ?? '').trim();
    final body = match.group(3) ?? '';
    if (body.isEmpty) {
      minPreStart = match.end;
      continue;
    }
    final fullStart = match.start;
    final fullEnd = match.end;
    final bodyStart = fullStart + openingFence.length;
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

extension _ChatViewEditing on _ChatViewState {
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
      _suppressDraftSave = true;
      _suppressEntitySync = true;
      _composerController.value = TextEditingValue(
        text: restored,
        selection: TextSelection.collapsed(offset: restored.length),
      );
      _lastTrackedComposerText = restored;
      _suppressEntitySync = false;
      _suppressDraftSave = false;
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
}
