import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/controllers/texture_registry.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_custom_emoji.dart';
import 'animated_media_frame.dart';
import 'apple_emoji_atlas.dart';
import 'bubbles/bubble_media.dart';
import 'extera_m3_controls.dart';
import 'forward_picker_dialog.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

part 'media_viewer_parts/media_viewer_actions.dart';
part 'media_viewer_parts/media_viewer_gestures.dart';
part 'media_viewer_parts/media_viewer_stage.dart';
part 'media_viewer_parts/media_viewer_bars.dart';
part 'media_viewer_parts/media_viewer_controls.dart';
part 'media_viewer_parts/media_viewer_caption.dart';

Future<void> showMediaViewerDialog(
  BuildContext context,
  ChatStore store, {
  required ChatMessage initialMessage,
  List<ChatMessage>? galleryMessages,
}) {
  final enabled = ExteraMotion.animationsEnabled(context);

  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close media viewer',
    barrierColor: Colors.transparent,
    transitionDuration: enabled ? ExteraSprings.snappyDuration : Duration.zero,
    reverseTransitionDuration:
        enabled ? ExteraSprings.dismissDuration : Duration.zero,
    builder: (_) => _MediaViewerDialog(
      store: store,
      initialMessage: initialMessage,
      galleryMessages: galleryMessages,
    ),
    transitionBuilder: (_, animation, __, child) {
      if (!enabled) {
        return child;
      }
      final isClosing = animation.status == AnimationStatus.reverse;
      final curved = CurvedAnimation(
        parent: animation,
        curve: isClosing ? Curves.easeIn : ExteraSprings.snappy,
      );
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: isClosing ? Curves.easeIn : Curves.easeOutCubic,
        ),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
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

class _MediaViewerDialogState extends State<_MediaViewerDialog>
    with TickerProviderStateMixin {
  final TransformationController _transformCtrl = TransformationController();
  final FocusNode _focusNode = FocusNode();
  final List<TapGestureRecognizer> _captionRecognizers =
      <TapGestureRecognizer>[];
  String _captionMsgKey = '';
  TextSpan? _cachedCaptionSpan;
  final GlobalKey _deleteBtnKey = GlobalKey();
  late final AnimationController _zoomCtrl;
  late final AnimationController _swipeReturnCtrl;
  Animation<Matrix4>? _zoomAnim;

  late List<ChatMessage> _items;
  late int _index;
  late final PageController _pageCtrl;
  int _quarterTurns = 0;
  double _dismissDragY = 0.0;
  bool _isZoomed = false;
  Size _viewportSize = Size.zero;
  bool _vviewOpen = false;
  double _lastNonZeroVolume = 1.0;
  Offset? _doubleTapPos;
  int? _seekFeedbackSec;
  Timer? _seekFeedbackTimer;
  VoidCallback? _activeSavePickerListener;
  Timer? _activeSavePickerTimeout;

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
    _transformCtrl.addListener(_onTransformChanged);
    _zoomCtrl = AnimationController(
      vsync: this,
      duration: ExteraSprings.snappyDuration,
    )..addListener(() {
        final anim = _zoomAnim;
        if (anim != null) {
          _transformCtrl.value = anim.value;
        }
      });
    _swipeReturnCtrl = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        if (mounted) {
          setState(() => _dismissDragY = _swipeReturnCtrl.value);
        }
      });
    _items = _resolveGallery();
    _index = _items.indexWhere(
      (m) =>
          m.msgId == widget.initialMessage.msgId &&
          m.peerId == widget.initialMessage.peerId,
    );
    if (_index < 0) {
      _index = 0;
    }
    _pageCtrl = PageController(initialPage: _index);
    _prefetchCurrent();
    _syncVideoViewerForCurrent();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _seekFeedbackTimer?.cancel();
    _disposeCaptionRecognizers();
    _cancelSavePicker();
    _closeVideoViewerIfNeeded();
    _pageCtrl.dispose();
    _zoomCtrl.dispose();
    _swipeReturnCtrl.dispose();
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  static bool _isStreamingVideo(ChatMessage msg) =>
      msg.mediaType == 'video' ||
      msg.mediaType == 'video_note' ||
      msg.mediaType == 'round';

  static bool _isViewableMedia(ChatMessage msg) {
    if (msg.isService) {
      return false;
    }
    return msg.mediaType == 'photo' ||
        msg.mediaType == 'video' ||
        msg.mediaType == 'video_note' ||
        msg.mediaType == 'round' ||
        msg.mediaType == 'gif' ||
        msg.isSticker;
  }

  ChatMessage get _current => _items[_index];

  void _setState(VoidCallback fn) => setState(fn);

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

            final isVideoMsg = _isStreamingVideo(msg);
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
                final hasStrip = _items.length > 1;
                final bottomPadding = (isVideoMsg ? 62.0 : 0.0) +
                    (hasStrip ? 64.0 : 0.0) +
                    (msg.text.isNotEmpty ? 72.0 : 0.0);
                final backdropOpacity =
                    (1.0 - (_dismissDragY.abs() / 320.0)).clamp(0.18, 1.0);
                final dragScale =
                    (1.0 - (_dismissDragY.abs() / 920.0)).clamp(0.86, 1.0);
                return Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Positioned.fill(
                      child: ColoredBox(
                        color: const Color(0xE8000000)
                            .withValues(alpha: 0.91 * backdropOpacity),
                      ),
                    ),
                    _buildStage(
                      store: store,
                      p: p,
                      fontFamily: fontFamily,
                      glassSurfaceStyle: glassSurfaceStyle,
                      outlineStyle: outlineStyle,
                      constraints: constraints,
                      bottomPadding: bottomPadding,
                      dragScale: dragScale,
                    ),
                    _buildTopBar(
                      context,
                      store: store,
                      p: p,
                      msg: msg,
                      fontFamily: fontFamily,
                      glassSurfaceStyle: glassSurfaceStyle,
                      outlineStyle: outlineStyle,
                      senderName: senderName,
                      dateLabel: dateLabel,
                      counterLabel: counterLabel,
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
                    if (msg.text.isNotEmpty || isVideoMsg || hasStrip)
                      _buildBottomDock(
                        store: store,
                        p: p,
                        msg: msg,
                        fontFamily: fontFamily,
                        glassSurfaceStyle: glassSurfaceStyle,
                        outlineStyle: outlineStyle,
                        isVideoMsg: isVideoMsg,
                        hasStrip: hasStrip,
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
