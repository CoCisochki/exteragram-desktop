part of '../media_viewer_dialog.dart';

extension _MediaViewerActions on _MediaViewerDialogState {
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
    final entitiesFp = Object.hashAll(
      msg.entities.map((e) => Object.hash(e.type, e.offset, e.length, e.data)),
    );
    final key =
        '${msg.peerId}:${msg.msgId}:${msg.editDate}:${msg.text.length}:$entitiesFp:${msg.text}:${p.accent.toARGB32()}:${p.textPrimary.toARGB32()}:$fontFamily';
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
      onMentionTap: (handle) {
        widget.store.resolveUsernameInfo(handle);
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

  List<ChatMessage> _resolveGallery() {
    final provided = widget.galleryMessages;
    if (provided != null && provided.isNotEmpty) {
      return List<ChatMessage>.of(provided);
    }
    final filtered = widget.store.messages
        .where(_MediaViewerDialogState._isViewableMedia)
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

  void _closeVideoViewerIfNeeded() {
    if (_vviewOpen) {
      widget.store.videoViewerControl('close');
      _vviewOpen = false;
    }
  }

  void _syncVideoViewerForCurrent() {
    _closeVideoViewerIfNeeded();
    final msg = _current;
    if (_MediaViewerDialogState._isStreamingVideo(msg)) {
      _vviewOpen = true;
      widget.store.videoViewerOpen(msg.peerId, msg.msgId, 0);
      if (widget.store.config.preferOriginalQuality) {
        widget.store.downloadMedia(msg);
      }
    }
  }

  void _onTransformChanged() {
    final zoomed = _transformCtrl.value.getMaxScaleOnAxis() > 1.05;
    if (zoomed != _isZoomed && mounted) {
      _setState(() => _isZoomed = zoomed);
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
    _setState(() {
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
    _setState(() => _quarterTurns = (_quarterTurns + 1) % 4);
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
    ui.Codec? codec;
    ui.FrameInfo? frame;
    try {
      codec = await ui.instantiateImageCodec(raw);
      frame = await codec.getNextFrame();
      final data =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } on Object {
      return null;
    } finally {
      frame?.image.dispose();
      codec?.dispose();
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
          final res = await Process.run(
            'powershell',
            const <String>[
              '-NoProfile',
              '-NonInteractive',
              '-STA',
              '-WindowStyle',
              'Hidden',
              '-Command',
              r'Add-Type -AssemblyName System.Windows.Forms; '
                  r'Add-Type -AssemblyName System.Drawing; '
                  r'$img = [System.Drawing.Image]::FromFile($env:EXTERA_CLIP_PATH); '
                  r'try { [System.Windows.Forms.Clipboard]::SetImage($img) } '
                  r'finally { $img.Dispose() }',
            ],
            environment: <String, String>{'EXTERA_CLIP_PATH': tmp.path},
          );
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
    final canAdminDelete = admin != null && admin.canDeleteMessages;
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
    _setState(() {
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
}
