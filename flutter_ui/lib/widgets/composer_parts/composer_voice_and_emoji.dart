part of '../composer_bar.dart';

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
    final allowChromeBlur =
        PerformanceController.instance.policy.allowChromeBlur;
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
                color: allowChromeBlur
                    ? p.composerBg.withValues(alpha: 0.92)
                    : p.composerBg,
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
                    child: exteraOptionalBlur(
                      enabled: allowChromeBlur,
                      sigmaX: 14,
                      sigmaY: 14,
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
