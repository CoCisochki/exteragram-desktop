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

  void _disposeCaptionRecognizers() {
    for (final r in _captionRecognizers) {
      r.dispose();
    }
    _captionRecognizers.clear();
  }

  TextSpan _buildCaptionForMessage(
    ChatMessage msg,
    ExteraPalette p,
    String? fontFamily,
  ) {
    final key =
        '${msg.peerId}:${msg.msgId}:${msg.text.hashCode}:${msg.entities.length}:${p.accent.toARGB32()}:${p.textPrimary.toARGB32()}:$fontFamily';
    if (key == _captionMsgKey && _cachedCaptionSpan != null) {
      return _cachedCaptionSpan!;
    }
    final stale = List<TapGestureRecognizer>.of(_captionRecognizers);
    _captionRecognizers.clear();
    _captionMsgKey = key;
    if (stale.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final r in stale) {
          r.dispose();
        }
      });
    }
    final built = _buildCaptionSpan(
      msg,
      p,
      fontFamily,
      store: widget.store,
      recognizersOut: _captionRecognizers,
      onOpenUrl: (url) {
        unawaited(
          openExternalUrl(url).then((ok) {
            if (!ok) {
              Clipboard.setData(ClipboardData(text: url));
              widget.store.showToast('Link copied');
            }
          }),
        );
      },
      onHashtagTap: (tag) {
        final prev = widget.store.openSearchQueryNotifier.value;
        widget.store.openSearchQueryNotifier.value = (
          query: tag,
          seq: prev.seq + 1,
        );
        if (mounted) {
          Navigator.of(context).pop();
        }
      },
    );
    _cachedCaptionSpan = built;
    return built;
  }

  void _cancelSavePicker() {
    final listener = _activeSavePickerListener;
    if (listener != null) {
      widget.store.savePathPickedNotifier.removeListener(listener);
      _activeSavePickerListener = null;
    }
    _activeSavePickerTimeout?.cancel();
    _activeSavePickerTimeout = null;
  }

  void _saveAllMedia() {
    if (_items.isEmpty) {
      return;
    }
    _cancelSavePicker();
    final store = widget.store;
    final reqId = DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;
    late final VoidCallback listener;
    listener = () {
      final payload = store.savePathPickedNotifier.value;
      if (payload == null) {
        return;
      }
      final pickedId = (payload['requestId'] as num?)?.toInt() ?? -1;
      if (pickedId != reqId) {
        return;
      }
      _cancelSavePicker();
      final destPath = (payload['path'] as String? ?? '').trim();
      if (destPath.isEmpty) {
        return;
      }
      final destDir = Directory(destPath).existsSync()
          ? destPath
          : File(destPath).parent.path;
      if (destDir.isEmpty) {
        return;
      }
      final byPeer = <int, List<int>>{};
      for (final item in _items) {
        if (item.peerId != 0 && item.msgId != 0) {
          byPeer.putIfAbsent(item.peerId, () => <int>[]).add(item.msgId);
        }
      }
      for (final entry in byPeer.entries) {
        store.saveMediaBatch(entry.key, entry.value, destDir);
      }
    };
    _activeSavePickerListener = listener;
    _activeSavePickerTimeout = Timer(const Duration(minutes: 5), () {
      _cancelSavePicker();
    });
    store.savePathPickedNotifier.addListener(listener);
    store.pickSavePath(reqId, suggestedName: 'album_media');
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

  List<ChatMessage> _resolveGallery() {
    final provided = widget.galleryMessages;
    if (provided != null && provided.isNotEmpty) {
      return List<ChatMessage>.of(provided);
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
    return filtered;
  }

  ChatMessage get _current => _items[_index];

  void _closeVideoViewerIfNeeded() {
    if (_vviewOpen) {
      widget.store.videoViewerControl('close');
      _vviewOpen = false;
    }
  }

  void _syncVideoViewerForCurrent() {
    _closeVideoViewerIfNeeded();
    final msg = _current;
    if (_isStreamingVideo(msg)) {
      _vviewOpen = true;
      widget.store.videoViewerOpen(msg.peerId, msg.msgId, 0);
    }
  }

  void _onTransformChanged() {
    final zoomed = _transformCtrl.value.getMaxScaleOnAxis() > 1.05;
    if (zoomed != _isZoomed && mounted) {
      setState(() => _isZoomed = zoomed);
    }
  }

  void _prefetchItem(ChatMessage msg) {
    if (msg.mediaType == 'photo') {
      widget.store.photoFor(msg.peerId, msg.msgId, fullSize: true);
    } else {
      widget.store.docThumbFor(msg.peerId, msg.msgId);
    }
  }

  void _prefetchCurrent() {
    if (_items.isEmpty) {
      return;
    }
    _prefetchItem(_current);
    if (_items.length > 1) {
      final prevIdx = (_index - 1 + _items.length) % _items.length;
      final nextIdx = (_index + 1) % _items.length;
      if (prevIdx != _index) {
        _prefetchItem(_items[prevIdx]);
      }
      if (nextIdx != _index && nextIdx != prevIdx) {
        _prefetchItem(_items[nextIdx]);
      }
    }
  }

  void _selectIndex(int nextIndex, {bool fromPageView = false}) {
    if (_items.isEmpty) {
      return;
    }
    final clamped = nextIndex.clamp(0, _items.length - 1);
    if (clamped == _index) {
      return;
    }
    final prevIndex = _index;
    _zoomCtrl.stop();
    _swipeReturnCtrl.stop();
    setState(() {
      _dismissDragY = 0.0;
      _isZoomed = false;
      _index = clamped;
      _quarterTurns = 0;
      _transformCtrl.value = Matrix4.identity();
    });
    if (!fromPageView && _pageCtrl.hasClients) {
      final isAdjacent = (clamped - prevIndex).abs() == 1;
      if (isAdjacent && ExteraMotion.animationsEnabled(context)) {
        _pageCtrl.animateToPage(
          clamped,
          duration: ExteraSprings.snappyDuration,
          curve: ExteraSprings.snappy,
        );
      } else {
        _pageCtrl.jumpToPage(clamped);
      }
    }
    _prefetchCurrent();
    _syncVideoViewerForCurrent();
  }

  void _step(int delta) {
    if (_items.length <= 1) {
      return;
    }
    final next = (_index + delta + _items.length) % _items.length;
    _selectIndex(next);
  }

  void _rotate90() {
    setState(() => _quarterTurns = (_quarterTurns + 1) % 4);
  }

  Uint8List? _resolveCurrentImageBytes() {
    final msg = _current;
    if (msg.mediaType == 'photo') {
      return widget.store.photoFor(msg.peerId, msg.msgId, fullSize: true) ??
          widget.store.photoFor(msg.peerId, msg.msgId, fullSize: false);
    }
    return widget.store.docThumbFor(msg.peerId, msg.msgId);
  }

  Future<Uint8List?> _encodePng(Uint8List raw) async {
    try {
      final codec = await ui.instantiateImageCodec(raw);
      final frame = await codec.getNextFrame();
      final data =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      return data?.buffer.asUint8List();
    } on Object {
      return null;
    }
  }

  Future<bool> _pipeBytesToCommand(
    String exe,
    List<String> args,
    Uint8List bytes,
  ) async {
    try {
      final proc = await Process.start(exe, args);
      proc.stdin.add(bytes);
      await proc.stdin.close();
      final code = await proc.exitCode;
      return code == 0;
    } on Object {
      return false;
    }
  }

  Future<void> _copyCurrentImage() async {
    final raw = _resolveCurrentImageBytes();
    if (raw == null || raw.isEmpty) {
      widget.store.showToast('Image not loaded yet');
      return;
    }
    final pngBytes = await _encodePng(raw);
    if (!mounted) {
      return;
    }
    final bytesToCopy = pngBytes ?? raw;
    var ok = false;
    if (Platform.isLinux) {
      final isWayland =
          (Platform.environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty;
      if (isWayland) {
        ok = await _pipeBytesToCommand(
          'wl-copy',
          const <String>['--type', 'image/png'],
          bytesToCopy,
        );
      }
      if (!ok) {
        ok = await _pipeBytesToCommand(
          'xclip',
          const <String>['-selection', 'clipboard', '-t', 'image/png', '-i'],
          bytesToCopy,
        );
      }
    } else if (Platform.isWindows || Platform.isMacOS) {
      File? tmp;
      try {
        tmp = File(
          '${Directory.systemTemp.path}${Platform.pathSeparator}'
          'extera_clip_${DateTime.now().microsecondsSinceEpoch}.png',
        );
        await tmp.writeAsBytes(bytesToCopy, flush: true);
        if (Platform.isWindows) {
          final escaped = tmp.path.replaceAll("'", "''");
          final res = await Process.run('powershell', <String>[
            '-NoProfile',
            '-Command',
            "Add-Type -AssemblyName System.Windows.Forms; "
                "[System.Windows.Forms.Clipboard]::SetImage("
                "[System.Drawing.Image]::FromFile('$escaped'))",
          ]);
          ok = res.exitCode == 0;
        } else {
          final escaped = tmp.path.replaceAll('"', '\\"');
          final res = await Process.run('osascript', <String>[
            '-e',
            'set the clipboard to (read (POSIX file "$escaped") as «class PNGf»)',
          ]);
          ok = res.exitCode == 0;
        }
      } on Object {
        ok = false;
      } finally {
        try {
          if (tmp != null && tmp.existsSync()) {
            tmp.deleteSync();
          }
        } on Object {
          // Best-effort temp cleanup.
        }
      }
    }
    if (!mounted) {
      return;
    }
    widget.store.showToast(ok ? 'Image copied' : 'Unable to copy image');
  }

  Future<void> _confirmDeleteCurrent(BuildContext anchorCtx) async {
    final store = widget.store;
    final p = store.palette;
    final config = store.config;
    final msg = _current;
    final box =
        _deleteBtnKey.currentContext?.findRenderObject() as RenderBox? ??
            anchorCtx.findRenderObject() as RenderBox?;
    final anchor = box != null
        ? box.localToGlobal(Offset(box.size.width, box.size.height + 6))
        : const Offset(480, 72);

    final info = (store.peerInfo?.peerId == msg.peerId)
        ? store.peerInfo
        : store.profileFor(msg.peerId);
    DialogItem? dialog;
    for (final d in store.dialogs) {
      if (d.peerId == msg.peerId) {
        dialog = d;
        break;
      }
    }
    final peerKind = info?.peerKind ?? dialog?.peerKind ?? '';
    final isSavedMessages = msg.peerId == store.session.selfId;
    final isPrivateChat = peerKind == 'user' && !isSavedMessages;
    final isChannel = peerKind == 'channel';
    final admin = (store.chatAdmin?.peerId == msg.peerId)
        ? store.chatAdmin
        : null;
    final canAdminDelete = admin != null &&
        (admin.canBanUsers || admin.canEditInfo || admin.canManageAdmins);
    final canRevoke =
        !isSavedMessages && (msg.isOut || isPrivateChat || canAdminDelete);
    final revokeLabel = isPrivateChat
        ? 'Delete for everyone'
        : (isChannel ? 'Delete for all subscribers' : 'Delete for all members');

    final choice = await showExteraGlassMenu<String>(
      context: context,
      anchorGlobal: anchor,
      palette: p,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: ExteraTypography.fontFamily(config.fontMode),
      width: 230,
      options: <({String value, String label, bool selected, String? icon})>[
        const (
          value: 'me',
          label: 'Delete for me',
          selected: false,
          icon: 'delete',
        ),
        if (canRevoke)
          (
            value: 'all',
            label: revokeLabel,
            selected: false,
            icon: 'delete',
          ),
      ],
    );
    if (!mounted || choice == null) {
      return;
    }
    store.deleteMessage(msg, revoke: choice == 'all');
    store.showToast('Message deleted');
    setState(() {
      _items.removeAt(_index);
      if (_items.isNotEmpty) {
        if (_index >= _items.length) {
          _index = _items.length - 1;
        }
        _quarterTurns = 0;
        _isZoomed = false;
        _transformCtrl.value = Matrix4.identity();
      }
    });
    if (_items.isEmpty) {
      _closeVideoViewerIfNeeded();
      Navigator.of(context).pop();
    } else {
      if (_pageCtrl.hasClients) {
        _pageCtrl.jumpToPage(_index);
      }
      _prefetchCurrent();
      _syncVideoViewerForCurrent();
    }
  }

  void _zoomAt(double factor, Offset focalPoint) {
    final currentScale = _transformCtrl.value.getMaxScaleOnAxis();
    final targetScale = (currentScale * factor).clamp(0.8, 5.0);
    final appliedFactor = targetScale / currentScale;
    if ((appliedFactor - 1.0).abs() < 0.001) {
      return;
    }
    final toFocal = Matrix4.translationValues(
      focalPoint.dx,
      focalPoint.dy,
      0.0,
    );
    final scaleMat = Matrix4.diagonal3Values(appliedFactor, appliedFactor, 1.0);
    final fromFocal = Matrix4.translationValues(
      -focalPoint.dx,
      -focalPoint.dy,
      0.0,
    );
    _transformCtrl.value =
        toFocal * scaleMat * fromFocal * _transformCtrl.value;
  }

  void _zoomBy(double factor) {
    if (_viewportSize.isEmpty) {
      return;
    }
    final focalPoint =
        Offset(_viewportSize.width * 0.5, _viewportSize.height * 0.5);
    final currentScale = _transformCtrl.value.getMaxScaleOnAxis();
    final targetScale = (currentScale * factor).clamp(1.0, 5.0);
    final appliedFactor = targetScale / currentScale;
    if ((appliedFactor - 1.0).abs() < 0.001) {
      return;
    }
    if ((targetScale - 1.0).abs() < 0.02) {
      _animateTransformTo(Matrix4.identity());
      return;
    }
    final toFocal = Matrix4.translationValues(
      focalPoint.dx,
      focalPoint.dy,
      0.0,
    );
    final scaleMat = Matrix4.diagonal3Values(appliedFactor, appliedFactor, 1.0);
    final fromFocal = Matrix4.translationValues(
      -focalPoint.dx,
      -focalPoint.dy,
      0.0,
    );
    _animateTransformTo(toFocal * scaleMat * fromFocal * _transformCtrl.value);
  }

  void _animateTransformTo(Matrix4 target) {
    if (!ExteraMotion.animationsEnabled(context)) {
      _zoomCtrl.stop();
      _transformCtrl.value = target;
      return;
    }
    _zoomAnim = Matrix4Tween(
      begin: _transformCtrl.value.clone(),
      end: target,
    ).animate(
      CurvedAnimation(
        parent: _zoomCtrl,
        curve: ExteraSprings.snappy,
      ),
    );
    _zoomCtrl
      ..reset()
      ..forward();
  }

  void _toggleDoubleTapZoom() {
    final currentScale = _transformCtrl.value.getMaxScaleOnAxis();
    if (currentScale > 1.05) {
      _animateTransformTo(Matrix4.identity());
      return;
    }
    final focal = _doubleTapPos ??
        Offset(_viewportSize.width * 0.5, _viewportSize.height * 0.5);
    const targetScale = 2.5;
    final factor = targetScale / currentScale;
    final toFocal = Matrix4.translationValues(
      focal.dx,
      focal.dy,
      0.0,
    );
    final scaleMat = Matrix4.diagonal3Values(factor, factor, 1.0);
    final fromFocal = Matrix4.translationValues(
      -focal.dx,
      -focal.dy,
      0.0,
    );
    _animateTransformTo(toFocal * scaleMat * fromFocal * _transformCtrl.value);
  }

  void _resetZoom() {
    _animateTransformTo(Matrix4.identity());
  }

  void _onVerticalSwipeStart() {
    _swipeReturnCtrl.stop();
  }

  void _onVerticalSwipeUpdate(DragUpdateDetails details) {
    if (_transformCtrl.value.getMaxScaleOnAxis() > 1.05) {
      return;
    }
    final raw = _dismissDragY + details.delta.dy;
    final absRaw = raw.abs();
    final resisted =
        raw.sign * 220.0 * (1.0 - math.exp(-absRaw / 220.0));
    setState(() => _dismissDragY = resisted);
  }

  void _onVerticalSwipeEnd(DragEndDetails details) {
    if (_isZoomed) {
      return;
    }
    final velocityY = details.velocity.pixelsPerSecond.dy;
    if (_dismissDragY.abs() >= 110.0 || velocityY.abs() >= 650.0) {
      Navigator.of(context).pop();
      return;
    }
    if (!ExteraMotion.animationsEnabled(context)) {
      setState(() => _dismissDragY = 0.0);
      return;
    }
    final sim = SpringSimulation(
      const SpringDescription(mass: 1.0, stiffness: 360.0, damping: 28.0),
      _dismissDragY,
      0.0,
      velocityY,
    );
    _swipeReturnCtrl.animateWith(sim);
  }

  double _nextSpeed(double speed) {
    if (speed < 1.25) return 1.5;
    if (speed < 1.75) return 2.0;
    return 1.0;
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
    if (key == LogicalKeyboardKey.space &&
        event is KeyDownEvent &&
        _isStreamingVideo(_current)) {
      widget.store.videoViewerControl('toggle');
      return KeyEventResult.handled;
    }
    if (_isStreamingVideo(_current)) {
      final vs = widget.store.videoViewerStateNotifier.value;
      final durMs =
          vs.durationMs > 0 ? vs.durationMs : _current.durationMs;
      if (key == LogicalKeyboardKey.keyJ) {
        final target = math.max(0, vs.positionMs - 10000);
        widget.store.videoViewerControl('seek_ms', target.toDouble());
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyL) {
        final target = durMs > 0
            ? math.min(durMs, vs.positionMs + 10000)
            : vs.positionMs + 10000;
        widget.store.videoViewerControl('seek_ms', target.toDouble());
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        final nextVol = (vs.volume + 0.1).clamp(0.0, 1.0);
        if (nextVol > 0.05) _lastNonZeroVolume = nextVol;
        widget.store.videoViewerControl('volume', nextVol);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        final nextVol = (vs.volume - 0.1).clamp(0.0, 1.0);
        if (nextVol > 0.05) _lastNonZeroVolume = nextVol;
        widget.store.videoViewerControl('volume', nextVol);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyM && event is KeyDownEvent) {
        if (vs.volume <= 0.01) {
          widget.store.videoViewerControl(
            'volume',
            _lastNonZeroVolume > 0.05 ? _lastNonZeroVolume : 1.0,
          );
        } else {
          _lastNonZeroVolume = vs.volume;
          widget.store.videoViewerControl('volume', 0.0);
        }
        return KeyEventResult.handled;
      }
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
    if (key == LogicalKeyboardKey.keyR && event is KeyDownEvent) {
      _rotate90();
      return KeyEventResult.handled;
    }
    final isPrimaryModifier = HardwareKeyboard.instance.isControlPressed ||
        (Platform.isMacOS && HardwareKeyboard.instance.isMetaPressed);
    if (isPrimaryModifier &&
        key == LogicalKeyboardKey.keyC &&
        event is KeyDownEvent) {
      _copyCurrentImage();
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
                    Positioned.fill(
                      child: Listener(
                        onPointerSignal: (signal) {
                          if (signal is PointerScrollEvent &&
                              signal.scrollDelta.dy != 0) {
                            final factor =
                                signal.scrollDelta.dy < 0 ? 1.15 : 0.87;
                            _zoomAt(factor, signal.localPosition);
                          }
                        },
                        child: PageView.builder(
                          controller: _pageCtrl,
                          physics: _isZoomed || _items.length <= 1
                              ? const NeverScrollableScrollPhysics()
                              : const PageScrollPhysics(),
                          itemCount: _items.length,
                          onPageChanged: (page) =>
                              _selectIndex(page, fromPageView: true),
                          itemBuilder: (context, pageIdx) {
                            final item = _items[pageIdx];
                            final isCurrentPage = pageIdx == _index;
                            final itemIsVideo = _isStreamingVideo(item);
                            final itemMediaKey = item.mediaType != 'photo'
                                ? store.docThumbNotifier(
                                    item.peerId,
                                    item.msgId,
                                  )
                                : store.photoNotifier(item.peerId, item.msgId);

                            Widget pageMedia = ValueListenableBuilder<int>(
                              valueListenable: itemMediaKey,
                              builder: (context, _, __) {
                                final latestFull = item.mediaType == 'photo'
                                    ? store.photoFor(
                                        item.peerId,
                                        item.msgId,
                                        fullSize: true,
                                      )
                                    : null;
                                final latestThumb = item.mediaType != 'photo'
                                    ? store.docThumbFor(item.peerId, item.msgId)
                                    : store.photoFor(
                                        item.peerId,
                                        item.msgId,
                                        fullSize: false,
                                      );
                                final displayBytes = latestFull ?? latestThumb;
                                final isFullPhotoLoading =
                                    item.mediaType == 'photo' &&
                                        latestFull == null;

                                if (itemIsVideo) {
                                  final isRound =
                                      item.mediaType == 'video_note' ||
                                          item.mediaType == 'round';
                                  if (!isCurrentPage) {
                                    return ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        isRound ? 999 : 14,
                                      ),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 960,
                                          maxHeight: 680,
                                        ),
                                        child: displayBytes != null
                                            ? Image.memory(
                                                displayBytes,
                                                fit: BoxFit.contain,
                                                gaplessPlayback: true,
                                              )
                                            : SizedBox(
                                                width: 320,
                                                height: 220,
                                                child: ColoredBox(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.4),
                                                ),
                                              ),
                                      ),
                                    );
                                  }
                                  return ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      isRound ? 999 : 14,
                                    ),
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 960,
                                        maxHeight: 680,
                                      ),
                                      child: ValueListenableBuilder<int>(
                                        valueListenable:
                                            store.streamFrameNotifier('vview'),
                                        builder: (context, _, __) {
                                          final frame =
                                              store.streamFrameFor('vview');
                                          return ValueListenableBuilder<
                                              VideoViewerState>(
                                            valueListenable: store
                                                .videoViewerStateNotifier,
                                            builder: (context, vs, _) {
                                              Widget mediaBody;
                                              if (frame != null) {
                                                mediaBody = RawImage(
                                                  image: frame,
                                                  fit: BoxFit.contain,
                                                  filterQuality:
                                                      FilterQuality.medium,
                                                );
                                              } else if (displayBytes != null) {
                                                mediaBody = Image.memory(
                                                  displayBytes,
                                                  fit: BoxFit.contain,
                                                  gaplessPlayback: true,
                                                );
                                              } else {
                                                mediaBody = SizedBox(
                                                  width: 320,
                                                  height: 220,
                                                  child: ColoredBox(
                                                    color: Colors.black
                                                        .withValues(alpha: 0.4),
                                                  ),
                                                );
                                              }
                                              return Stack(
                                                alignment: Alignment.center,
                                                children: <Widget>[
                                                  mediaBody,
                                                  if (frame == null ||
                                                      vs.buffering)
                                                    GlassSurface(
                                                      palette: p,
                                                      surfaceStyle:
                                                          glassSurfaceStyle,
                                                      outlineStyle:
                                                          outlineStyle,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        999,
                                                      ),
                                                      padding:
                                                          const EdgeInsets.all(
                                                        10,
                                                      ),
                                                      child: ExteraM3Loader(
                                                        color: p.accent,
                                                        size: 26,
                                                        enabled: config
                                                            .newLoadingStyle,
                                                      ),
                                                    ),
                                                  if (vs.error.isNotEmpty)
                                                    Positioned(
                                                      bottom: 12,
                                                      child: GlassSurface(
                                                        palette: p,
                                                        surfaceStyle:
                                                            glassSurfaceStyle,
                                                        outlineStyle:
                                                            outlineStyle,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(
                                                          12,
                                                        ),
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 12,
                                                          vertical: 6,
                                                        ),
                                                        child: Text(
                                                          vs.error,
                                                          style: TextStyle(
                                                            color: p.danger,
                                                            fontSize: 12,
                                                            fontFamily:
                                                                fontFamily,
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

                                if (item.mediaType == 'gif' ||
                                    item.mediaType == 'sticker_tgs' ||
                                    item.mediaType == 'sticker_webm') {
                                  return ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 640,
                                        maxHeight: 640,
                                      ),
                                      child: AnimatedMediaFrame(
                                        store: store,
                                        streamKey:
                                            'lb:${item.peerId}:${item.msgId}',
                                        peerId: item.peerId,
                                        msgId: item.msgId,
                                        targetSize: 640,
                                        loop: true,
                                        enabled: isCurrentPage,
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
                                        borderRadius: BorderRadius.circular(14),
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
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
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
                                    if (item.mediaLabel.isNotEmpty) ...<Widget>[
                                      const SizedBox(height: 12),
                                      Text(
                                        item.mediaLabel,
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
                            );

                            if (isCurrentPage && _quarterTurns != 0) {
                              pageMedia = RotatedBox(
                                quarterTurns: _quarterTurns,
                                child: pageMedia,
                              );
                            }

                            return InteractiveViewer(
                              transformationController:
                                  isCurrentPage ? _transformCtrl : null,
                              minScale: 0.8,
                              maxScale: 5.0,
                              panEnabled: isCurrentPage && _isZoomed,
                              scaleEnabled: isCurrentPage,
                              boundaryMargin: const EdgeInsets.all(240),
                              onInteractionEnd: (_) {
                                if (isCurrentPage &&
                                    _transformCtrl.value.getMaxScaleOnAxis() <
                                        0.99) {
                                  _animateTransformTo(Matrix4.identity());
                                }
                              },
                              child: SizedBox(
                                width: constraints.maxWidth,
                                height: constraints.maxHeight,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    Positioned.fill(
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => Navigator.of(context).pop(),
                                        child: const SizedBox.expand(),
                                      ),
                                    ),
                                    Center(
                                      child: Transform.translate(
                                        offset: isCurrentPage
                                            ? Offset(0, _dismissDragY)
                                            : Offset.zero,
                                        child: Transform.scale(
                                          scale: isCurrentPage ? dragScale : 1.0,
                                          child: Padding(
                                            padding: EdgeInsets.fromLTRB(
                                              76,
                                              80,
                                              76,
                                              math.max(
                                                84.0,
                                                28.0 + bottomPadding,
                                              ),
                                            ),
                                            child: GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onTap: itemIsVideo && isCurrentPage
                                                  ? () => store
                                                      .videoViewerControl(
                                                        'toggle',
                                                      )
                                                  : () {},
                                              onDoubleTapDown: isCurrentPage
                                                  ? (d) => _doubleTapPos =
                                                      d.localPosition
                                                  : null,
                                              onDoubleTap: isCurrentPage
                                                  ? _toggleDoubleTapZoom
                                                  : null,
                                              onVerticalDragStart:
                                                  (!isCurrentPage || _isZoomed)
                                                      ? null
                                                      : (_) =>
                                                          _onVerticalSwipeStart(),
                                              onVerticalDragUpdate:
                                                  (!isCurrentPage || _isZoomed)
                                                      ? null
                                                      : _onVerticalSwipeUpdate,
                                              onVerticalDragEnd:
                                                  (!isCurrentPage || _isZoomed)
                                                      ? null
                                                      : _onVerticalSwipeEnd,
                                              onVerticalDragCancel:
                                                  (!isCurrentPage || _isZoomed)
                                                      ? null
                                                      : () {
                                                          if (mounted) {
                                                            setState(() =>
                                                                _dismissDragY =
                                                                    0.0);
                                                          }
                                                        },
                                              child: pageMedia,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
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
                                Flexible(
                                  flex: 0,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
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
                                          customIcon: _RotateIcon(
                                            size: 18,
                                            color: p.textSecondary,
                                          ),
                                          hoverCustomIcon: _RotateIcon(
                                            size: 18,
                                            color: p.textPrimary,
                                          ),
                                          tooltip: 'Rotate 90° (R)',
                                          onTap: _rotate90,
                                        ),
                                        const SizedBox(width: 4),
                                        _ViewerIconButton(
                                          palette: p,
                                          icon: 'chat_bubble',
                                          tooltip: 'Show in chat',
                                          onTap: () {
                                            Navigator.of(context).pop();
                                            if (msg.peerId != 0 &&
                                                msg.msgId != 0) {
                                              store.jumpToMessage(
                                                msg.peerId,
                                                msg.msgId,
                                              );
                                            }
                                          },
                                        ),
                                        const SizedBox(width: 4),
                                        _ViewerIconButton(
                                          palette: p,
                                          icon: 'copy',
                                          tooltip: 'Copy image (Ctrl+C)',
                                          onTap: _copyCurrentImage,
                                        ),
                                        const SizedBox(width: 4),
                                        _ViewerIconButton(
                                          palette: p,
                                          icon: 'forward',
                                          tooltip: 'Forward',
                                          onTap: () => showForwardPickerDialog(
                                            context,
                                            store,
                                            msg,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        _ViewerIconButton(
                                          palette: p,
                                          icon: 'download',
                                          tooltip: 'Save / Download',
                                          onTap: () {
                                            store.downloadMedia(msg);
                                            store.saveMediaToDownloads(msg);
                                          },
                                        ),
                                        if (_items.length > 1) ...<Widget>[
                                          const SizedBox(width: 4),
                                          _SaveAllPillButton(
                                            palette: p,
                                            fontFamily: fontFamily,
                                            count: _items.length,
                                            onTap: _saveAllMedia,
                                          ),
                                        ],
                                        const SizedBox(width: 4),
                                        Builder(
                                          key: _deleteBtnKey,
                                          builder: (btnCtx) => _ViewerIconButton(
                                            palette: p,
                                            icon: 'delete',
                                            tooltip: 'Delete',
                                            onTap: () =>
                                                _confirmDeleteCurrent(btnCtx),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        _ViewerIconButton(
                                          palette: p,
                                          icon: 'close',
                                          tooltip: 'Close (Esc)',
                                          onTap: () =>
                                              Navigator.of(context).pop(),
                                        ),
                                      ],
                                    ),
                                  ),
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
                    if (msg.text.isNotEmpty || isVideoMsg || hasStrip)
                      Positioned(
                        bottom: 16,
                        left: 20,
                        right: 20,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (msg.text.isNotEmpty)
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 640,
                                  maxHeight: 112,
                                ),
                                child: GlassSurface(
                                  palette: p,
                                  surfaceStyle: glassSurfaceStyle,
                                  outlineStyle: outlineStyle,
                                  borderRadius: BorderRadius.circular(16),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                  child: SingleChildScrollView(
                                    child: SelectableText.rich(
                                      _buildCaptionForMessage(
                                        msg,
                                        p,
                                        fontFamily,
                                      ),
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
                            if (isVideoMsg) ...<Widget>[
                              if (msg.text.isNotEmpty)
                                const SizedBox(height: 8),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 640,
                                ),
                                child: ValueListenableBuilder<VideoViewerState>(
                                  valueListenable:
                                      store.videoViewerStateNotifier,
                                  builder: (context, vs, _) {
                                    return _VideoControlsBar(
                                      palette: p,
                                      surfaceStyle: glassSurfaceStyle,
                                      outlineStyle: outlineStyle,
                                      fontFamily: fontFamily,
                                      state: vs,
                                      fallbackDurationMs: msg.durationMs,
                                      onTogglePlay: () =>
                                          store.videoViewerControl('toggle'),
                                      onSeekMs: (ms) =>
                                          store.videoViewerControl(
                                        'seek_ms',
                                        ms.toDouble(),
                                      ),
                                      onToggleMute: () {
                                        if (vs.volume <= 0.01) {
                                          final target = _lastNonZeroVolume >
                                                  0.05
                                              ? _lastNonZeroVolume
                                              : 1.0;
                                          store.videoViewerControl(
                                            'volume',
                                            target,
                                          );
                                        } else {
                                          _lastNonZeroVolume = vs.volume;
                                          store.videoViewerControl(
                                            'volume',
                                            0.0,
                                          );
                                        }
                                      },
                                      onVolumeChanged: (v) {
                                        if (v > 0.05) {
                                          _lastNonZeroVolume = v;
                                        }
                                        store.videoViewerControl('volume', v);
                                      },
                                      onCycleSpeed: () =>
                                          store.videoViewerControl(
                                        'speed',
                                        _nextSpeed(vs.speed),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                            if (hasStrip) ...<Widget>[
                              if (msg.text.isNotEmpty || isVideoMsg)
                                const SizedBox(height: 8),
                              _ViewerThumbStrip(
                                store: store,
                                palette: p,
                                surfaceStyle: glassSurfaceStyle,
                                outlineStyle: outlineStyle,
                                items: _items,
                                activeIndex: _index,
                                onSelect: _selectIndex,
                              ),
                            ],
                          ],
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

class _SaveAllPillButton extends StatefulWidget {
  const _SaveAllPillButton({
    required this.palette,
    required this.fontFamily,
    required this.count,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final int count;
  final VoidCallback onTap;

  @override
  State<_SaveAllPillButton> createState() => _SaveAllPillButtonState();
}

class _SaveAllPillButtonState extends State<_SaveAllPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: 'Save all ${widget.count} items to folder',
      child: ExteraSpringTap(
        pressScale: 0.94,
        onTap: widget.onTap,
        onHoverChanged: (h) => setState(() => _hovered = h),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: _hovered ? p.accent.withValues(alpha: 0.22) : p.accentSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('save', size: 14, color: p.accent),
              const SizedBox(width: 5),
              Text(
                'Save All',
                style: TextStyle(
                  color: p.accent,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ViewerIconButton extends StatefulWidget {
  const _ViewerIconButton({
    required this.palette,
    this.icon,
    this.customIcon,
    this.hoverCustomIcon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? icon;
  final Widget? customIcon;
  final Widget? hoverCustomIcon;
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
    final iconWidget = widget.customIcon != null
        ? (_hovered ? (widget.hoverCustomIcon ?? widget.customIcon!) : widget.customIcon!)
        : SolarIcon(
            widget.icon ?? 'more',
            size: 18,
            color: _hovered ? p.textPrimary : p.textSecondary,
          );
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
            child: iconWidget,
          ),
        ),
      ),
    );
  }
}

class _RotateIcon extends StatelessWidget {
  const _RotateIcon({
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _RotateIconPainter(color),
    );
  }
}

class _RotateIconPainter extends CustomPainter {
  const _RotateIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final rect = Rect.fromLTWH(
      size.width * 0.16,
      size.height * 0.18,
      size.width * 0.68,
      size.height * 0.68,
    );
    canvas.drawArc(rect, -math.pi * 0.18, math.pi * 1.48, false, paint);

    final tipX = size.width * 0.78;
    final tipY = size.height * 0.34;
    final arrow = Path()
      ..moveTo(tipX - size.width * 0.16, tipY + size.height * 0.02)
      ..lineTo(tipX, tipY)
      ..lineTo(tipX + size.width * 0.02, tipY - size.height * 0.16);
    canvas.drawPath(arrow, paint);
  }

  @override
  bool shouldRepaint(covariant _RotateIconPainter oldDelegate) {
    return oldDelegate.color != color;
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

TextSpan _buildCaptionSpan(
  ChatMessage msg,
  ExteraPalette p,
  String? fontFamily, {
  ChatStore? store,
  List<TapGestureRecognizer>? recognizersOut,
  ValueChanged<String>? onOpenUrl,
  ValueChanged<String>? onHashtagTap,
}) {
  final text = msg.text;
  final baseStyle = TextStyle(
    color: p.textPrimary,
    fontSize: 13.5,
    height: 1.38,
    fontFamily: fontFamily,
    fontFamilyFallback: ExteraTypography.fallbackChain,
  );
  if (text.isEmpty) {
    return const TextSpan(text: '');
  }
  if (msg.entities.isEmpty) {
    return TextSpan(
      children: buildAppleEmojiSpans(text, style: baseStyle),
    );
  }
  final len = text.length;
  final customEmojiRanges = <({int start, int end, int docId})>[];
  final boundaries = <int>{0, len};
  for (final e in msg.entities) {
    final s = e.offset.clamp(0, len);
    final end = (e.offset + e.length).clamp(0, len);
    if (s >= end) continue;
    boundaries.add(s);
    boundaries.add(end);
    if (e.type == 'custom_emoji' && store != null) {
      final docId = int.tryParse(e.data) ?? 0;
      if (docId != 0) {
        customEmojiRanges.add((start: s, end: end, docId: docId));
      }
    }
  }
  final pts = boundaries.toList()..sort();
  final spans = <InlineSpan>[];
  var skipUntil = 0;
  for (var i = 0; i < pts.length - 1; i++) {
    final a = pts[i];
    final b = pts[i + 1];
    if (a >= b || a < skipUntil) continue;
    ({int start, int end, int docId})? customMatch;
    for (final c in customEmojiRanges) {
      if (c.start == a) {
        customMatch = c;
        break;
      }
    }
    if (customMatch != null && store != null) {
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: AnimatedCustomEmoji(
              store: store,
              docId: customMatch.docId,
              size: 17,
            ),
          ),
        ),
      );
      skipUntil = customMatch.end;
      continue;
    }

    var bold = false;
    var italic = false;
    var underline = false;
    var strike = false;
    var code = false;
    var link = false;
    String? urlTarget;
    String? hashtagTarget;
    for (final e in msg.entities) {
      if (e.offset <= a && (e.offset + e.length) >= b) {
        switch (e.type) {
          case 'bold':
            bold = true;
            break;
          case 'italic':
            italic = true;
            break;
          case 'underline':
            underline = true;
            break;
          case 'strike':
            strike = true;
            break;
          case 'code':
          case 'pre':
            code = true;
            break;
          case 'url':
            link = true;
            final raw = text.substring(
              e.offset.clamp(0, len),
              (e.offset + e.length).clamp(0, len),
            );
            urlTarget = raw.contains('://') ? raw : 'https://$raw';
            break;
          case 'text_url':
          case 'custom_url':
            link = true;
            if (e.data.isNotEmpty) {
              urlTarget = e.data;
            }
            break;
          case 'mention':
            link = true;
            final raw = text.substring(
              e.offset.clamp(0, len),
              (e.offset + e.length).clamp(0, len),
            ).trim();
            final handle = raw.startsWith('@') ? raw.substring(1) : raw;
            if (handle.isNotEmpty) {
              urlTarget = 'https://t.me/$handle';
            }
            break;
          case 'hashtag':
            link = true;
            hashtagTarget = text.substring(
              e.offset.clamp(0, len),
              (e.offset + e.length).clamp(0, len),
            ).trim();
            break;
        }
      }
    }
    final decs = <TextDecoration>[
      if (underline || link) TextDecoration.underline,
      if (strike) TextDecoration.lineThrough,
    ];
    final segStyle = baseStyle.copyWith(
      color: link ? p.accent : p.textPrimary,
      fontWeight: bold ? FontWeight.w700 : null,
      fontStyle: italic ? FontStyle.italic : null,
      fontFamily: code ? 'monospace' : fontFamily,
      decoration: decs.isEmpty ? null : TextDecoration.combine(decs),
    );
    final chunk = text.substring(a, b);
    if (link && ((urlTarget != null && onOpenUrl != null) || (hashtagTarget != null && onHashtagTap != null))) {
      final rec = TapGestureRecognizer()
        ..onTap = () {
          if (urlTarget != null && onOpenUrl != null) {
            onOpenUrl(urlTarget);
          } else if (hashtagTarget != null && onHashtagTap != null) {
            onHashtagTap(hashtagTarget);
          }
        };
      recognizersOut?.add(rec);
      spans.add(
        TextSpan(
          text: chunk,
          style: segStyle,
          recognizer: rec,
        ),
      );
    } else if (code) {
      spans.add(TextSpan(text: chunk, style: segStyle));
    } else {
      spans.addAll(buildAppleEmojiSpans(chunk, style: segStyle));
    }
  }
  return TextSpan(children: spans);
}

class _VideoControlsBar extends StatelessWidget {
  const _VideoControlsBar({
    required this.palette,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.fontFamily,
    required this.state,
    required this.fallbackDurationMs,
    required this.onTogglePlay,
    required this.onSeekMs,
    required this.onToggleMute,
    required this.onVolumeChanged,
    required this.onCycleSpeed,
  });

  final ExteraPalette palette;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final String? fontFamily;
  final VideoViewerState state;
  final int fallbackDurationMs;
  final VoidCallback onTogglePlay;
  final ValueChanged<int> onSeekMs;
  final VoidCallback onToggleMute;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onCycleSpeed;

  String _speedLabel(double speed) {
    if ((speed - 1.5).abs() < 0.1) return '1.5x';
    if ((speed - 2.0).abs() < 0.1) return '2x';
    return '1x';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final durMs =
        state.durationMs > 0 ? state.durationMs : fallbackDurationMs;
    final posMs = durMs > 0
        ? state.positionMs.clamp(0, durMs)
        : math.max(0, state.positionMs);
    final progress01 = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;
    final isPlaying = state.playing && !state.paused && !state.stopped;
    final isMuted = state.muted || state.volume <= 0.01;

    return GlassSurface(
      palette: p,
      surfaceStyle: surfaceStyle,
      outlineStyle: outlineStyle,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        children: <Widget>[
          _ViewerIconButton(
            palette: p,
            icon: isPlaying ? 'pause' : 'play',
            tooltip: isPlaying ? 'Pause (Space)' : 'Play (Space)',
            onTap: onTogglePlay,
          ),
          const SizedBox(width: 8),
          Text(
            '${formatMediaDurationMs(posMs)} / ${formatMediaDurationMs(durMs)}',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 11.8,
              fontWeight: FontWeight.w500,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                void seekAt(double dx) {
                  if (durMs <= 0 || w <= 0) return;
                  final ratio = (dx / w).clamp(0.0, 1.0);
                  onSeekMs((durMs * ratio).round());
                }

                return MouseRegion(
                  cursor: durMs > 0
                      ? SystemMouseCursors.click
                      : MouseCursor.defer,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => seekAt(d.localPosition.dx),
                    onHorizontalDragUpdate: (d) => seekAt(d.localPosition.dx),
                    child: SizedBox(
                      height: 22,
                      child: Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            height: 4,
                            color: p.textSecondary.withValues(alpha: 0.28),
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: progress01,
                              heightFactor: 1.0,
                              child: ColoredBox(color: p.accent),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          _ViewerIconButton(
            palette: p,
            icon: isMuted ? 'mute' : 'unmute',
            tooltip: isMuted ? 'Unmute' : 'Mute',
            onTap: onToggleMute,
          ),
          SizedBox(
            width: 68,
            child: ExteraM3Slider(
              palette: p,
              value: isMuted ? 0.0 : state.volume.clamp(0.0, 1.0),
              min: 0.0,
              max: 1.0,
              onChanged: onVolumeChanged,
            ),
          ),
          const SizedBox(width: 6),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Tooltip(
              message: 'Playback speed',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onCycleSpeed,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _speedLabel(state.speed),
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewerThumbStrip extends StatefulWidget {
  const _ViewerThumbStrip({
    required this.store,
    required this.palette,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.items,
    required this.activeIndex,
    required this.onSelect,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final List<ChatMessage> items;
  final int activeIndex;
  final ValueChanged<int> onSelect;

  @override
  State<_ViewerThumbStrip> createState() => _ViewerThumbStripState();
}

class _ViewerThumbStripState extends State<_ViewerThumbStrip> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollActiveIntoView(animate: false));
  }

  @override
  void didUpdateWidget(covariant _ViewerThumbStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndex != widget.activeIndex ||
        oldWidget.items.length != widget.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollActiveIntoView(animate: true));
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollActiveIntoView({required bool animate}) {
    if (!mounted || !_scrollCtrl.hasClients) {
      return;
    }
    const stride = 50.0; // 44px thumb + 6px gap
    final viewport = _scrollCtrl.position.viewportDimension;
    final desired = (widget.activeIndex * stride + 22.0) - viewport * 0.5;
    final clamped = desired.clamp(0.0, _scrollCtrl.position.maxScrollExtent);
    if (animate) {
      _scrollCtrl.animateTo(
        clamped,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollCtrl.jumpTo(clamped);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final maxStripW = math.min(640.0, widget.items.length * 52.0 + 16.0);
    return GlassSurface(
      palette: p,
      surfaceStyle: widget.surfaceStyle,
      outlineStyle: widget.outlineStyle,
      borderRadius: BorderRadius.circular(14),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: SizedBox(
        width: maxStripW,
        height: 44,
        child: ListView.separated(
          controller: _scrollCtrl,
          scrollDirection: Axis.horizontal,
          itemCount: widget.items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (context, i) {
            final item = widget.items[i];
            final selected = i == widget.activeIndex;
            final isPhoto = item.mediaType == 'photo';
            final listenable = isPhoto
                ? widget.store.photoNotifier(item.peerId, item.msgId)
                : widget.store.docThumbNotifier(item.peerId, item.msgId);
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onSelect(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: selected ? p.accent : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: ValueListenableBuilder<int>(
                      valueListenable: listenable,
                      builder: (context, _, __) {
                        final bytes = isPhoto
                            ? widget.store.photoFor(item.peerId, item.msgId)
                            : widget.store.docThumbFor(item.peerId, item.msgId);
                        if (bytes != null) {
                          return Image.memory(
                            bytes,
                            fit: BoxFit.cover,
                            cacheWidth: 96,
                            gaplessPlayback: true,
                          );
                        }
                        return ColoredBox(
                          color: p.hoverRow,
                          child: Center(
                            child: SolarIcon(
                              item.mediaType == 'video' ? 'video' : 'photo',
                              size: 16,
                              color: p.textSecondary,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

