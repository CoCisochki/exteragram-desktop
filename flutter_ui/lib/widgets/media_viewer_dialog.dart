import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'animated_media_frame.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

Future<void> showMediaViewerDialog(
  BuildContext context,
  ChatStore store, {
  required ChatMessage initialMessage,
  List<ChatMessage>? galleryMessages,
}) {
  final config = store.config;
  final duration = Material3Tokens.durationFor(
    config.transitionMode,
    springMs: 220,
    standardMs: 150,
  );
  final curve = Material3Tokens.curveFor(config.transitionMode);

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close media viewer',
    barrierColor: const Color(0xE8000000),
    transitionDuration: duration,
    pageBuilder: (dialogCtx, _, __) {
      return _MediaViewerDialog(
        store: store,
        initialMessage: initialMessage,
        galleryMessages: galleryMessages,
      );
    },
    transitionBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(parent: animation, curve: curve);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _MediaViewerDialog extends StatefulWidget {
  const _MediaViewerDialog({
    required this.store,
    required this.initialMessage,
    this.galleryMessages,
  });

  final ChatStore store;
  final ChatMessage initialMessage;
  final List<ChatMessage>? galleryMessages;

  @override
  State<_MediaViewerDialog> createState() => _MediaViewerDialogState();
}

class _MediaViewerDialogState extends State<_MediaViewerDialog> {
  final TransformationController _transformCtrl = TransformationController();
  final FocusNode _focusNode = FocusNode();

  late List<ChatMessage> _items;
  late int _index;
  Size _viewportSize = Size.zero;

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  void initState() {
    super.initState();
    _items = _resolveGallery();
    _index = _items.indexWhere(
      (m) =>
          m.msgId == widget.initialMessage.msgId &&
          m.peerId == widget.initialMessage.peerId,
    );
    if (_index < 0) {
      _index = 0;
    }
    _prefetchCurrent();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  static bool _isViewableMedia(ChatMessage msg) {
    if (msg.isService) {
      return false;
    }
    return msg.mediaType == 'photo' ||
        msg.mediaType == 'video' ||
        msg.mediaType == 'video_note' ||
        msg.mediaType == 'gif' ||
        msg.isSticker;
  }

  List<ChatMessage> _resolveGallery() {
    final provided = widget.galleryMessages;
    if (provided != null && provided.isNotEmpty) {
      return List<ChatMessage>.unmodifiable(provided);
    }
    final filtered = widget.store.messages
        .where(_isViewableMedia)
        .toList(growable: true);
    final hasInitial = filtered.any(
      (m) =>
          m.msgId == widget.initialMessage.msgId &&
          m.peerId == widget.initialMessage.peerId,
    );
    if (!hasInitial) {
      filtered.add(widget.initialMessage);
    }
    if (filtered.isEmpty) {
      return <ChatMessage>[widget.initialMessage];
    }
    return List<ChatMessage>.unmodifiable(filtered);
  }

  ChatMessage get _current => _items[_index];

  void _prefetchCurrent() {
    final msg = _current;
    if (msg.mediaType == 'photo') {
      widget.store.photoFor(msg.peerId, msg.msgId, fullSize: true);
    } else {
      widget.store.docThumbFor(msg.peerId, msg.msgId);
    }
  }

  void _step(int delta) {
    if (_items.length <= 1) {
      return;
    }
    setState(() {
      _index = (_index + delta + _items.length) % _items.length;
      _transformCtrl.value = Matrix4.identity();
    });
    _prefetchCurrent();
  }

  void _zoomBy(double factor) {
    if (_viewportSize.isEmpty) {
      return;
    }
    final currentScale = _transformCtrl.value.getMaxScaleOnAxis();
    final targetScale = (currentScale * factor).clamp(0.8, 5.0);
    final appliedFactor = targetScale / currentScale;
    if ((appliedFactor - 1.0).abs() < 0.001) {
      return;
    }
    final center = Offset(
      _viewportSize.width * 0.5,
      _viewportSize.height * 0.5,
    );
    final toCenter = Matrix4.translationValues(center.dx, center.dy, 0.0);
    final scaleMat = Matrix4.diagonal3Values(appliedFactor, appliedFactor, 1.0);
    final fromCenter = Matrix4.translationValues(-center.dx, -center.dy, 0.0);
    _transformCtrl.value =
        toCenter * scaleMat * fromCenter * _transformCtrl.value;
  }

  void _resetZoom() {
    _transformCtrl.value = Matrix4.identity();
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) {
        Navigator.of(context).pop();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _step(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.numpadAdd ||
        key == LogicalKeyboardKey.equal ||
        event.character == '+') {
      _zoomBy(1.25);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract ||
        event.character == '-') {
      _zoomBy(0.8);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      _resetZoom();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  String _formatDateTime(int unixSec, bool withSeconds) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final timeStr = withSeconds
        ? '$hh:$mm:${dt.second.toString().padLeft(2, '0')}'
        : '$hh:$mm';
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return 'Today at $timeStr';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (dt.year == yesterday.year &&
        dt.month == yesterday.month &&
        dt.day == yesterday.day) {
      return 'Yesterday at $timeStr';
    }
    final month = _months[dt.month - 1];
    if (dt.year == now.year) {
      return '${dt.day} $month at $timeStr';
    }
    return '${dt.day} $month ${dt.year} at $timeStr';
  }

  String _initialsFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return '?';
    }
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final store = widget.store;
            final p = store.palette;
            final config = store.config;
            final msg = _current;
            final fontFamily = ExteraTypography.fontFamily(config.fontMode);
            final glassSurfaceStyle =
                config.glassSurfaceStyle == GlassSurfaceStyle.solid
                    ? GlassSurfaceStyle.frosted
                    : config.glassSurfaceStyle;
            final outlineStyle =
                config.glassOutlineStyle == GlassOutlineStyle.hidden
                    ? GlassOutlineStyle.glare
                    : config.glassOutlineStyle;

            final fullBytes = msg.mediaType == 'photo'
                ? store.photoFor(msg.peerId, msg.msgId, fullSize: true)
                : null;
            final mediaKey = msg.mediaType != 'photo'
                ? store.docThumbNotifier(msg.peerId, msg.msgId)
                : store.photoNotifier(msg.peerId, msg.msgId);

            final senderName = msg.fromName.isNotEmpty
                ? msg.fromName
                : (store.peerInfo?.title ?? 'Media');
            final dateLabel = _formatDateTime(
              msg.date,
              config.formatTimeWithSeconds,
            );
            final counterLabel = _items.length > 1
                ? '${_index + 1} / ${_items.length}'
                : '';

            return LayoutBuilder(
              builder: (context, constraints) {
                _viewportSize = constraints.biggest;
                return Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(context).pop(),
                        child: const SizedBox.expand(),
                      ),
                    ),
                    Positioned.fill(
                      child: InteractiveViewer(
                        transformationController: _transformCtrl,
                        minScale: 0.8,
                        maxScale: 5.0,
                        boundaryMargin: const EdgeInsets.all(240),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 76,
                              vertical: 84,
                            ),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onDoubleTap: _resetZoom,
                              child: ValueListenableBuilder<int>(
                                valueListenable: mediaKey,
                                builder: (context, _, __) {
                                  final latestFull = msg.mediaType == 'photo'
                                      ? store.photoFor(
                                          msg.peerId,
                                          msg.msgId,
                                          fullSize: true,
                                        )
                                      : null;
                                  final latestThumb = msg.mediaType != 'photo'
                                      ? store.docThumbFor(msg.peerId, msg.msgId)
                                      : store.photoFor(
                                          msg.peerId,
                                          msg.msgId,
                                          fullSize: false,
                                        );
                                  final displayBytes =
                                      latestFull ?? fullBytes ?? latestThumb;
                                  final isFullPhotoLoading =
                                      msg.mediaType == 'photo' &&
                                          (latestFull ?? fullBytes) == null;

                                  if (msg.mediaType == 'gif' ||
                                      msg.mediaType == 'video' ||
                                      msg.mediaType == 'video_note' ||
                                      msg.mediaType == 'round' ||
                                      msg.mediaType == 'sticker_tgs' ||
                                      msg.mediaType == 'sticker_webm') {
                                    return ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        (msg.mediaType == 'video_note' ||
                                                msg.mediaType == 'round')
                                            ? 999
                                            : 14,
                                      ),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 640,
                                          maxHeight: 640,
                                        ),
                                        child: AnimatedMediaFrame(
                                          store: store,
                                          streamKey:
                                              'lb:${msg.peerId}:${msg.msgId}',
                                          peerId: msg.peerId,
                                          msgId: msg.msgId,
                                          targetSize: 640,
                                          loop: true,
                                          enabled: true,
                                          fallbackBytes: displayBytes,
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    );
                                  }
                                  if (displayBytes != null) {
                                    return Stack(
                                      alignment: Alignment.center,
                                      children: <Widget>[
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          child: Image.memory(
                                            displayBytes,
                                            fit: BoxFit.contain,
                                            filterQuality: FilterQuality.high,
                                            gaplessPlayback: true,
                                          ),
                                        ),
                                        if (isFullPhotoLoading)
                                          GlassSurface(
                                            palette: p,
                                            surfaceStyle: glassSurfaceStyle,
                                            outlineStyle: outlineStyle,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            padding: const EdgeInsets.all(10),
                                            child: ExteraM3Loader(
                                              color: p.accent,
                                              size: 24,
                                              enabled: config.newLoadingStyle,
                                            ),
                                          ),
                                      ],
                                    );
                                  }
                                  return Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      ExteraM3Loader(
                                        color: p.accent,
                                        size: 40,
                                        enabled: config.newLoadingStyle,
                                      ),
                                      if (msg.mediaLabel.isNotEmpty) ...<Widget>[
                                        const SizedBox(height: 12),
                                        Text(
                                          msg.mediaLabel,
                                          style: TextStyle(
                                            color: Colors.white
                                                .withValues(alpha: 0.82),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            fontFamily: fontFamily,
                                            fontFamilyFallback:
                                                ExteraTypography.fallbackChain,
                                          ),
                                        ),
                                      ],
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 16,
                      left: 20,
                      right: 20,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: GlassSurface(
                            palette: p,
                            surfaceStyle: glassSurfaceStyle,
                            outlineStyle: outlineStyle,
                            borderRadius: BorderRadius.circular(20),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Row(
                              children: <Widget>[
                                PeerAvatar(
                                  size: 34,
                                  colorIndex: msg.fromColorIndex,
                                  initials: _initialsFor(senderName),
                                  store: store,
                                  peerId: msg.fromId,
                                  hasAvatar: msg.fromHasAvatar,
                                  avatarCorners: config.avatarCorners,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        senderName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                      const SizedBox(height: 1),
                                      Row(
                                        children: <Widget>[
                                          if (dateLabel.isNotEmpty)
                                            Flexible(
                                              child: Text(
                                                dateLabel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textSecondary,
                                                  fontSize: 12,
                                                  fontFamily: fontFamily,
                                                  fontFamilyFallback:
                                                      ExteraTypography
                                                          .fallbackChain,
                                                ),
                                              ),
                                            ),
                                          if (dateLabel.isNotEmpty &&
                                              counterLabel.isNotEmpty)
                                            Text(
                                              '  ·  ',
                                              style: TextStyle(
                                                color: p.textMuted,
                                                fontSize: 12,
                                                fontFamily: fontFamily,
                                                fontFamilyFallback:
                                                    ExteraTypography
                                                        .fallbackChain,
                                              ),
                                            ),
                                          if (counterLabel.isNotEmpty)
                                            Text(
                                              counterLabel,
                                              style: TextStyle(
                                                color: p.accent,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                fontFamily: fontFamily,
                                                fontFamilyFallback:
                                                    ExteraTypography
                                                        .fallbackChain,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _ViewerIconButton(
                                  palette: p,
                                  icon: 'zoom_out',
                                  tooltip: 'Zoom out (-)',
                                  onTap: () => _zoomBy(0.8),
                                ),
                                const SizedBox(width: 4),
                                _ViewerIconButton(
                                  palette: p,
                                  icon: 'zoom_in',
                                  tooltip: 'Zoom in (+)',
                                  onTap: () => _zoomBy(1.25),
                                ),
                                const SizedBox(width: 4),
                                _ViewerIconButton(
                                  palette: p,
                                  icon: 'save',
                                  tooltip: 'Save to Downloads',
                                  onTap: () => store.saveMediaToDownloads(msg),
                                ),
                                const SizedBox(width: 4),
                                _ViewerIconButton(
                                  palette: p,
                                  icon: 'download',
                                  tooltip: 'Download media',
                                  onTap: () => store.downloadMedia(msg),
                                ),
                                const SizedBox(width: 4),
                                _ViewerIconButton(
                                  palette: p,
                                  icon: 'close',
                                  tooltip: 'Close (Esc)',
                                  onTap: () => Navigator.of(context).pop(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_items.length > 1) ...<Widget>[
                      Positioned(
                        left: 20,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: _GalleryArrowPill(
                            palette: p,
                            surfaceStyle: glassSurfaceStyle,
                            outlineStyle: outlineStyle,
                            icon: 'back',
                            tooltip: 'Previous',
                            onTap: () => _step(-1),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 20,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: _GalleryArrowPill(
                            palette: p,
                            surfaceStyle: glassSurfaceStyle,
                            outlineStyle: outlineStyle,
                            icon: 'chevron_right',
                            tooltip: 'Next',
                            onTap: () => _step(1),
                          ),
                        ),
                      ),
                    ],
                    if (msg.text.isNotEmpty)
                      Positioned(
                        bottom: 20,
                        left: 24,
                        right: 24,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: 640,
                              maxHeight: 140,
                            ),
                            child: GlassSurface(
                              palette: p,
                              surfaceStyle: glassSurfaceStyle,
                              outlineStyle: outlineStyle,
                              borderRadius: BorderRadius.circular(18),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 11,
                              ),
                              child: SingleChildScrollView(
                                child: Text(
                                  msg.text,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13.5,
                                    height: 1.38,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _ViewerIconButton extends StatefulWidget {
  const _ViewerIconButton({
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
  State<_ViewerIconButton> createState() => _ViewerIconButtonState();
}

class _ViewerIconButtonState extends State<_ViewerIconButton> {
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
            curve: Curves.easeOut,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 18,
              color: _hovered ? p.textPrimary : p.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _GalleryArrowPill extends StatefulWidget {
  const _GalleryArrowPill({
    required this.palette,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_GalleryArrowPill> createState() => _GalleryArrowPillState();
}

class _GalleryArrowPillState extends State<_GalleryArrowPill> {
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
          child: AnimatedScale(
            scale: _hovered ? 1.06 : 1.0,
            duration: const Duration(milliseconds: 130),
            curve: Curves.easeOutCubic,
            child: GlassSurface(
              palette: p,
              surfaceStyle: widget.surfaceStyle,
              outlineStyle: widget.outlineStyle,
              borderRadius: BorderRadius.circular(22),
              width: 44,
              height: 44,
              child: Center(
                child: SolarIcon(
                  widget.icon,
                  size: 20,
                  color: _hovered ? p.textPrimary : p.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
