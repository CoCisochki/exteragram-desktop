import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import 'glass_surface.dart';
import 'scheduled_messages_modal.dart';
import 'solar_icon.dart';

class _ImageEditState {
  const _ImageEditState({
    this.quarterTurns = 0,
    this.preset = 'Free',
    this.cropRect = const Rect.fromLTWH(0, 0, 1, 1),
  });

  final int quarterTurns;
  final String preset;
  final Rect cropRect;

  bool get isModified =>
      quarterTurns % 4 != 0 ||
      (cropRect.left - 0.0).abs() > 0.005 ||
      (cropRect.top - 0.0).abs() > 0.005 ||
      (cropRect.width - 1.0).abs() > 0.005 ||
      (cropRect.height - 1.0).abs() > 0.005;

  _ImageEditState copyWith({
    int? quarterTurns,
    String? preset,
    Rect? cropRect,
  }) {
    return _ImageEditState(
      quarterTurns: quarterTurns ?? this.quarterTurns,
      preset: preset ?? this.preset,
      cropRect: cropRect ?? this.cropRect,
    );
  }
}

class AttachmentPreviewDialog extends StatefulWidget {
  const AttachmentPreviewDialog({
    super.key,
    required this.palette,
    required this.config,
    this.store,
    required this.paths,
    required this.onRemove,
    required this.onSend,
    required this.onCancel,
    this.onSent,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore? store;
  final List<String> paths;
  final ValueChanged<int> onRemove;
  final void Function(String caption, bool compressImages) onSend;
  final VoidCallback onCancel;
  final VoidCallback? onSent;

  @override
  State<AttachmentPreviewDialog> createState() =>
      _AttachmentPreviewDialogState();
}

enum _AttachmentSendMode { photo, hd, file }

enum _CropDragHandle { none, move, topLeft, topRight, bottomLeft, bottomRight }

class _AttachmentPreviewDialogState extends State<AttachmentPreviewDialog> {
  final TextEditingController _captionCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  _AttachmentSendMode _sendMode = _AttachmentSendMode.photo;
  bool _spoiler = false;
  bool _oneViewTtl = false;
  bool _captionAbove = false;
  bool _silent = false;
  int _scheduleDate = 0;
  bool _submitting = false;

  late List<String> _orderedPaths;
  int? _editingIndex;
  _CropDragHandle _activeCropHandle = _CropDragHandle.none;
  final Map<String, _ImageEditState> _edits = <String, _ImageEditState>{};
  final Map<String, Size> _imageSizes = <String, Size>{};

  bool get _isPrivateChat {
    final store = widget.store;
    if (store == null) return false;
    final isSavedMessages = store.activePeerId == store.session.selfId;
    return store.peerInfo?.peerKind == 'user' && !isSavedMessages;
  }

  @override
  void initState() {
    super.initState();
    _orderedPaths = List<String>.of(widget.paths);
    _captionCtrl.addListener(_onCaptionChanged);
  }

  @override
  void didUpdateWidget(covariant AttachmentPreviewDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paths != widget.paths) {
      final incoming = Set<String>.of(widget.paths);
      final kept = _orderedPaths.where(incoming.contains).toList();
      final keptSet = Set<String>.of(kept);
      for (final path in widget.paths) {
        if (!keptSet.contains(path)) {
          kept.add(path);
        }
      }
      _orderedPaths = kept;
    }
  }

  void _onCaptionChanged() {
    if (mounted) setState(() {});
  }

  void _moveItem(int fromIdx, int toIdx) {
    if (toIdx < 0 || toIdx >= _orderedPaths.length || fromIdx == toIdx) {
      return;
    }
    setState(() {
      final item = _orderedPaths.removeAt(fromIdx);
      _orderedPaths.insert(toIdx, item);
    });
  }

  void _removeAtOrdered(int idx) {
    if (idx < 0 || idx >= _orderedPaths.length) return;
    final path = _orderedPaths[idx];
    final parentIdx = widget.paths.indexOf(path);
    setState(() {
      _orderedPaths.removeAt(idx);
      if (_editingIndex == idx) {
        _editingIndex = null;
      } else if (_editingIndex != null && _editingIndex! > idx) {
        _editingIndex = _editingIndex! - 1;
      }
    });
    if (parentIdx >= 0) {
      widget.onRemove(parentIdx);
    }
  }

  @override
  void dispose() {
    _captionCtrl.removeListener(_onCaptionChanged);
    _captionCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  static bool _isImageFile(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp');
  }

  static String _formatSize(String path) {
    try {
      final bytes = File(path).lengthSync();
      if (bytes < 1024) return '$bytes B';
      if (bytes < 1024 * 1024) {
        return '${(bytes / 1024).toStringAsFixed(1)} KB';
      }
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    } on Object {
      return '';
    }
  }

  _ImageEditState _editFor(String path) =>
      _edits[path] ?? const _ImageEditState();

  Future<Size?> _ensureImageSize(String path) async {
    final cached = _imageSizes[path];
    if (cached != null) return cached;
    try {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final sz = Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
      frame.image.dispose();
      codec.dispose();
      if (mounted) {
        setState(() => _imageSizes[path] = sz);
      } else {
        _imageSizes[path] = sz;
      }
      return sz;
    } on Object {
      return null;
    }
  }

  Rect _aspectCropRect(Size rotatedSize, String preset) {
    if (preset == 'Free' || rotatedSize.width <= 0 || rotatedSize.height <= 0) {
      return const Rect.fromLTWH(0, 0, 1, 1);
    }
    final targetRatio = switch (preset) {
      '1:1' => 1.0,
      '16:9' => 16.0 / 9.0,
      '4:3' => 4.0 / 3.0,
      _ => rotatedSize.width / rotatedSize.height,
    };
    final currentRatio = rotatedSize.width / rotatedSize.height;
    double wNorm = 1.0;
    double hNorm = 1.0;
    if (currentRatio > targetRatio) {
      wNorm = (targetRatio / currentRatio).clamp(0.15, 1.0);
    } else {
      hNorm = (currentRatio / targetRatio).clamp(0.15, 1.0);
    }
    return Rect.fromLTWH(
      (1.0 - wNorm) * 0.5,
      (1.0 - hNorm) * 0.5,
      wNorm,
      hNorm,
    );
  }

  Future<void> _rotatePath(String path) async {
    final sz = await _ensureImageSize(path);
    final prev = _editFor(path);
    final nextTurns = (prev.quarterTurns + 1) % 4;
    final rotSize = sz == null
        ? const Size(1, 1)
        : (nextTurns.isOdd ? Size(sz.height, sz.width) : sz);
    final nextRect = _aspectCropRect(rotSize, prev.preset);
    if (!mounted) return;
    setState(() {
      _edits[path] = prev.copyWith(
        quarterTurns: nextTurns,
        cropRect: nextRect,
      );
    });
  }

  Future<void> _applyPreset(String path, String preset) async {
    final sz = await _ensureImageSize(path);
    final prev = _editFor(path);
    final rotSize = sz == null
        ? const Size(1, 1)
        : (prev.quarterTurns.isOdd ? Size(sz.height, sz.width) : sz);
    final nextRect = preset == 'Free'
        ? const Rect.fromLTWH(0.06, 0.06, 0.88, 0.88)
        : _aspectCropRect(rotSize, preset);
    if (!mounted) return;
    setState(() {
      _edits[path] = prev.copyWith(
        preset: preset,
        cropRect: nextRect,
      );
    });
  }

  Future<String> _renderEditedPngIfNeeded(String path) async {
    final edit = _editFor(path);
    if (!edit.isModified) {
      return path;
    }
    try {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final srcImg = frame.image;
      final srcW = srcImg.width.toDouble();
      final srcH = srcImg.height.toDouble();
      final turns = edit.quarterTurns % 4;
      final rotW = turns.isOdd ? srcH : srcW;
      final rotH = turns.isOdd ? srcW : srcH;

      final cropLeft = (edit.cropRect.left * rotW).clamp(0.0, rotW - 1.0);
      final cropTop = (edit.cropRect.top * rotH).clamp(0.0, rotH - 1.0);
      final cropW =
          (edit.cropRect.width * rotW).clamp(16.0, rotW - cropLeft);
      final cropH =
          (edit.cropRect.height * rotH).clamp(16.0, rotH - cropTop);

      final maxEdge = _sendMode == _AttachmentSendMode.hd ? 4096.0 : 1920.0;
      final scale = (cropW > maxEdge || cropH > maxEdge)
          ? (maxEdge / math.max(cropW, cropH))
          : 1.0;
      final outW = math.max(1, (cropW * scale).round());
      final outH = math.max(1, (cropH * scale).round());

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.scale(scale, scale);
      canvas.translate(-cropLeft, -cropTop);
      if (turns == 1) {
        canvas.translate(rotW, 0);
        canvas.rotate(math.pi / 2);
      } else if (turns == 2) {
        canvas.translate(rotW, rotH);
        canvas.rotate(math.pi);
      } else if (turns == 3) {
        canvas.translate(0, rotH);
        canvas.rotate(-math.pi / 2);
      }
      canvas.drawImage(
        srcImg,
        Offset.zero,
        Paint()..filterQuality = FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final outImg = await picture.toImage(outW, outH);
      final pngData =
          await outImg.toByteData(format: ui.ImageByteFormat.png);
      srcImg.dispose();
      outImg.dispose();
      codec.dispose();
      picture.dispose();

      if (pngData == null) {
        return path;
      }
      final tmpFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'extera_edit_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await tmpFile.writeAsBytes(
        Uint8List.view(pngData.buffer),
        flush: true,
      );
      return tmpFile.path;
    } on Object {
      return path;
    }
  }

  Future<void> _pickSchedule() async {
    final isUser = widget.store?.peerInfo?.peerKind == 'user';
    final picked = await showScheduleDatePicker(
      context,
      widget.palette,
      widget.config,
      allowWhenOnline: isUser,
      fontFamily: ExteraTypography.fontFamily(widget.config.fontMode),
    );
    if (!mounted || picked == null) return;
    setState(() => _scheduleDate = picked);
  }

  String _formatScheduleLabel(int unixSec) {
    if (unixSec <= 0) return '';
    if (unixSec == 0x7FFFFFFE) return 'When online';
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    final mm = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$mm/$dd $hh:$min';
  }

  Future<void> _submit() async {
    if (_submitting || _orderedPaths.isEmpty) {
      return;
    }
    final store = widget.store;
    if (store == null || store.activePeerId == 0) {
      widget.onSend(
        _captionCtrl.text,
        _sendMode != _AttachmentSendMode.file,
      );
      return;
    }
    setState(() => _submitting = true);
    final pathsSnapshot = List<String>.of(_orderedPaths);
    final caption = _captionCtrl.text;
    final peerId = store.activePeerId;
    final ttl = (_isPrivateChat && _oneViewTtl) ? 0x7FFFFFFF : 0;
    final isHd = _sendMode == _AttachmentSendMode.hd;
    final sendAsFile = _sendMode == _AttachmentSendMode.file;

    final resolvedPaths = <String>[];
    for (final p in pathsSnapshot) {
      if (_isImageFile(p)) {
        resolvedPaths.add(await _renderEditedPngIfNeeded(p));
      } else {
        resolvedPaths.add(p);
      }
    }

    final photoPaths = <String>[];
    final docPaths = <String>[];
    var firstIsPhoto = false;
    for (var i = 0; i < resolvedPaths.length; i++) {
      final origPath = pathsSnapshot[i];
      final effectivePath = resolvedPaths[i];
      final isImg = _isImageFile(origPath);
      final sendAsPhoto = isImg && !sendAsFile;
      if (i == 0) {
        firstIsPhoto = sendAsPhoto;
      }
      if (sendAsPhoto) {
        photoPaths.add(effectivePath);
      } else {
        docPaths.add(effectivePath);
      }
    }

    String encodePaths(List<String> list) =>
        list.any((p) => p.contains(',')) ? jsonEncode(list) : list.join(',');

    final inlineCaption = _captionAbove ? '' : caption;
    if (_captionAbove && caption.trim().isNotEmpty) {
      store.sendMessageEx(
        peerId,
        caption,
        silent: _silent,
        scheduleDate: _scheduleDate,
        invertMedia: true,
      );
    }

    void dispatchBatch(
      List<String> batch, {
      required bool asDocument,
      required bool hdPhoto,
      required String batchCaption,
    }) {
      if (batch.isEmpty) return;
      store.sendMediaAdvanced(
        peerId,
        encodePaths(batch),
        caption: batchCaption,
        asDocument: asDocument,
        spoiler: _spoiler,
        ttlSeconds: ttl,
        hdPhoto: hdPhoto,
        silent: _silent,
        scheduleDate: _scheduleDate,
      );
    }

    if (firstIsPhoto) {
      dispatchBatch(
        photoPaths,
        asDocument: false,
        hdPhoto: isHd,
        batchCaption: inlineCaption,
      );
      dispatchBatch(
        docPaths,
        asDocument: true,
        hdPhoto: false,
        batchCaption: '',
      );
    } else {
      dispatchBatch(
        docPaths,
        asDocument: true,
        hdPhoto: false,
        batchCaption: inlineCaption,
      );
      dispatchBatch(
        photoPaths,
        asDocument: false,
        hdPhoto: isHd,
        batchCaption: '',
      );
    }

    store.clearPendingAttachments();
    if (mounted) {
      widget.onSent?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final hasAnyImage = _orderedPaths.any(_isImageFile);
    final editingIdx = (_editingIndex != null &&
            _editingIndex! >= 0 &&
            _editingIndex! < _orderedPaths.length)
        ? _editingIndex
        : null;
    final editingPath = editingIdx != null ? _orderedPaths[editingIdx] : null;
    if (editingPath != null && !_imageSizes.containsKey(editingPath)) {
      _ensureImageSize(editingPath);
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (editingIdx != null) {
            setState(() => _editingIndex = null);
          } else {
            widget.onCancel();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onCancel,
                  child: Container(color: const Color(0x88000000)),
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 470),
                  child: GlassSurface(
                    palette: p,
                    baseColor: p.cardBg,
                    surfaceStyle:
                        config.glassSurfaceStyle == GlassSurfaceStyle.solid
                            ? GlassSurfaceStyle.frosted
                            : config.glassSurfaceStyle,
                    outlineStyle:
                        config.glassOutlineStyle == GlassOutlineStyle.hidden
                            ? GlassOutlineStyle.glare
                            : config.glassOutlineStyle,
                    borderRadius: BorderRadius.circular(22),
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              if (editingPath != null) ...<Widget>[
                                _IconCircleBtn(
                                  palette: p,
                                  icon: 'back',
                                  tooltip: 'Back to list',
                                  onTap: () =>
                                      setState(() => _editingIndex = null),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: Text(
                                  editingPath != null
                                      ? 'Crop & Rotate'
                                      : (_orderedPaths.length == 1
                                          ? 'Send Media'
                                          : 'Send ${_orderedPaths.length} Files'),
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              _IconCircleBtn(
                                palette: p,
                                icon: 'close',
                                tooltip: 'Cancel',
                                onTap: widget.onCancel,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (editingPath != null)
                            _buildImageEditor(
                              p,
                              fontFamily,
                              editingPath,
                              _editFor(editingPath),
                            )
                          else ...<Widget>[
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 200),
                              child: ListView.separated(
                                shrinkWrap: true,
                                itemCount: _orderedPaths.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, idx) {
                                  final path = _orderedPaths[idx];
                                  final name =
                                      path.split(RegExp(r'[/\\]')).last;
                                  final isImg = _isImageFile(path);
                                  final sizeText = _formatSize(path);
                                  final edit = _editFor(path);
                                  return Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: p.searchBg.withValues(alpha: 0.65),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: SizedBox(
                                            width: 56,
                                            height: 56,
                                            child: isImg
                                                ? RotatedBox(
                                                    quarterTurns:
                                                        edit.quarterTurns,
                                                    child: Image.file(
                                                      File(path),
                                                      fit: BoxFit.cover,
                                                      cacheWidth: 160,
                                                      errorBuilder:
                                                          (_, __, ___) =>
                                                              ColoredBox(
                                                        color: p.accentSoft,
                                                        child: Center(
                                                          child: SolarIcon(
                                                            'photo',
                                                            size: 20,
                                                            color: p.accent,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  )
                                                : ColoredBox(
                                                    color: p.accentSoft,
                                                    child: Center(
                                                      child: SolarIcon(
                                                        'file',
                                                        size: 22,
                                                        color: p.accent,
                                                      ),
                                                    ),
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Text(
                                                name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textPrimary,
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w500,
                                                  fontFamily: fontFamily,
                                                  fontFamilyFallback:
                                                      ExteraTypography
                                                          .fallbackChain,
                                                ),
                                              ),
                                              if (sizeText.isNotEmpty ||
                                                  edit.isModified) ...<Widget>[
                                                const SizedBox(height: 2),
                                                Text(
                                                  edit.isModified
                                                      ? '$sizeText · Edited (${edit.preset})'
                                                      : sizeText,
                                                  style: TextStyle(
                                                    color: edit.isModified
                                                        ? p.accent
                                                        : p.textSecondary,
                                                    fontSize: 11.5,
                                                    fontFamily: fontFamily,
                                                    fontFamilyFallback:
                                                        ExteraTypography
                                                            .fallbackChain,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (_orderedPaths.length > 1) ...<Widget>[
                                          if (idx > 0)
                                            _IconCircleBtn(
                                              palette: p,
                                              icon: 'back',
                                              tooltip: 'Move earlier',
                                              onTap: () =>
                                                  _moveItem(idx, idx - 1),
                                            ),
                                          if (idx < _orderedPaths.length - 1)
                                            _IconCircleBtn(
                                              palette: p,
                                              icon: 'chevron_right',
                                              tooltip: 'Move later',
                                              onTap: () =>
                                                  _moveItem(idx, idx + 1),
                                            ),
                                        ],
                                        if (isImg) ...<Widget>[
                                          _IconCircleBtn(
                                            palette: p,
                                            icon: 'edit',
                                            tooltip: 'Crop & Rotate',
                                            onTap: () => setState(
                                              () => _editingIndex = idx,
                                            ),
                                          ),
                                          const SizedBox(width: 2),
                                        ],
                                        _IconCircleBtn(
                                          palette: p,
                                          icon: 'close',
                                          tooltip: 'Remove',
                                          onTap: () => _removeAtOrdered(idx),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                            if (hasAnyImage) ...<Widget>[
                              const SizedBox(height: 10),
                              _SendModeSegment(
                                palette: p,
                                fontFamily: fontFamily,
                                mode: _sendMode,
                                onChanged: (m) => setState(() => _sendMode = m),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: <Widget>[
                                if (widget.store != null)
                                  _OptionChip(
                                    palette: p,
                                    fontFamily: fontFamily,
                                    icon: 'add',
                                    label: 'Add files',
                                    active: false,
                                    onTap: () => widget.store!
                                        .pickFileAndSend(mediaOnly: false),
                                  ),
                                _OptionChip(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  icon: 'eye_off',
                                  label: 'Spoiler',
                                  active: _spoiler,
                                  onTap: () =>
                                      setState(() => _spoiler = !_spoiler),
                                ),
                                if (_isPrivateChat)
                                  _OptionChip(
                                    palette: p,
                                    fontFamily: fontFamily,
                                    icon: 'autodelete',
                                    label: '1-View TTL',
                                    active: _oneViewTtl,
                                    onTap: () => setState(
                                      () => _oneViewTtl = !_oneViewTtl,
                                    ),
                                  ),
                                _OptionChip(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  icon: 'mini_quote',
                                  label: 'Caption above',
                                  active: _captionAbove,
                                  onTap: () => setState(
                                    () => _captionAbove = !_captionAbove,
                                  ),
                                ),
                                _OptionChip(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  icon: 'mute',
                                  label: 'Silent',
                                  active: _silent,
                                  onTap: () =>
                                      setState(() => _silent = !_silent),
                                ),
                                _OptionChip(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  icon: 'history',
                                  label: _scheduleDate > 0
                                      ? _formatScheduleLabel(_scheduleDate)
                                      : 'Schedule',
                                  active: _scheduleDate > 0,
                                  onTap: _scheduleDate > 0
                                      ? () => setState(() => _scheduleDate = 0)
                                      : _pickSchedule,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Container(
                              decoration: BoxDecoration(
                                color: p.searchBg.withValues(alpha: 0.78),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Stack(
                                children: <Widget>[
                                  if (_captionCtrl.text.isEmpty)
                                    IgnorePointer(
                                      child: Text(
                                        'Add a caption…',
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 13.5,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ),
                                  EditableText(
                                    controller: _captionCtrl,
                                    focusNode: _focusNode,
                                    autofocus: true,
                                    minLines: 1,
                                    maxLines: 4,
                                    textInputAction: TextInputAction.send,
                                    onSubmitted: (_) => _submit(),
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13.5,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                    cursorColor: p.accent,
                                    backgroundCursorColor: p.searchBg,
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: <Widget>[
                              _DialogButton(
                                label: editingPath != null ? 'Done' : 'Cancel',
                                fg: editingPath != null
                                    ? Colors.white
                                    : p.textSecondary,
                                bg: editingPath != null
                                    ? p.accent
                                    : p.searchBg.withValues(alpha: 0.65),
                                fontFamily: fontFamily,
                                onTap: editingPath != null
                                    ? () => setState(() => _editingIndex = null)
                                    : widget.onCancel,
                              ),
                              if (editingPath == null) ...<Widget>[
                                const SizedBox(width: 8),
                                _DialogButton(
                                  label: _submitting
                                      ? 'Sending…'
                                      : (_scheduleDate > 0
                                          ? 'Schedule'
                                          : 'Send'),
                                  fg: Colors.white,
                                  bg: p.accent,
                                  fontFamily: fontFamily,
                                  onTap: _submit,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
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

  Widget _buildImageEditor(
    ExteraPalette p,
    String fontFamily,
    String path,
    _ImageEditState edit,
  ) {
    final origSize = _imageSizes[path];
    final rotSize = origSize == null
        ? const Size(4, 3)
        : (edit.quarterTurns.isOdd
            ? Size(origSize.height, origSize.width)
            : origSize);
    final aspect = rotSize.height > 0 ? rotSize.width / rotSize.height : 1.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 240,
            width: double.infinity,
            color: Colors.black.withValues(alpha: 0.45),
            alignment: Alignment.center,
            child: AspectRatio(
              aspectRatio: aspect.clamp(0.35, 3.0),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final h = constraints.maxHeight;
                  return Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      RotatedBox(
                        quarterTurns: edit.quarterTurns,
                        child: Image.file(
                          File(path),
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (d) {
                          final r = edit.cropRect;
                          final pxRect = Rect.fromLTWH(
                            r.left * w,
                            r.top * h,
                            r.width * w,
                            r.height * h,
                          );
                          const hit = 22.0;
                          final pos = d.localPosition;
                          if ((pos - pxRect.topLeft).distance <= hit) {
                            _activeCropHandle = _CropDragHandle.topLeft;
                          } else if ((pos - pxRect.topRight).distance <= hit) {
                            _activeCropHandle = _CropDragHandle.topRight;
                          } else if ((pos - pxRect.bottomLeft).distance <= hit) {
                            _activeCropHandle = _CropDragHandle.bottomLeft;
                          } else if ((pos - pxRect.bottomRight).distance <=
                              hit) {
                            _activeCropHandle = _CropDragHandle.bottomRight;
                          } else {
                            _activeCropHandle = _CropDragHandle.move;
                          }
                        },
                        onPanEnd: (_) =>
                            _activeCropHandle = _CropDragHandle.none,
                        onPanCancel: () =>
                            _activeCropHandle = _CropDragHandle.none,
                        onPanUpdate: (d) {
                          if (w <= 0 || h <= 0) return;
                          final dx = d.delta.dx / w;
                          final dy = d.delta.dy / h;
                          final r = edit.cropRect;
                          const minSize = 0.14;
                          Rect next = r;
                          switch (_activeCropHandle) {
                            case _CropDragHandle.topLeft:
                              final newL =
                                  (r.left + dx).clamp(0.0, r.right - minSize);
                              final newT =
                                  (r.top + dy).clamp(0.0, r.bottom - minSize);
                              next = Rect.fromLTRB(newL, newT, r.right, r.bottom);
                              break;
                            case _CropDragHandle.topRight:
                              final newR =
                                  (r.right + dx).clamp(r.left + minSize, 1.0);
                              final newT =
                                  (r.top + dy).clamp(0.0, r.bottom - minSize);
                              next = Rect.fromLTRB(r.left, newT, newR, r.bottom);
                              break;
                            case _CropDragHandle.bottomLeft:
                              final newL =
                                  (r.left + dx).clamp(0.0, r.right - minSize);
                              final newB =
                                  (r.bottom + dy).clamp(r.top + minSize, 1.0);
                              next = Rect.fromLTRB(newL, r.top, r.right, newB);
                              break;
                            case _CropDragHandle.bottomRight:
                              final newR =
                                  (r.right + dx).clamp(r.left + minSize, 1.0);
                              final newB =
                                  (r.bottom + dy).clamp(r.top + minSize, 1.0);
                              next = Rect.fromLTRB(r.left, r.top, newR, newB);
                              break;
                            case _CropDragHandle.move:
                            case _CropDragHandle.none:
                              final newLeft =
                                  (r.left + dx).clamp(0.0, 1.0 - r.width);
                              final newTop =
                                  (r.top + dy).clamp(0.0, 1.0 - r.height);
                              next = Rect.fromLTWH(
                                newLeft,
                                newTop,
                                r.width,
                                r.height,
                              );
                              break;
                          }
                          setState(() {
                            _edits[path] = edit.copyWith(cropRect: next);
                          });
                        },
                        child: CustomPaint(
                          painter: _CropOverlayPainter(
                            cropRect: edit.cropRect,
                            accent: p.accent,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: <Widget>[
            _OptionChip(
              palette: p,
              fontFamily: fontFamily,
              icon: 'history',
              label: 'Rotate 90°',
              active: edit.quarterTurns % 4 != 0,
              onTap: () => _rotatePath(path),
            ),
            for (final preset in const <String>['Free', '1:1', '16:9', '4:3'])
              _OptionChip(
                palette: p,
                fontFamily: fontFamily,
                icon: 'photo',
                label: preset,
                active: edit.preset == preset,
                onTap: () => _applyPreset(path, preset),
              ),
            if (edit.isModified)
              _OptionChip(
                palette: p,
                fontFamily: fontFamily,
                icon: 'clear',
                label: 'Reset',
                active: false,
                onTap: () => setState(() => _edits.remove(path)),
              ),
          ],
        ),
      ],
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  const _CropOverlayPainter({
    required this.cropRect,
    required this.accent,
  });

  final Rect cropRect;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      cropRect.left * size.width,
      cropRect.top * size.height,
      cropRect.width * size.width,
      cropRect.height * size.height,
    );
    final outer = Path()..addRect(Offset.zero & size);
    final inner = Path()..addRect(rect);
    final mask = Path.combine(PathOperation.difference, outer, inner);
    canvas.drawPath(mask, Paint()..color = const Color(0x88000000));
    canvas.drawRect(
      rect,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 0.8;
    for (var i = 1; i <= 2; i++) {
      final x = rect.left + rect.width * (i / 3);
      final y = rect.top + rect.height * (i / 3);
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), gridPaint);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), gridPaint);
    }
    final cornerLen = math.min(18.0, math.min(rect.width, rect.height) * 0.25);
    final cornerPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    void drawCorner(Offset origin, double sx, double sy) {
      canvas.drawLine(
        origin,
        Offset(origin.dx + sx * cornerLen, origin.dy),
        cornerPaint,
      );
      canvas.drawLine(
        origin,
        Offset(origin.dx, origin.dy + sy * cornerLen),
        cornerPaint,
      );
    }

    drawCorner(rect.topLeft, 1, 1);
    drawCorner(rect.topRight, -1, 1);
    drawCorner(rect.bottomLeft, 1, -1);
    drawCorner(rect.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) {
    return oldDelegate.cropRect != cropRect || oldDelegate.accent != accent;
  }
}

class _SendModeSegment extends StatelessWidget {
  const _SendModeSegment({
    required this.palette,
    required this.fontFamily,
    required this.mode,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final _AttachmentSendMode mode;
  final ValueChanged<_AttachmentSendMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    const entries = <({_AttachmentSendMode mode, String label, String icon})>[
      (mode: _AttachmentSendMode.photo, label: 'Photo', icon: 'photo'),
      (mode: _AttachmentSendMode.hd, label: 'HD', icon: 'photo'),
      (mode: _AttachmentSendMode.file, label: 'File', icon: 'file'),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.searchBg.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          for (final entry in entries)
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(entry.mode),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    height: 30,
                    decoration: BoxDecoration(
                      color: mode == entry.mode ? p.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        SolarIcon(
                          entry.icon,
                          size: 13.5,
                          color: mode == entry.mode
                              ? p.onAccent
                              : p.textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          entry.label,
                          style: TextStyle(
                            color: mode == entry.mode
                                ? p.onAccent
                                : p.textPrimary,
                            fontSize: 12.2,
                            fontWeight: mode == entry.mode
                                ? FontWeight.w600
                                : FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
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

class _IconCircleBtn extends StatefulWidget {
  const _IconCircleBtn({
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
  State<_IconCircleBtn> createState() => _IconCircleBtnState();
}

class _IconCircleBtnState extends State<_IconCircleBtn> {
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
            duration: const Duration(milliseconds: 110),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(15),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 15,
              color: _hovered ? p.textPrimary : p.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionChip extends StatefulWidget {
  const _OptionChip({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_OptionChip> createState() => _OptionChipState();
}

class _OptionChipState extends State<_OptionChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.active
        ? p.accentSoft
        : (_hovered ? p.hoverRow : p.searchBg.withValues(alpha: 0.65));
    final fg = widget.active ? p.accent : p.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: widget.active
                  ? p.accent.withValues(alpha: 0.5)
                  : Colors.transparent,
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 13.5, color: fg),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  color: widget.active ? p.accent : p.textPrimary,
                  fontSize: 12,
                  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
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

class _DialogButton extends StatefulWidget {
  const _DialogButton({
    required this.label,
    required this.fg,
    required this.bg,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final Color fg;
  final Color bg;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_DialogButton> createState() => _DialogButtonState();
}

class _DialogButtonState extends State<_DialogButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: _hovered ? widget.bg.withValues(alpha: 0.88) : widget.bg,
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.fg,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}
