import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import 'glass_surface.dart';
import 'photo_editor/photo_editor_bake.dart';
import 'photo_editor/photo_editor_modal.dart';
import 'photo_editor/photo_editor_models.dart';
import 'photo_editor/video_trim_sheet.dart';
import 'scheduled_messages_modal.dart';
import 'solar_icon.dart';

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

enum _AttachmentSendMode { sd, hd, original, file }

class _AttachmentPreviewDialogState extends State<AttachmentPreviewDialog> {
  final TextEditingController _captionCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  _AttachmentSendMode _sendMode = _AttachmentSendMode.sd;
  bool _spoiler = false;
  bool _oneViewTtl = false;
  bool _captionAbove = false;
  bool _silent = false;
  int _scheduleDate = 0;
  bool _submitting = false;
  bool _canceled = false;

  late List<String> _orderedPaths;
  final Map<String, PhotoEditorDocument> _edits = <String, PhotoEditorDocument>{};
  final Map<String, VideoTrimResult> _videoTrims = <String, VideoTrimResult>{};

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
    final preferHd = widget.config.alwaysSendInHd ||
        (widget.store?.config.alwaysSendInHd ?? false);
    _sendMode = preferHd ? _AttachmentSendMode.hd : _AttachmentSendMode.sd;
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
      _edits.remove(path);
      _videoTrims.remove(path);
    });
    if (parentIdx >= 0) {
      widget.onRemove(parentIdx);
    }
  }

  void _handleCancel() {
    _canceled = true;
    widget.onCancel();
  }

  @override
  void dispose() {
    _canceled = true;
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

  static bool _isVideoFile(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.avi') ||
        lower.endsWith('.m4v') ||
        lower.endsWith('.3gp') ||
        lower.endsWith('.flv') ||
        lower.endsWith('.wmv');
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

  PhotoEditorDocument _editFor(String path) =>
      _edits[path] ?? const PhotoEditorDocument();

  Future<void> _openEditor(String path) async {
    final updated = await showPhotoEditorModal(
      context,
      imagePath: path,
      initial: _edits[path],
      palette: widget.palette,
    );
    if (!mounted || updated == null) {
      return;
    }
    setState(() {
      if (updated.isIdentity) {
        _edits.remove(path);
      } else {
        _edits[path] = updated;
      }
    });
  }

  Future<void> _openVideoTrim(String path) async {
    final updated = await showVideoTrimSheet(
      context,
      videoPath: path,
      palette: widget.palette,
      initial: _videoTrims[path],
    );
    if (!mounted || updated == null) {
      return;
    }
    setState(() {
      if (updated.isIdentity) {
        _videoTrims.remove(path);
      } else {
        _videoTrims[path] = updated;
      }
    });
  }

  int _bakeMaxDim() => switch (_sendMode) {
        _AttachmentSendMode.sd => 1280,
        _AttachmentSendMode.hd => 2560,
        _AttachmentSendMode.original => 0,
        _AttachmentSendMode.file => 0,
      };

  Future<String?> _renderEditedPngIfNeeded(String path) async {
    final edit = _editFor(path);
    if (edit.isIdentity) {
      return path;
    }
    return renderEditedPhotoToPng(path, edit, maxDim: _bakeMaxDim());
  }

  static void _deleteTempFiles(Iterable<String> paths) {
    for (final path in paths) {
      unawaited(
        File(path).delete().then<void>((_) {}, onError: (Object _) {}),
      );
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
    final isHd = _sendMode == _AttachmentSendMode.hd ||
        _sendMode == _AttachmentSendMode.original;
    final sendAsFile = _sendMode == _AttachmentSendMode.file;

    final resolvedPaths = <String>[];
    final tempFiles = <String>[];
    for (final p in pathsSnapshot) {
      if (_isImageFile(p)) {
        final rendered = await _renderEditedPngIfNeeded(p);
        if (!mounted || _canceled) {
          if (rendered != null && rendered != p) {
            tempFiles.add(rendered);
          }
          _deleteTempFiles(tempFiles);
          return;
        }
        if (rendered == null) {
          _deleteTempFiles(tempFiles);
          setState(() => _submitting = false);
          store.showToast('Failed to render edited photo');
          return;
        }
        if (rendered != p) {
          tempFiles.add(rendered);
        }
        resolvedPaths.add(rendered);
      } else if (_isVideoFile(p)) {
        final trim = _videoTrims[p];
        if (trim != null && !trim.isIdentity) {
          final rendered = await renderTrimmedVideo(p, trim);
          if (!mounted || _canceled) {
            if (rendered != null && rendered != p) {
              tempFiles.add(rendered);
            }
            _deleteTempFiles(tempFiles);
            return;
          }
          if (rendered == null) {
            _deleteTempFiles(tempFiles);
            setState(() => _submitting = false);
            store.showToast('Failed to process video (check ffmpeg)');
            return;
          }
          if (rendered != p) {
            tempFiles.add(rendered);
          }
          resolvedPaths.add(rendered);
        } else {
          resolvedPaths.add(p);
        }
      } else {
        resolvedPaths.add(p);
      }
    }
    if (!mounted || _canceled) {
      _deleteTempFiles(tempFiles);
      return;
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

    final tempFileSet = Set<String>.of(tempFiles);
    final cppOwnedTemps = <String>{};
    final sendInverted = _captionAbove && caption.trim().isNotEmpty;

    void dispatchBatch(
      List<String> batch, {
      required bool asDocument,
      required bool hdPhoto,
      required String batchCaption,
    }) {
      if (batch.isEmpty) return;
      for (var start = 0; start < batch.length; start += 10) {
        final end = (start + 10) < batch.length ? (start + 10) : batch.length;
        final chunk = batch.sublist(start, end);
        final chunkCaption = start == 0 ? batchCaption : '';
        if (sendInverted && chunkCaption.isNotEmpty) {
          // Only delegate temp-file deletion when the whole chunk consists of
          // rendered outputs so user originals are never removed.
          final allTemps = chunk.every(tempFileSet.contains);
          store.bridge.messageExtraAction(<String, dynamic>{
            'action': 'send_media_inverted',
            'peerId': BigInt.from(peerId).toUnsigned(64).toString(),
            'topicRootId': store.activeTopicRootId,
            'replyToMsgId': store.replyingTo?.msgId ?? 0,
            'photoPaths': asDocument ? const <String>[] : chunk,
            'docPaths': asDocument ? chunk : const <String>[],
            'caption': chunkCaption,
            'silent': _silent,
            'deleteTempFiles': allTemps,
            'invertMedia': true,
          });
          if (allTemps) {
            cppOwnedTemps.addAll(chunk);
          }
          if (store.replyingTo != null) {
            store.setReplyingTo(null);
          }
        } else {
          store.sendMediaAdvanced(
            peerId,
            encodePaths(chunk),
            caption: chunkCaption,
            asDocument: asDocument,
            spoiler: _spoiler,
            ttlSeconds: ttl,
            hdPhoto: hdPhoto,
            silent: _silent,
            scheduleDate: _scheduleDate,
          );
        }
      }
    }

    if (firstIsPhoto) {
      dispatchBatch(
        photoPaths,
        asDocument: false,
        hdPhoto: isHd,
        batchCaption: caption,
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
        batchCaption: caption,
      );
      dispatchBatch(
        photoPaths,
        asDocument: false,
        hdPhoto: isHd,
        batchCaption: '',
      );
    }

    final deferredTemps = tempFiles
        .where((path) => !cppOwnedTemps.contains(path))
        .toList(growable: false);
    if (deferredTemps.isNotEmpty) {
      Timer(const Duration(minutes: 5), () => _deleteTempFiles(deferredTemps));
    }

    store.clearPendingAttachments(deleteTempFiles: false);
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

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _handleCancel,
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
                  onTap: _handleCancel,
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
                              Expanded(
                                child: Text(
                                  _orderedPaths.length == 1
                                      ? 'Send Media'
                                      : 'Send ${_orderedPaths.length} Files',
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
                                onTap: _handleCancel,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ...<Widget>[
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
                                  final isVideo = _isVideoFile(path);
                                  final sizeText = _formatSize(path);
                                  final edit = _editFor(path);
                                  final trim = _videoTrims[path];
                                  return Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: p.searchBg.withValues(alpha: 0.65),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Row(
                                      children: <Widget>[
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: SizedBox(
                                            width: 56,
                                            height: 56,
                                            child: isImg
                                                ? ColorFiltered(
                                                    colorFilter:
                                                        ColorFilter.matrix(
                                                      buildPhotoColorMatrix(
                                                        edit.adjustments,
                                                      ),
                                                    ),
                                                    child: Transform.scale(
                                                      scaleX: edit.flipH
                                                          ? -1.0
                                                          : 1.0,
                                                      scaleY: edit.flipV
                                                          ? -1.0
                                                          : 1.0,
                                                      child: RotatedBox(
                                                        quarterTurns:
                                                            edit.quarterTurns,
                                                        child: Image.file(
                                                          File(path),
                                                          fit: BoxFit.cover,
                                                          cacheWidth: 160,
                                                          errorBuilder: (_, __,
                                                                  ___) =>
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
                                                      ),
                                                    ),
                                                  )
                                                : ColoredBox(
                                                    color: p.accentSoft,
                                                    child: Center(
                                                      child: SolarIcon(
                                                        isVideo
                                                            ? 'video'
                                                            : 'file',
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
                                                  !edit.isIdentity) ...<Widget>[
                                                const SizedBox(height: 2),
                                                Text(
                                                  !edit.isIdentity
                                                      ? '$sizeText · ${edit.summaryLabel}'
                                                      : sizeText,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: !edit.isIdentity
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
                                            tooltip: 'Edit',
                                            onTap: () => _openEditor(path),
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
                                        if (isVideo) ...<Widget>[
                                          const SizedBox(height: 6),
                                          Row(
                                            children: <Widget>[
                                              _OptionChip(
                                                palette: p,
                                                fontFamily: fontFamily,
                                                icon: (trim != null &&
                                                        !trim.isIdentity &&
                                                        trim.muteAudio)
                                                    ? 'mute'
                                                    : 'video',
                                                label: 'Trim / Mute',
                                                active: trim != null &&
                                                    !trim.isIdentity,
                                                onTap: () =>
                                                    _openVideoTrim(path),
                                              ),
                                              if (trim != null &&
                                                  !trim.isIdentity) ...<Widget>[
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 8,
                                                      vertical: 4,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: p.accentSoft,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        999,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      trim.summaryLabel,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: p.accent,
                                                        fontSize: 11.2,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontFeatures:
                                                            const <FontFeature>[
                                                          FontFeature
                                                              .tabularFigures(),
                                                        ],
                                                        fontFamily: fontFamily,
                                                        fontFamilyFallback:
                                                            ExteraTypography
                                                                .fallbackChain,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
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
                                label: 'Cancel',
                                fg: p.textSecondary,
                                bg: p.searchBg.withValues(alpha: 0.65),
                                fontFamily: fontFamily,
                                onTap: _handleCancel,
                              ),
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
      (mode: _AttachmentSendMode.sd, label: 'SD', icon: 'photo'),
      (mode: _AttachmentSendMode.hd, label: 'HD', icon: 'photo'),
      (mode: _AttachmentSendMode.original, label: 'Original', icon: 'maximize'),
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
