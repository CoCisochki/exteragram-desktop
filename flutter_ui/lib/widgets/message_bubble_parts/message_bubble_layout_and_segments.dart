part of '../message_bubble.dart';

extension _MessageBubbleLayout on _MessageBubbleState {
  BorderRadius _bubbleBorderRadius(
    ExteraConfig config,
    bool isOut,
    bool hasTail,
  ) {
    final outerValue = config.bubbleRadius;
    final joinedValue = math.min(_MessageBubbleState._kInnerGroupedRadius, outerValue);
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
    final cached = _MessageBubbleState._metaReserveCache[cacheKey];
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
    while (_MessageBubbleState._metaReserveCache.length >= 128) {
      _MessageBubbleState._metaReserveCache.remove(_MessageBubbleState._metaReserveCache.keys.first);
    }
    _MessageBubbleState._metaReserveCache[cacheKey] = result;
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
    final cached = _MessageBubbleState._lastLineWidthCache.remove(cacheKey);
    if (cached != null) {
      _MessageBubbleState._lastLineWidthCache[cacheKey] = cached;
      return cached;
    }
    final painter = TextPainter(
      text: TextSpan(text: lastLine, style: textStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    try {
      final width = painter.width;
      while (_MessageBubbleState._lastLineWidthCache.length >= 256) {
        _MessageBubbleState._lastLineWidthCache.remove(_MessageBubbleState._lastLineWidthCache.keys.first);
      }
      _MessageBubbleState._lastLineWidthCache[cacheKey] = width;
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

  double _maxVisualMediaWidth(
    ChatMessage msg,
    ExteraConfig config,
    double availableWidth,
  ) {
    final safeAvail = math.max(220.0, availableWidth);
    if (!_isWidePost(msg, config)) {
      return 430.0;
    }
    return math.max(430.0, math.min(780.0, safeAvail * 0.88));
  }

  double _computeBubbleMaxContainerWidth(
    ChatMessage msg,
    ExteraConfig config, {
    required double availableWidth,
    required Size? visualSize,
  }) {
    final safeAvail = math.max(220.0, availableWidth);
    final photoPad = config.photoBorder ? 2.0 : 0.0;
    final mediaMax = _maxVisualMediaWidth(msg, config, safeAvail);
    if (visualSize != null) {
      final hasLongCaption = msg.text.length >= 45;
      final target = hasLongCaption
          ? math.max(
              visualSize.width + (photoPad * 2),
              math.min(safeAvail, mediaMax),
            )
          : visualSize.width + (photoPad * 2);
      return math.min(safeAvail, math.min(mediaMax, target));
    }
    final baseMax = config.wideChat ? 760.0 : ExteraTokens.maxBubbleWidth;
    final effectiveBaseMax = _isWidePost(msg, config)
        ? math.max(baseMax, math.min(780.0, safeAvail * 0.88))
        : baseMax;
    return math.min(safeAvail, effectiveBaseMax);
  }

  List<_MessageSegment> _getOrSegmentMessage(ChatMessage msg) {
    final entitiesFp = Object.hashAll(
      msg.entities.map((e) => Object.hash(e.type, e.offset, e.length, e.data)),
    );
    if (_segPeerId == msg.peerId &&
        _segMsgId == msg.msgId &&
        _segText == msg.text &&
        _segEditDate == msg.editDate &&
        _segEntitiesFp == entitiesFp) {
      return _cachedSegments;
    }
    _segPeerId = msg.peerId;
    _segMsgId = msg.msgId;
    _segText = msg.text;
    _segEditDate = msg.editDate;
    _segEntitiesFp = entitiesFp;
    _cachedSegments = _segmentMessage(msg);
    return _cachedSegments;
  }
}
