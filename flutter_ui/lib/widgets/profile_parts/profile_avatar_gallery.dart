part of '../profile_modal.dart';

Future<void> showPeerAvatarGallery(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
  required int colorIndex,
  required String initials,
  required bool hasAvatar,
  required bool isSelf,
  required double avatarCorners,
  int dcId = 0,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close avatar gallery',
    barrierColor: const Color(0xE605070B),
    builder: (_) => _PeerAvatarGalleryDialog(
      store: store,
      peerId: peerId,
      title: title,
      colorIndex: colorIndex,
      initials: initials,
      hasAvatar: hasAvatar,
      isSelf: isSelf,
      avatarCorners: avatarCorners,
      dcId: dcId,
    ),
  );
}

class _PeerAvatarGalleryDialog extends StatefulWidget {
  const _PeerAvatarGalleryDialog({
    required this.store,
    required this.peerId,
    required this.title,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.isSelf,
    required this.avatarCorners,
    this.dcId = 0,
  });

  final ChatStore store;
  final int peerId;
  final String title;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isSelf;
  final double avatarCorners;
  final int dcId;

  @override
  State<_PeerAvatarGalleryDialog> createState() =>
      _PeerAvatarGalleryDialogState();
}

class _PeerAvatarGalleryDialogState extends State<_PeerAvatarGalleryDialog> {
  final PageController _pageCtrl = PageController();
  final ScrollController _stripCtrl = ScrollController();
  final GlobalKey _menuKey = GlobalKey();
  int _index = 0;
  int _pickSeq = 0;
  StreamSubscription<BridgeJsonEvent>? _pickSub;

  @override
  void initState() {
    super.initState();
    widget.store.loadPeerPhotos(widget.peerId);
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  @override
  void dispose() {
    _pickSub?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleKey);
    _pageCtrl.dispose();
    _stripCtrl.dispose();
    super.dispose();
  }

  bool _handleKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) {
      return false;
    }
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) {
      return false;
    }
    final photos = widget.store.peerPhotosFor(widget.peerId);
    final total = photos.isEmpty ? 1 : photos.length;
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft && _index > 0) {
      _goToPage(_index - 1);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight &&
        _index < total - 1) {
      _goToPage(_index + 1);
      return true;
    }
    return false;
  }

  void _goToPage(int page) {
    if (!_pageCtrl.hasClients) {
      return;
    }
    _pageCtrl.animateToPage(
      page,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
    _syncStripToIndex(page);
  }

  void _syncStripToIndex(int idx) {
    if (!_stripCtrl.hasClients) {
      return;
    }
    final itemExtent = 50.0;
    final viewportW = _stripCtrl.position.viewportDimension;
    final target = (idx * itemExtent - (viewportW - 44.0) * 0.5)
        .clamp(0.0, _stripCtrl.position.maxScrollExtent);
    _stripCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  String _formatPhotoDate(int unixSec) {
    if (unixSec <= 0) {
      return 'Profile photo';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    const months = <String>[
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
    final m = months[(dt.month - 1).clamp(0, 11)];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$m ${dt.day}, ${dt.year} at $hh:$mm';
  }

  Future<Uint8List?> _encodePng(Uint8List raw) async {
    try {
      final codec = await ui.instantiateImageCodec(raw);
      final frame = await codec.getNextFrame();
      final bd =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      return bd?.buffer.asUint8List();
    } on Object {
      return null;
    }
  }

  Future<bool> _pipeBytesToCommand(
    String cmd,
    List<String> args,
    Uint8List bytes,
  ) async {
    try {
      final proc = await Process.start(cmd, args);
      proc.stdin.add(bytes);
      await proc.stdin.close();
      return (await proc.exitCode) == 0;
    } on Object {
      return false;
    }
  }

  Future<void> _copyPhotoBytes(Uint8List? raw) async {
    if (raw == null || raw.isEmpty) {
      widget.store.showToast('Photo not loaded yet');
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
          'extera_avatar_${DateTime.now().microsecondsSinceEpoch}.png',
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
        if (tmp != null && tmp.existsSync()) {
          unawaited(tmp.delete().catchError((_) => tmp!));
        }
      }
    }
    widget.store.showToast(
      ok ? 'Photo copied to clipboard' : 'Failed to copy photo',
    );
  }

  Future<void> _saveCurrentBytes(Uint8List? bytes, int photoId) async {
    if (bytes == null || bytes.isEmpty) {
      widget.store.showToast('Photo not loaded yet');
      return;
    }
    final suggested = 'avatar_${widget.peerId}_$photoId.jpg';
    if (!widget.store.coreSettings.askDownloadPath) {
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          '';
      if (home.isNotEmpty) {
        final dlDir = Directory('$home${Platform.pathSeparator}Downloads');
        if (dlDir.existsSync()) {
          final file = File('${dlDir.path}${Platform.pathSeparator}$suggested');
          await file.writeAsBytes(bytes, flush: true);
          widget.store.showToast('Saved to Downloads');
          return;
        }
      }
    }
    final reqId = DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;
    late final VoidCallback listener;
    Timer? timeout;
    listener = () async {
      final payload = widget.store.savePathPickedNotifier.value;
      if (payload == null) {
        return;
      }
      final pickedId = (payload['requestId'] as num?)?.toInt() ?? -1;
      if (pickedId != reqId) {
        return;
      }
      widget.store.savePathPickedNotifier.removeListener(listener);
      timeout?.cancel();
      final destPath = (payload['path'] as String? ?? '').trim();
      if (destPath.isNotEmpty) {
        await File(destPath).writeAsBytes(bytes, flush: true);
        widget.store.showToast('Photo saved');
      }
    };
    timeout = Timer(const Duration(minutes: 5), () {
      widget.store.savePathPickedNotifier.removeListener(listener);
    });
    widget.store.savePathPickedNotifier.addListener(listener);
    widget.store.pickSavePath(reqId, suggestedName: suggested);
  }

  void _shareProfile() {
    final store = widget.store;
    final info = store.profileFor(widget.peerId) ??
        (store.peerInfo?.peerId == widget.peerId ? store.peerInfo : null);
    final rawU = info?.username.trim() ?? '';
    final cleanU = rawU.replaceFirst(RegExp(r'^@+'), '');
    final url = cleanU.isNotEmpty
        ? 'https://t.me/$cleanU'
        : 'tg://user?id=${info?.bareId.isNotEmpty == true ? info!.bareId : widget.peerId}';
    showProfileQrModal(
      context,
      store,
      title: widget.title,
      url: url,
      subtitle: cleanU.isNotEmpty ? '@$cleanU' : null,
      peerId: widget.peerId,
      colorIndex: widget.colorIndex,
    );
  }

  void _uploadNewPhoto() {
    _pickSub?.cancel();
    final reqId = ++_pickSeq;
    _pickSub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'file_picked') {
        return;
      }
      final payloadReqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
      if (payloadReqId != reqId) {
        return;
      }
      _pickSub?.cancel();
      _pickSub = null;
      final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
      final paths = rawPaths.whereType<String>().toList(growable: false);
      if (paths.isNotEmpty) {
        widget.store.uploadProfilePhoto(paths.first);
      }
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: true);
  }

  Future<void> _deletePhoto(PeerPhotoItem photo, int total) async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      title: 'Delete Profile Photo',
      message: 'Remove this profile photo?',
      confirmLabel: 'Delete',
      destructive: true,
      fontFamily: ff,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.deleteProfilePhoto(photo.photoId);
    widget.store.showToast('Profile photo deleted');
    if (total <= 1) {
      Navigator.of(context).pop();
    } else if (_index >= total - 1) {
      setState(() => _index = math.max(0, total - 2));
    }
  }

  void _openGalleryMenu(
    PeerPhotoItem? activePhoto,
    Uint8List? activeBytes,
    int safeIdx,
    int count,
  ) {
    final store = widget.store;
    showAnchoredGlassPopup(
      context,
      store,
      anchorKey: _menuKey,
      width: 214,
      items: <({
        String icon,
        String label,
        bool destructive,
        bool trailingChevron,
        VoidCallback onTap,
      })>[
        (
          icon: 'save',
          label: 'Save to Gallery',
          destructive: false,
          trailingChevron: false,
          onTap: () => _saveCurrentBytes(
            activeBytes,
            activePhoto?.photoId ?? 0,
          ),
        ),
        (
          icon: 'copy',
          label: 'Copy Photo',
          destructive: false,
          trailingChevron: false,
          onTap: () => _copyPhotoBytes(activeBytes),
        ),
        (
          icon: 'share',
          label: 'Share',
          destructive: false,
          trailingChevron: false,
          onTap: _shareProfile,
        ),
        if (widget.isSelf) ...<({
          String icon,
          String label,
          bool destructive,
          bool trailingChevron,
          VoidCallback onTap,
        })>[
          if (activePhoto != null &&
              safeIdx > 0 &&
              !activePhoto.isCurrent &&
              activePhoto.photoId != 0)
            (
              icon: 'check_circle',
              label: 'Set as Main',
              destructive: false,
              trailingChevron: false,
              onTap: () {
                store.setMainProfilePhoto(activePhoto.photoId);
                store.showToast('Main photo updated');
              },
            ),
          (
            icon: 'camera',
            label: 'Upload Photo',
            destructive: false,
            trailingChevron: false,
            onTap: _uploadNewPhoto,
          ),
          if (activePhoto != null && activePhoto.photoId != 0)
            (
              icon: 'delete',
              label: 'Delete',
              destructive: true,
              trailingChevron: false,
              onTap: () => _deletePhoto(activePhoto, count),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.store.peerInfoTick,
        widget.store.peerPhotosTick,
        widget.store.shellTick,
      ]),
      builder: (context, _) {
        final store = widget.store;
        final cfg = store.config;
        final ff = ExteraTypography.fontFamily(cfg.fontMode);
        final photos = store.peerPhotosFor(widget.peerId);
        final count = photos.isEmpty ? 1 : photos.length;
        final safeIdx = _index.clamp(0, count - 1);
        final activePhoto = photos.isNotEmpty ? photos[safeIdx] : null;
        final activeBytes = activePhoto != null
            ? (store.peerPhotoBytesFor(widget.peerId, activePhoto.photoId) ??
                (activePhoto.isCurrent
                    ? store.avatarFor(
                        widget.peerId,
                        hasAvatar: widget.hasAvatar,
                      )
                    : null))
            : store.avatarFor(widget.peerId, hasAvatar: widget.hasAvatar);
        final resolvedInfo = store.profileFor(widget.peerId) ??
            (store.peerInfo?.peerId == widget.peerId ? store.peerInfo : null);
        final resolvedDcId =
            widget.dcId > 0 ? widget.dcId : (resolvedInfo?.dcId ?? 0);
        final dateLabel = activePhoto != null
            ? _formatPhotoDate(activePhoto.date)
            : 'Profile photo';
        final subtitle = resolvedDcId > 0
            ? '$dateLabel, DC$resolvedDcId'
            : dateLabel;

        return Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).pop(),
                  child: const SizedBox.expand(),
                ),
                PageView.builder(
                  controller: _pageCtrl,
                  itemCount: count,
                  onPageChanged: (i) {
                    setState(() => _index = i);
                    _syncStripToIndex(i);
                  },
                  itemBuilder: (context, idx) {
                    final item = photos.isNotEmpty ? photos[idx] : null;
                    return Center(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          68,
                          84,
                          68,
                          photos.length > 1 ? 94 : 64,
                        ),
                        child: InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 4.0,
                          child: item != null
                              ? ValueListenableBuilder<int>(
                                  valueListenable: store.peerPhotoNotifier(
                                    widget.peerId,
                                    item.photoId,
                                  ),
                                  builder: (context, _, __) {
                                    final bytes = store.peerPhotoBytesFor(
                                          widget.peerId,
                                          item.photoId,
                                        ) ??
                                        (item.isCurrent
                                            ? store.avatarFor(
                                                widget.peerId,
                                                hasAvatar: widget.hasAvatar,
                                              )
                                            : null);
                                    if (bytes != null) {
                                      return ClipRRect(
                                        borderRadius: BorderRadius.circular(18),
                                        child: Image.memory(
                                          bytes,
                                          cacheWidth: 1024,
                                          fit: BoxFit.contain,
                                          filterQuality: FilterQuality.high,
                                          gaplessPlayback: true,
                                        ),
                                      );
                                    }
                                    return PeerAvatar(
                                      size: 280,
                                      colorIndex: widget.colorIndex,
                                      initials: widget.initials,
                                      avatarCorners: widget.avatarCorners,
                                    );
                                  },
                                )
                              : ValueListenableBuilder<int>(
                                  valueListenable:
                                      store.avatarNotifier(widget.peerId),
                                  builder: (context, _, __) {
                                    final bytes = store.avatarFor(
                                      widget.peerId,
                                      hasAvatar: widget.hasAvatar,
                                    );
                                    if (bytes != null) {
                                      return ClipRRect(
                                        borderRadius: BorderRadius.circular(18),
                                        child: Image.memory(
                                          bytes,
                                          cacheWidth: 1024,
                                          fit: BoxFit.contain,
                                          filterQuality: FilterQuality.high,
                                          gaplessPlayback: true,
                                        ),
                                      );
                                    }
                                    return PeerAvatar(
                                      size: 280,
                                      colorIndex: widget.colorIndex,
                                      initials: widget.initials,
                                      avatarCorners: widget.avatarCorners,
                                    );
                                  },
                                ),
                        ),
                      ),
                    );
                  },
                ),
                Positioned(
                  top: 14,
                  left: 20,
                  right: 20,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (count > 1) ...<Widget>[
                        Row(
                          children: <Widget>[
                            for (var i = 0; i < count; i++) ...<Widget>[
                              if (i > 0) const SizedBox(width: 4),
                              Expanded(
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _goToPage(i),
                                    child: Container(
                                      height: 3.0,
                                      decoration: BoxDecoration(
                                        color: i == safeIdx
                                            ? Colors.white
                                            : Colors.white
                                                .withValues(alpha: 0.30),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text.rich(
                                  TextSpan(
                                    children: buildAppleEmojiSpans(
                                      widget.title,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 16.0,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: ff,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  count > 1
                                      ? '$subtitle · ${safeIdx + 1} of $count'
                                      : subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color:
                                        Colors.white.withValues(alpha: 0.72),
                                    fontSize: 12.2,
                                    fontFamily: ff,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          KeyedSubtree(
                            key: _menuKey,
                            child: _TopBarIconButton(
                              icon: 'more',
                              tooltip: 'Photo options',
                              iconColor: Colors.white,
                              hoverColor: Colors.white.withValues(alpha: 0.16),
                              baseColor: Colors.black.withValues(alpha: 0.35),
                              size: 38,
                              onTap: () => _openGalleryMenu(
                                activePhoto,
                                activeBytes,
                                safeIdx,
                                count,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _TopBarIconButton(
                            icon: 'close',
                            tooltip: 'Close',
                            iconColor: Colors.white,
                            hoverColor: Colors.white.withValues(alpha: 0.16),
                            baseColor: Colors.black.withValues(alpha: 0.35),
                            size: 38,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (count > 1 && safeIdx > 0)
                  Positioned(
                    left: 16,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _TopBarIconButton(
                        icon: 'back',
                        tooltip: 'Previous',
                        iconColor: Colors.white,
                        hoverColor: Colors.white.withValues(alpha: 0.18),
                        baseColor: Colors.black.withValues(alpha: 0.38),
                        size: 42,
                        onTap: () => _goToPage(safeIdx - 1),
                      ),
                    ),
                  ),
                if (count > 1 && safeIdx < count - 1)
                  Positioned(
                    right: 16,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _TopBarIconButton(
                        icon: 'chevron_right',
                        tooltip: 'Next',
                        iconColor: Colors.white,
                        hoverColor: Colors.white.withValues(alpha: 0.18),
                        baseColor: Colors.black.withValues(alpha: 0.38),
                        size: 42,
                        onTap: () => _goToPage(safeIdx + 1),
                      ),
                    ),
                  ),
                if (photos.length > 1)
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 18,
                    height: 52,
                    child: Center(
                      child: SizedBox(
                        height: 52,
                        child: ListView.separated(
                          controller: _stripCtrl,
                          shrinkWrap: true,
                          scrollDirection: Axis.horizontal,
                          itemCount: photos.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (context, idx) {
                            final item = photos[idx];
                            final selected = idx == safeIdx;
                            return MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _goToPage(idx),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 140),
                                  width: 44,
                                  height: 44,
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: selected
                                          ? Colors.white
                                          : Colors.white.withValues(alpha: 0.22),
                                      width: selected ? 2.0 : 0.8,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: ValueListenableBuilder<int>(
                                    valueListenable: store.peerPhotoNotifier(
                                      widget.peerId,
                                      item.photoId,
                                    ),
                                    builder: (context, _, __) {
                                      final bytes = store.peerPhotoBytesFor(
                                            widget.peerId,
                                            item.photoId,
                                          ) ??
                                          (item.isCurrent
                                              ? store.avatarFor(
                                                  widget.peerId,
                                                  hasAvatar: widget.hasAvatar,
                                                )
                                              : null);
                                      if (bytes == null) {
                                        return ColoredBox(
                                          color: Colors.white
                                              .withValues(alpha: 0.12),
                                        );
                                      }
                                      return Opacity(
                                        opacity: selected ? 1.0 : 0.62,
                                        child: Image.memory(
                                          bytes,
                                          fit: BoxFit.cover,
                                          cacheWidth: 96,
                                          cacheHeight: 96,
                                          gaplessPlayback: true,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
