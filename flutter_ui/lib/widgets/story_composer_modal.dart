import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'solar_icon.dart';

class StoryComposerModal extends StatefulWidget {
  const StoryComposerModal({
    super.key,
    required this.store,
    this.targetPeerId,
  });

  final ChatStore store;
  final int? targetPeerId;

  static Future<void> show(
    BuildContext context,
    ChatStore store, {
    int? targetPeerId,
  }) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => StoryComposerModal(
        store: store,
        targetPeerId: targetPeerId,
      ),
    );
  }

  @override
  State<StoryComposerModal> createState() => _StoryComposerModalState();
}

class _StoryComposerModalState extends State<StoryComposerModal> {
  static const Set<String> _videoExts = <String>{
    '.mp4',
    '.mov',
    '.mkv',
    '.webm',
    '.avi',
    '.m4v',
  };

  final TextEditingController _captionCtrl = TextEditingController();
  StreamSubscription<dynamic>? _pickSub;
  static int _pickSeq = 940000;

  String? _selectedPath;
  bool _isVideo = false;
  int _fileBytes = 0;
  Uint8List? _videoThumbBytes;
  bool _extractingThumb = false;
  int _thumbSeq = 0;
  String _privacy = 'everyone';
  int _period = 86400;
  bool _pinned = false;
  bool _noForwards = false;
  bool _submitting = false;
  String? _errorText;
  Map<String, dynamic>? _lastHandledResult;

  @override
  void initState() {
    super.initState();
    _lastHandledResult = widget.store.storySendResultNotifier.value;
    widget.store.storySendResultNotifier.addListener(_onSendResult);
  }

  @override
  void dispose() {
    _pickSub?.cancel();
    _pickSub = null;
    widget.store.storySendResultNotifier.removeListener(_onSendResult);
    _captionCtrl.dispose();
    super.dispose();
  }

  void _onSendResult() {
    if (!mounted || !_submitting) {
      return;
    }
    final res = widget.store.storySendResultNotifier.value;
    if (res == null || identical(res, _lastHandledResult)) {
      return;
    }
    _lastHandledResult = res;
    final ok = (res['ok'] as bool? ?? false) || (res['success'] as bool? ?? false);
    if (ok) {
      widget.store.loadStories();
      Navigator.of(context).pop();
      return;
    }
    final err = (res['error'] as String?) ??
        (res['message'] as String?) ??
        'Failed to publish story.';
    setState(() {
      _submitting = false;
      _errorText = err.isNotEmpty ? err : 'Failed to publish story.';
    });
  }

  bool _detectVideo(String path) {
    final lower = path.toLowerCase();
    for (final ext in _videoExts) {
      if (lower.endsWith(ext)) {
        return true;
      }
    }
    return false;
  }

  String _basename(String path) {
    final idx = path.lastIndexOf(Platform.pathSeparator);
    return idx >= 0 ? path.substring(idx + 1) : path;
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) {
      return '';
    }
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  void _pickMedia() {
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
      if (paths.isEmpty || !mounted) {
        return;
      }
      final path = paths.first;
      final isVid = _detectVideo(path);
      int size = 0;
      try {
        size = File(path).lengthSync();
      } catch (_) {}
      setState(() {
        _selectedPath = path;
        _isVideo = isVid;
        _fileBytes = size;
        _videoThumbBytes = null;
        _extractingThumb = isVid;
        _errorText = null;
      });
      if (isVid) {
        unawaited(_extractVideoThumbnail(path));
      } else {
        _thumbSeq++;
      }
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: true);
  }

  Future<void> _extractVideoThumbnail(String videoPath) async {
    final seq = ++_thumbSeq;
    final tmpPath =
        '${Directory.systemTemp.path}${Platform.pathSeparator}extera_story_thumb_${DateTime.now().microsecondsSinceEpoch}_$seq.jpg';
    Uint8List? bytes;
    try {
      for (final seek in const <String>['0.5', '0']) {
        final res = await Process.run(
          'ffmpeg',
          <String>[
            '-y',
            '-ss',
            seek,
            '-i',
            videoPath,
            '-frames:v',
            '1',
            '-q:v',
            '4',
            tmpPath,
          ],
        );
        final file = File(tmpPath);
        if (res.exitCode == 0 && await file.exists()) {
          final data = await file.readAsBytes();
          if (data.isNotEmpty) {
            bytes = data;
            break;
          }
        }
      }
    } catch (_) {
      // ffmpeg may be absent; fall back to metadata badge cleanly.
    } finally {
      try {
        final f = File(tmpPath);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
    if (!mounted || seq != _thumbSeq) {
      return;
    }
    setState(() {
      _videoThumbBytes = bytes;
      _extractingThumb = false;
    });
  }

  void _submit() {
    final path = _selectedPath;
    if (path == null || path.isEmpty || _submitting) {
      return;
    }
    final peerId = widget.targetPeerId ?? widget.store.session.selfId;
    if (peerId == 0) {
      setState(() => _errorText = 'Account session is not ready.');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    widget.store.sendStory(
      peerId: peerId,
      path: path,
      isVideo: _isVideo,
      caption: _captionCtrl.text.trim(),
      privacy: _privacy,
      period: _period,
      pinned: _pinned,
      noForwards: _noForwards,
    );
  }

  Widget _buildPreviewBox(ExteraPalette p, ExteraConfig cfg, String fontFamily) {
    final path = _selectedPath;
    if (path == null) {
      return Center(
        child: SizedBox(
          width: 176,
          child: AspectRatio(
            aspectRatio: 9 / 16,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pickMedia,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.black.withValues(alpha: 0.035),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: p.accent.withValues(alpha: 0.35),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon('photo', size: 23, color: p.accent),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Select Media',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '9:16 photo or MP4/MOV/WebM',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.4,
                          height: 1.3,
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
        ),
      );
    }

    return Center(
      child: SizedBox(
        width: 176,
        child: AspectRatio(
          aspectRatio: 9 / 16,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0D1117),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: p.divider.withValues(alpha: 0.45),
                width: 1.0,
              ),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (_isVideo) ...<Widget>[
                  if (_videoThumbBytes != null)
                    Image.memory(
                      _videoThumbBytes!,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    )
                  else
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (_extractingThumb)
                              ExteraM3Loader(
                                color: p.accent,
                                size: 30,
                                enabled: cfg.newLoadingStyle,
                              )
                            else
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: p.accent.withValues(alpha: 0.2),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: SolarIcon(
                                  'video',
                                  size: 22,
                                  color: p.accent,
                                ),
                              ),
                            const SizedBox(height: 10),
                            Text(
                              _basename(path),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.8,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_videoThumbBytes != null)
                    Center(
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: const Color(0x9906080D),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const SolarIcon(
                          'play',
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ] else
                  Image.file(
                    File(path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Center(
                      child: SolarIcon('photo', size: 32, color: p.textMuted),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(9, 20, 9, 8),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: <Color>[
                          Color(0xD906080D),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _basename(path),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (_fileBytes > 0)
                          Text(
                            _isVideo
                                ? 'Video · ${_formatBytes(_fileBytes)}'
                                : _formatBytes(_fileBytes),
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 10.4,
                              fontFamily: fontFamily,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: _submitting ? null : _pickMedia,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xB3080B10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const SolarIcon(
                              'edit',
                              size: 12,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Change',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.0,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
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
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final cfg = store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'New Story',
          width: 600,
          maxHeight: 600,
          fontFamily: fontFamily,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final controls = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ExteraTextField(
                      controller: _captionCtrl,
                      palette: p,
                      fontFamily: fontFamily,
                      hintText: 'Add a caption...',
                      maxLines: 3,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Who can view this story',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ExteraPillSelector<String>(
                      palette: p,
                      fontFamily: fontFamily,
                      value: _privacy,
                      onChanged: (v) => setState(() => _privacy = v),
                      options: const <({String value, String label})>[
                        (value: 'everyone', label: 'Everyone'),
                        (value: 'contacts', label: 'Contacts'),
                        (value: 'close_friends', label: 'Close'),
                        (value: 'nobody', label: 'Nobody'),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Duration',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ExteraPillSelector<int>(
                      palette: p,
                      fontFamily: fontFamily,
                      value: _period,
                      onChanged: (v) => setState(() => _period = v),
                      options: const <({int value, String label})>[
                        (value: 21600, label: '6h'),
                        (value: 43200, label: '12h'),
                        (value: 86400, label: '24h'),
                        (value: 172800, label: '48h'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ExteraSectionCard(
                      palette: p,
                      margin: EdgeInsets.zero,
                      radius: cfg.sectionRadius,
                      dividerIndent: 54,
                      children: <Widget>[
                        ExteraSettingsRow(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: 'pin',
                          title: 'Pin to Profile',
                          subtitle: 'Keep visible on your profile after expiry',
                          switchValue: _pinned,
                          md3Controls: cfg.md3Controls,
                          transitionMode: cfg.transitionMode,
                          onSwitchChanged: (v) => setState(() => _pinned = v),
                        ),
                        ExteraSettingsRow(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: 'privacy',
                          title: 'Disable Forwarding',
                          subtitle: 'Prevent screenshots and forwarding',
                          switchValue: _noForwards,
                          md3Controls: cfg.md3Controls,
                          transitionMode: cfg.transitionMode,
                          onSwitchChanged: (v) =>
                              setState(() => _noForwards = v),
                        ),
                      ],
                    ),
                    if (_errorText != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: p.danger.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _errorText!,
                          style: TextStyle(
                            color: p.danger,
                            fontSize: 12.5,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: <Widget>[
                        if (_submitting) ...<Widget>[
                          ExteraM3Loader(
                            color: p.accent,
                            size: 24,
                            enabled: cfg.newLoadingStyle,
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: ExteraPrimaryButton(
                            palette: p,
                            fontFamily: fontFamily,
                            icon: 'send',
                            label: _submitting
                                ? 'Posting Story...'
                                : 'Post Story',
                            onTap: (_selectedPath != null && !_submitting)
                                ? _submit
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
                if (bounds.maxWidth >= 500) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _buildPreviewBox(p, cfg, fontFamily),
                      const SizedBox(width: 16),
                      Expanded(child: controls),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _buildPreviewBox(p, cfg, fontFamily),
                    const SizedBox(height: 14),
                    controls,
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}
