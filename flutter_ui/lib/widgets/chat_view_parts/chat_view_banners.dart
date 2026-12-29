part of '../chat_view.dart';

final RegExp _kStripTranslateNoise = RegExp(
  r'https?://\S+|www\.\S+|@[a-zA-Z0-9_]+|[0-9]+|[\s\p{P}\p{S}]+',
  unicode: true,
);

String _targetScriptForLang(String lang) {
  final code = lang.trim().toLowerCase().split(RegExp(r'[-_]')).first;
  switch (code) {
    case 'ru':
    case 'uk':
    case 'be':
    case 'bg':
    case 'sr':
    case 'mk':
    case 'kk':
    case 'ky':
    case 'tg':
      return 'cyrillic';
    case 'ar':
    case 'fa':
    case 'ur':
      return 'arabic';
    case 'el':
      return 'greek';
    case 'he':
    case 'iw':
      return 'hebrew';
    case 'zh':
    case 'ja':
    case 'ko':
      return 'cjk';
    default:
      return 'latin';
  }
}

bool _shouldSuggestTranslation(
  List<ChatMessage> messages,
  String targetLang,
) {
  final targetScript = _targetScriptForLang(targetLang);
  int targetLetters = 0;
  int foreignLetters = 0;
  int sampled = 0;

  for (var i = messages.length - 1; i >= 0 && sampled < 20; i--) {
    final m = messages[i];
    if (m.isOut || m.isService || m.text.isEmpty) {
      continue;
    }
    sampled++;
    final cleaned = m.text.replaceAll(_kStripTranslateNoise, '');
    for (final rune in cleaned.runes) {
      String? script;
      if ((rune >= 0x0041 && rune <= 0x005A) ||
          (rune >= 0x0061 && rune <= 0x007A) ||
          (rune >= 0x00C0 && rune <= 0x024F) ||
          (rune >= 0x1E00 && rune <= 0x1EFF)) {
        script = 'latin';
      } else if ((rune >= 0x0400 && rune <= 0x04FF) ||
          (rune >= 0x0500 && rune <= 0x052F)) {
        script = 'cyrillic';
      } else if ((rune >= 0x0600 && rune <= 0x06FF) ||
          (rune >= 0x0750 && rune <= 0x077F) ||
          (rune >= 0x08A0 && rune <= 0x08FF)) {
        script = 'arabic';
      } else if (rune >= 0x0370 && rune <= 0x03FF) {
        script = 'greek';
      } else if (rune >= 0x0590 && rune <= 0x05FF) {
        script = 'hebrew';
      } else if ((rune >= 0x4E00 && rune <= 0x9FFF) ||
          (rune >= 0x3400 && rune <= 0x4DBF) ||
          (rune >= 0x3040 && rune <= 0x30FF) ||
          (rune >= 0xAC00 && rune <= 0xD7AF)) {
        script = 'cjk';
      }
      if (script == null) {
        continue;
      }
      if (script == targetScript) {
        targetLetters++;
      } else {
        foreignLetters++;
      }
    }
  }
  return foreignLetters >= 4 && foreignLetters > targetLetters;
}

class _UnreadMessagesDivider extends StatelessWidget {
  const _UnreadMessagesDivider({
    required this.palette,
    required this.config,
  });

  final ExteraPalette palette;
  final ExteraConfig config;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Container(
              height: 1,
              color: p.accent.withValues(alpha: 0.28),
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            decoration: BoxDecoration(
              color: p.serviceBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Unread Messages',
              style: TextStyle(
                color: p.accent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 1,
              color: p.accent.withValues(alpha: 0.28),
            ),
          ),
        ],
      ),
    );
  }
}

class _SavedTagFilterBanner extends StatelessWidget {
  const _SavedTagFilterBanner({
    required this.palette,
    required this.config,
    required this.count,
    required this.loading,
    required this.onClear,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final int count;
  final bool loading;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;

    return SelectionContainer.disabled(
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: GlassSurface(
              palette: p,
              baseColor: p.headerBg,
              surfaceStyle: surfaceStyle,
              outlineStyle: GlassOutlineStyle.hidden,
              shadows: <BoxShadow>[
                BoxShadow(
                  color: p.isDark
                      ? const Color(0x22000000)
                      : const Color(0x12000000),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
              borderRadius: BorderRadius.circular(20),
              height: 36,
              padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SolarIcon('saved', size: 15, color: p.accent),
                  const SizedBox(width: 8),
                  if (loading) ...<Widget>[
                    ExteraM3Loader(
                      color: p.accent,
                      size: 14,
                      enabled: config.newLoadingStyle,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      loading && count == 0
                          ? 'Filtering by tag…'
                          : 'Saved Tag ($count ${count == 1 ? 'message' : 'messages'})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ExteraSpringTap(
                    pressScale: 0.94,
                    onTap: onClear,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Clear filter',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.8,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatTranslationBar extends StatelessWidget {
  const _ChatTranslationBar({
    super.key,
    required this.palette,
    required this.config,
    required this.enabled,
    required this.targetLang,
    required this.onToggle,
    required this.onDismiss,
    this.floating = false,
    this.borderless = false,
    this.skipBackdropBlur = false,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final bool enabled;
  final String targetLang;
  final VoidCallback onToggle;
  final VoidCallback onDismiss;
  final bool floating;
  final bool borderless;
  final bool skipBackdropBlur;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = floating
        ? (config.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : config.glassSurfaceStyle)
        : GlassSurfaceStyle.solid;

    final inner = Row(
      children: <Widget>[
        SolarIcon('translate', size: 15, color: p.accent),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            enabled
                ? 'Translated to ${targetLang.toUpperCase()}'
                : 'Translate messages to ${targetLang.toUpperCase()}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 12.6,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
        const SizedBox(width: 10),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
              decoration: BoxDecoration(
                color: enabled ? p.hoverRow : p.accentSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                enabled ? 'Show Original' : 'Translate',
                style: TextStyle(
                  color: enabled ? p.textPrimary : p.accent,
                  fontSize: 12.0,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: SolarIcon(
                'close',
                size: 13,
                color: p.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );

    if (!floating) {
      return SelectionContainer.disabled(
        child: Container(
          height: 38,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 0, 10, 0),
          decoration: BoxDecoration(
            color: p.headerBg,
            border: config.dividerStyle == DividerStyle.line
                ? Border(bottom: BorderSide(color: p.divider, width: 1.0))
                : null,
          ),
          child: inner,
        ),
      );
    }

    return SelectionContainer.disabled(
      child: GlassSurface(
        palette: p,
        baseColor: p.headerBg,
        surfaceStyle: surfaceStyle,
        outlineStyle:
            borderless ? GlassOutlineStyle.hidden : config.glassOutlineStyle,
        shadows: <BoxShadow>[
          BoxShadow(
            color: p.isDark
                ? const Color(0x22000000)
                : const Color(0x12000000),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
        borderRadius: BorderRadius.circular(18),
        height: 36,
        padding: const EdgeInsets.fromLTRB(13, 0, 8, 0),
        skipBackdropBlur: skipBackdropBlur,
        child: inner,
      ),
    );
  }
}

class _SearchFilterChip extends StatefulWidget {
  const _SearchFilterChip({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.onClear,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  State<_SearchFilterChip> createState() => _SearchFilterChipState();
}

class _SearchFilterChipState extends State<_SearchFilterChip> {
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
          constraints: const BoxConstraints(maxWidth: 110),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: widget.active
                ? p.accentSoft
                : (_hovered ? p.hoverRow : p.searchBg.withValues(alpha: 0.65)),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(
                widget.icon,
                size: 12.5,
                color: widget.active ? p.accent : p.textSecondary,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.active ? p.accent : p.textPrimary,
                    fontSize: 11.5,
                    fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              if (widget.onClear != null) ...<Widget>[
                const SizedBox(width: 4),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onClear,
                  child: SolarIcon('close', size: 11, color: p.accent),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
