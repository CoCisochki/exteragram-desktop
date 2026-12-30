part of '../composer_bar.dart';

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
            cacheWidth: 60,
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
              cacheWidth: 60,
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
