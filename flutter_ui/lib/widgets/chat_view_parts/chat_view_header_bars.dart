part of '../chat_view.dart';

class _ReactivePinnedThumb extends StatelessWidget {
  const _ReactivePinnedThumb({
    required this.store,
    required this.message,
    required this.fallbackBytes,
  });

  final ChatStore store;
  final ChatMessage message;
  final Uint8List? fallbackBytes;

  @override
  Widget build(BuildContext context) {
    final isPhoto = message.mediaType == 'photo';
    final hasThumbMedia = isPhoto ||
        message.mediaType == 'video' ||
        message.mediaType == 'gif' ||
        message.mediaType == 'video_note';
    if (!hasThumbMedia) {
      if (fallbackBytes == null) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(right: 9),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.memory(
            fallbackBytes!,
            width: 26,
            height: 26,
            cacheWidth: 52,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
        ),
      );
    }
    final listenable = isPhoto
        ? store.photoNotifier(message.peerId, message.msgId)
        : store.docThumbNotifier(message.peerId, message.msgId);
    return ValueListenableBuilder<int>(
      valueListenable: listenable,
      builder: (context, _, __) {
        final resolved = (isPhoto
                ? store.photoFor(message.peerId, message.msgId)
                : store.docThumbFor(message.peerId, message.msgId)) ??
            fallbackBytes;
        if (resolved == null) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(right: 9),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.memory(
              resolved,
              width: 26,
              height: 26,
              cacheWidth: 52,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          ),
        );
      },
    );
  }
}

class _PinnedMessageBar extends StatefulWidget {
  const _PinnedMessageBar({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.message,
    required this.activeIndex,
    required this.totalCount,
    required this.thumbBytes,
    required this.floating,
    required this.borderless,
    required this.onTap,
    required this.onOpenSheet,
    this.skipBackdropBlur = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatMessage message;
  final int activeIndex;
  final int totalCount;
  final Uint8List? thumbBytes;
  final bool floating;
  final bool borderless;
  final VoidCallback onTap;
  final VoidCallback onOpenSheet;
  final bool skipBackdropBlur;

  @override
  State<_PinnedMessageBar> createState() => _PinnedMessageBarState();
}

class _PinnedMessageBarState extends State<_PinnedMessageBar> {
  bool _hovered = false;

  String _resolveSnippet(ChatMessage msg) {
    final trimmed = msg.text.replaceAll('\n', ' ').trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    if (msg.mediaLabel.isNotEmpty) {
      return msg.mediaLabel;
    }
    return switch (msg.mediaType) {
      'photo' => 'Photo',
      'video' => 'Video',
      'gif' => 'GIF',
      'voice' => 'Voice message',
      'audio' => 'Audio',
      'document' => msg.fileName.isNotEmpty ? msg.fileName : 'File',
      'sticker' ||
      'sticker_webp' ||
      'sticker_tgs' ||
      'sticker_webm' =>
        'Sticker',
      _ => 'Message',
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final snippet = _resolveSnippet(widget.message);
    final barCount = widget.totalCount.clamp(1, 4);
    final activeBar = widget.activeIndex % barCount;
    final title = widget.totalCount > 1
        ? 'Pinned Message #${widget.activeIndex + 1}'
        : 'Pinned Message';

    final content = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 3,
              height: 24,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  for (var i = 0; i < barCount; i++)
                    Expanded(
                      child: Container(
                        width: 2.5,
                        margin: EdgeInsets.only(top: i == 0 ? 0 : 2),
                        decoration: BoxDecoration(
                          color: i == activeBar
                              ? p.accent
                              : p.textMuted.withValues(alpha: 0.36),
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 9),
            _ReactivePinnedThumb(
              store: widget.store,
              message: widget.message,
              fallbackBytes: widget.thumbBytes,
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.12,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  Builder(
                    builder: (context) {
                      final rawSingle = widget.message.text.replaceAll('\n', ' ');
                      final trimmedLeft = rawSingle.trimLeft();
                      final leadingTrim = rawSingle.length - trimmedLeft.length;
                      final snippetEntities = widget.message.text
                              .replaceAll('\n', ' ')
                              .trim()
                              .isNotEmpty
                          ? widget.message.entities
                              .map(
                                (e) => MessageEntity(
                                  type: e.type,
                                  offset: e.offset - leadingTrim,
                                  length: e.length,
                                  data: e.data,
                                ),
                              )
                              .where((e) => e.offset >= 0 && e.length > 0)
                              .toList(growable: false)
                          : const <MessageEntity>[];
                      final snippetStyle = TextStyle(
                        color: _hovered ? p.textPrimary : p.textSecondary,
                        fontSize: 11.5,
                        height: 1.15,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      );
                      return Text.rich(
                        TextSpan(
                          children: buildRichPreviewSpans(
                            store: widget.store,
                            text: snippet,
                            entities: snippetEntities,
                            style: snippetStyle,
                            animate: widget.store.coreSettings
                                .isAnimationEnabled(PowerSavingBits.emojiChat),
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            _HeaderIconButton(
              tooltip: 'Pinned messages (${widget.totalCount})',
              icon: 'pinned_list',
              active: false,
              round: widget.floating,
              palette: p,
              onTap: widget.onOpenSheet,
            ),
          ],
        ),
      ),
    );

    if (widget.floating) {
      final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
          ? GlassSurfaceStyle.frosted
          : config.glassSurfaceStyle;
      return GlassSurface(
        palette: p,
        baseColor: p.headerBg,
        surfaceStyle: surfaceStyle,
        outlineStyle: widget.borderless
            ? GlassOutlineStyle.hidden
            : config.glassOutlineStyle,
        shadows: widget.borderless
            ? const <BoxShadow>[]
            : <BoxShadow>[
                BoxShadow(
                  color: p.isDark
                      ? const Color(0x24000000)
                      : const Color(0x12000000),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
        borderRadius: BorderRadius.circular(16),
        height: 38,
        padding: const EdgeInsets.only(left: 12, right: 4),
        skipBackdropBlur: widget.skipBackdropBlur,
        child: content,
      );
    }

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: p.headerBg,
        border: config.dividerStyle == DividerStyle.line
            ? Border(bottom: BorderSide(color: p.divider, width: 1.0))
            : null,
      ),
      padding: const EdgeInsets.only(left: 14, right: 8),
      child: content,
    );
  }
}

class _InChatSearchBar extends StatelessWidget {
  const _InChatSearchBar({
    required this.palette,
    required this.config,
    required this.controller,
    required this.focusNode,
    required this.matchCount,
    required this.serverOnlyCount,
    required this.activeMatchIndex,
    required this.jumpListOpen,
    required this.floating,
    required this.borderless,
    required this.onToggleJumpList,
    required this.onChanged,
    required this.onClear,
    required this.onPrevious,
    required this.onNext,
    required this.onClose,
    this.fromName = '',
    this.dateLabel = '',
    this.onPickSender,
    this.onClearSender,
    this.onPickDate,
    this.onClearDate,
    this.skipBackdropBlur = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final TextEditingController controller;
  final FocusNode focusNode;
  final int matchCount;
  final int serverOnlyCount;
  final int activeMatchIndex;
  final bool jumpListOpen;
  final bool floating;
  final bool borderless;
  final VoidCallback onToggleJumpList;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onClose;
  final String fromName;
  final String dateLabel;
  final VoidCallback? onPickSender;
  final VoidCallback? onClearSender;
  final VoidCallback? onPickDate;
  final VoidCallback? onClearDate;
  final bool skipBackdropBlur;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final row = ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final hasQuery = value.text.trim().isNotEmpty ||
            fromName.isNotEmpty ||
            dateLabel.isNotEmpty;
        final countLabel = matchCount > 0
            ? '$activeMatchIndex / $matchCount'
            : '0 / 0';
        return Row(
          children: <Widget>[
            SolarIcon('search', size: 16, color: p.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Focus(
                onKeyEvent: (_, event) {
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.escape) {
                    onClose();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  onSubmitted: (_) => onPrevious(),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                  cursorColor: p.accent,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'Search in chat',
                    hintStyle: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.5,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ),
            ),
            if (onPickSender != null) ...<Widget>[
              const SizedBox(width: 6),
              _SearchFilterChip(
                palette: p,
                fontFamily: fontFamily,
                icon: 'profile',
                label: fromName.isNotEmpty ? fromName : 'From',
                active: fromName.isNotEmpty,
                onTap: onPickSender!,
                onClear: fromName.isNotEmpty ? onClearSender : null,
              ),
            ],
            if (onPickDate != null) ...<Widget>[
              const SizedBox(width: 5),
              _SearchFilterChip(
                palette: p,
                fontFamily: fontFamily,
                icon: 'history',
                label: dateLabel.isNotEmpty ? dateLabel : 'Date',
                active: dateLabel.isNotEmpty,
                onTap: onPickDate!,
                onClear: dateLabel.isNotEmpty ? onClearDate : null,
              ),
            ],
            const SizedBox(width: 4),
            if (hasQuery) ...<Widget>[
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Tooltip(
                  message: 'Clear search',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onClear,
                    child: Container(
                      width: 24,
                      height: 24,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: p.hoverRow,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'clear',
                        size: 13,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              MouseRegion(
                cursor: matchCount > 0
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: matchCount > 0 ? onToggleJumpList : null,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: jumpListOpen
                          ? p.accentSoft
                          : (serverOnlyCount > 0
                              ? p.accentSoft.withValues(alpha: 0.6)
                              : Colors.transparent),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          countLabel,
                          style: TextStyle(
                            color: matchCount > 0
                                ? p.textPrimary
                                : p.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (serverOnlyCount > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Text(
                            '+$serverOnlyCount server',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            _SearchStepButton(
              tooltip: 'Older match',
              palette: p,
              enabled: matchCount > 0,
              rotateUp: true,
              onTap: onPrevious,
            ),
            _SearchStepButton(
              tooltip: 'Newer match',
              palette: p,
              enabled: matchCount > 0,
              rotateUp: false,
              onTap: onNext,
            ),
            const SizedBox(width: 2),
            _HeaderIconButton(
              tooltip: 'Close search',
              icon: 'close',
              active: false,
              round: floating,
              palette: p,
              onTap: onClose,
            ),
          ],
        );
      },
    );

    if (floating) {
      return GlassSurface(
        palette: p,
        baseColor: p.headerBg,
        surfaceStyle: config.glassSurfaceStyle,
        outlineStyle:
            borderless ? GlassOutlineStyle.hidden : config.glassOutlineStyle,
        shadows: borderless ? const <BoxShadow>[] : null,
        borderRadius: BorderRadius.circular(21),
        height: 42,
        padding: const EdgeInsets.only(left: 14, right: 6),
        skipBackdropBlur: skipBackdropBlur,
        child: row,
      );
    }

    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: p.headerBg,
        border: config.dividerStyle == DividerStyle.line
            ? Border(bottom: BorderSide(color: p.divider, width: 1.0))
            : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: row,
    );
  }
}

class _SearchStepButton extends StatefulWidget {
  const _SearchStepButton({
    required this.tooltip,
    required this.palette,
    required this.enabled,
    required this.rotateUp,
    required this.onTap,
  });

  final String tooltip;
  final ExteraPalette palette;
  final bool enabled;
  final bool rotateUp;
  final VoidCallback onTap;

  @override
  State<_SearchStepButton> createState() => _SearchStepButtonState();
}

class _SearchStepButtonState extends State<_SearchStepButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final iconWidget = SolarIcon(
      'arrow_down',
      size: 16,
      color: widget.enabled
          ? (_hovered ? p.textPrimary : p.textSecondary)
          : p.textMuted.withValues(alpha: 0.45),
    );

    return MouseRegion(
      cursor:
          widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color:
                  widget.enabled && _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: widget.rotateUp
                ? Transform.rotate(angle: math.pi, child: iconWidget)
                : iconWidget,
          ),
        ),
      ),
    );
  }
}
