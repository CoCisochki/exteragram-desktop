import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_media_frame.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

Future<void> showStickerPackPreviewModal(
  BuildContext context,
  ChatStore store, {
  int setId = 0,
  int accessHash = 0,
  String shortName = '',
  bool autoLoad = true,
}) {
  if (autoLoad && (setId != 0 || shortName.trim().isNotEmpty)) {
    store.loadStickerSetPreview(
      setId: setId,
      accessHash: accessHash,
      shortName: shortName,
    );
  }
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _StickerPackPreviewModal(
      store: store,
      requestedSetId: setId,
      requestedAccessHash: accessHash,
      requestedShortName: shortName,
    ),
  );
}

class _StickerPackPreviewModal extends StatelessWidget {
  const _StickerPackPreviewModal({
    required this.store,
    required this.requestedSetId,
    required this.requestedAccessHash,
    required this.requestedShortName,
  });

  final ChatStore store;
  final int requestedSetId;
  final int requestedAccessHash;
  final String requestedShortName;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final preview = store.stickerSetPreview;
        final loading = store.stickerSetPreviewLoading;
        final activePreview = loading ? null : preview;
        final surfaceStyle =
            config.glassSurfaceStyle == GlassSurfaceStyle.solid
                ? GlassSurfaceStyle.frosted
                : config.glassSurfaceStyle;

        final hasAnimated = activePreview != null &&
            activePreview.stickers.any((s) => s.isLottie || s.isWebm);
        final animateStickers = store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersChat);
        final canSend = store.activePeerId != 0 &&
            activePreview != null &&
            !activePreview.isEmoji &&
            !activePreview.isMasks;

        final screen = MediaQuery.sizeOf(context);
        final packLink = (activePreview != null &&
                activePreview.shortName.trim().isNotEmpty)
            ? 'https://t.me/${activePreview.isEmoji ? 'addemoji' : 'addstickers'}/${activePreview.shortName.trim()}'
            : '';
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Material(
              type: MaterialType.transparency,
              child: GlassSurface(
                palette: p,
                baseColor: p.settingsCanvas,
                surfaceStyle: surfaceStyle,
                outlineStyle: config.glassOutlineStyle,
                borderRadius: BorderRadius.circular(24),
                width: math.min(460.0, math.max(240.0, screen.width - 48)),
                height: math.min(560.0, math.max(260.0, screen.height - 48)),
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 14, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: p.accentSoft,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            alignment: Alignment.center,
                            child: SolarIcon(
                              'sticker',
                              size: 19,
                              color: p.accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Flexible(
                                      child: Text(
                                        activePreview != null &&
                                                activePreview.title.isNotEmpty
                                            ? activePreview.title
                                            : (requestedShortName.isNotEmpty
                                                ? requestedShortName
                                                : 'Sticker Pack'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ),
                                    if (activePreview?.isOfficial ??
                                        false) ...<Widget>[
                                      const SizedBox(width: 5),
                                      SolarIcon(
                                        'verified',
                                        size: 15,
                                        color: p.accent,
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: <Widget>[
                                    if (activePreview != null)
                                      Text(
                                        '${formatGroupedInt(activePreview.count)} ${activePreview.isEmoji ? 'emojis' : 'stickers'}',
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 12,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    if (activePreview?.isOfficial ?? false)
                                      _PackBadge(
                                        label: 'Official',
                                        color: p.accent,
                                        bg: p.accentSoft,
                                        fontFamily: fontFamily,
                                      ),
                                    if (activePreview?.isEmoji ?? false)
                                      _PackBadge(
                                        label: 'Emoji',
                                        color: p.textSecondary,
                                        bg: p.hoverRow,
                                        fontFamily: fontFamily,
                                      ),
                                    if (hasAnimated)
                                      _PackBadge(
                                        label: 'Animated',
                                        color: p.textSecondary,
                                        bg: p.hoverRow,
                                        fontFamily: fontFamily,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (packLink.isNotEmpty) ...<Widget>[
                            const SizedBox(width: 6),
                            _PackHeaderIconButton(
                              palette: p,
                              icon: 'link',
                              tooltip: 'Copy link',
                              onTap: () {
                                Clipboard.setData(
                                  ClipboardData(text: packLink),
                                );
                                store.showToast('Pack link copied');
                              },
                            ),
                            const SizedBox(width: 2),
                            _PackHeaderIconButton(
                              palette: p,
                              icon: 'share',
                              tooltip: 'Share pack',
                              onTap: () {
                                final shareUrl =
                                    'https://t.me/share/url?url=${Uri.encodeComponent(packLink)}';
                                openExternalUrl(shareUrl).then((ok) {
                                  if (!ok) {
                                    Clipboard.setData(
                                      ClipboardData(text: packLink),
                                    );
                                    store.showToast('Pack link copied');
                                  }
                                });
                              },
                            ),
                          ],
                          const SizedBox(width: 4),
                          _PackHeaderIconButton(
                            palette: p,
                            icon: 'close',
                            tooltip: 'Close',
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ),
                    ColoredBox(
                      color: p.divider,
                      child: const SizedBox(height: 1),
                    ),
                    Expanded(
                      child: _buildBody(
                        context,
                        p,
                        config,
                        fontFamily,
                        activePreview,
                        loading,
                        animateStickers,
                        canSend,
                      ),
                    ),
                    if (activePreview != null &&
                        activePreview.setId != 0) ...<Widget>[
                      ColoredBox(
                        color: p.divider,
                        child: const SizedBox(height: 1),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                        child: activePreview.isInstalled
                            ? ExteraTonalButton(
                                palette: p,
                                fontFamily: fontFamily,
                                danger: true,
                                label: 'Remove Pack',
                                onTap: () => store.toggleStickerSetInstalled(
                                  activePreview.setId,
                                  activePreview.accessHash != 0
                                      ? activePreview.accessHash
                                      : requestedAccessHash,
                                  false,
                                ),
                              )
                            : ExteraPrimaryButton(
                                palette: p,
                                fontFamily: fontFamily,
                                label:
                                    'Add ${activePreview.count > 0 ? activePreview.count : activePreview.stickers.length} ${activePreview.isEmoji ? 'Emojis' : 'Stickers'}',
                                onTap: () => store.toggleStickerSetInstalled(
                                  activePreview.setId,
                                  activePreview.accessHash != 0
                                      ? activePreview.accessHash
                                      : requestedAccessHash,
                                  true,
                                ),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    StickerSetPreviewState? preview,
    bool loading,
    bool animateStickers,
    bool canSend,
  ) {
    if (loading || preview == null) {
      return Center(
        child: ExteraM3Loader(
          color: p.accent,
          size: 30,
          enabled: config.newLoadingStyle,
        ),
      );
    }
    if (preview.error.isNotEmpty) {
      final err = preview.error;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('sticker', size: 32, color: p.iconSecondary),
              const SizedBox(height: 10),
              Text(
                err.isNotEmpty ? err : 'Unable to load sticker pack',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.5,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (requestedSetId != 0 || requestedShortName.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  expanded: false,
                  label: 'Retry',
                  onTap: () => store.loadStickerSetPreview(
                    setId: requestedSetId,
                    accessHash: requestedAccessHash,
                    shortName: requestedShortName,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    if (preview.stickers.isEmpty) {
      return Center(
        child: Text(
          'No stickers in pack',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13.5,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      );
    }

    final favedDocIds = store.favedStickers.map((s) => s.docId).toSet();
    final cols = preview.isEmoji ? 6 : 4;

    return GridView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: preview.stickers.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemBuilder: (context, idx) {
        final st = preview.stickers[idx];
        final isFaved = favedDocIds.contains(st.docId);
        return _StickerPreviewCell(
          key: ValueKey<int>(st.docId),
          store: store,
          sticker: st,
          palette: p,
          config: config,
          animate: animateStickers && (st.isLottie || st.isWebm),
          isEmoji: preview.isEmoji,
          isFaved: isFaved,
          canSend: canSend,
          onTap: () {
            if (canSend) {
              store.sendSticker(st.docId);
              Navigator.of(context).pop();
            } else if (st.emoji.isNotEmpty) {
              Clipboard.setData(ClipboardData(text: st.emoji));
              store.showToast('Copied ${st.emoji}');
            }
          },
          onToggleFav: () => store.toggleFavedSticker(st.docId, !isFaved),
        );
      },
    );
  }
}

class _StickerPreviewCell extends StatefulWidget {
  const _StickerPreviewCell({
    super.key,
    required this.store,
    required this.sticker,
    required this.palette,
    required this.config,
    required this.animate,
    required this.isEmoji,
    required this.isFaved,
    required this.canSend,
    required this.onTap,
    required this.onToggleFav,
  });

  final ChatStore store;
  final StickerEntry sticker;
  final ExteraPalette palette;
  final ExteraConfig config;
  final bool animate;
  final bool isEmoji;
  final bool isFaved;
  final bool canSend;
  final VoidCallback onTap;
  final VoidCallback onToggleFav;

  @override
  State<_StickerPreviewCell> createState() => _StickerPreviewCellState();
}

class _StickerPreviewCellState extends State<_StickerPreviewCell> {
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    widget.store.ensureDocThumbById(widget.sticker.docId);
  }

  @override
  void didUpdateWidget(covariant _StickerPreviewCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sticker.docId != widget.sticker.docId ||
        oldWidget.store != widget.store) {
      widget.store.ensureDocThumbById(widget.sticker.docId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final st = widget.sticker;
    return Tooltip(
      message: widget.canSend
          ? (st.emoji.isNotEmpty ? 'Send sticker ${st.emoji}' : 'Send sticker')
          : (st.emoji.isNotEmpty ? st.emoji : 'Sticker'),
      child: ExteraSpringTap(
        pressScale: 0.93,
        onTap: widget.onTap,
        onSecondaryTapUp: widget.isEmoji ? null : (_) => widget.onToggleFav(),
        onHoverChanged: (v) => setState(() => _hovered = v),
        child: Container(
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : p.settingsCard.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(6),
                child: ValueListenableBuilder<int>(
                  valueListenable: widget.store.docThumbByIdNotifier(st.docId),
                  builder: (context, _, __) {
                    final bytes = widget.store.docThumbById(st.docId);
                    if (widget.animate) {
                      return AnimatedMediaFrame(
                        store: widget.store,
                        streamKey: 'sprev:${st.docId}',
                        docId: st.docId,
                        targetSize: 128,
                        loop: widget.store.coreSettings.loopAnimatedStickers,
                        enabled: true,
                        fallbackBytes: bytes,
                        fit: BoxFit.contain,
                        placeholder: Center(
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 18,
                            enabled: widget.config.newLoadingStyle,
                          ),
                        ),
                      );
                    }
                    if (bytes != null) {
                      return Image.memory(
                        bytes,
                        cacheWidth: 160,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                        gaplessPlayback: true,
                      );
                    }
                    return Center(
                      child: ExteraM3Loader(
                        color: p.accent,
                        size: 18,
                        enabled: widget.config.newLoadingStyle,
                      ),
                    );
                  },
                ),
              ),
              if (!widget.isEmoji && (_hovered || widget.isFaved))
                Positioned(
                  top: 4,
                  right: 4,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onToggleFav,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: p.elevatedBg.withValues(alpha: 0.88),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'star',
                        size: 13,
                        color: widget.isFaved
                            ? const Color(0xFFF5A623)
                            : p.iconSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PackBadge extends StatelessWidget {
  const _PackBadge({
    required this.label,
    required this.color,
    required this.bg,
    required this.fontFamily,
  });

  final String label;
  final Color color;
  final Color bg;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.8,
          fontWeight: FontWeight.w600,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      ),
    );
  }
}

class _PackHeaderIconButton extends StatefulWidget {
  const _PackHeaderIconButton({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_PackHeaderIconButton> createState() => _PackHeaderIconButtonState();
}

class _PackHeaderIconButtonState extends State<_PackHeaderIconButton> {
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
            duration: const Duration(milliseconds: 140),
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: 16, color: p.textSecondary),
          ),
        ),
      ),
    );
  }
}
