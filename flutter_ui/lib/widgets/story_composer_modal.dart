import 'dart:async';
import 'dart:io';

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
  int _pickSeq = 0;

  String? _selectedPath;
  bool _isVideo = false;
  int _fileBytes = 0;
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
      int size = 0;
      try {
        size = File(path).lengthSync();
      } catch (_) {}
      setState(() {
        _selectedPath = path;
        _isVideo = _detectVideo(path);
        _fileBytes = size;
        _errorText = null;
      });
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: true);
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
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _pickMedia,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            height: 170,
            decoration: BoxDecoration(
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.035),
              borderRadius: BorderRadius.circular(18),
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
                const SizedBox(height: 10),
                Text(
                  'Select Photo or Video',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Photos and MP4/MOV/WebM videos',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.0,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      height: 184,
      decoration: BoxDecoration(
        color: const Color(0xFF0D1117),
        borderRadius: BorderRadius.circular(18),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (_isVideo)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: p.accent.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon('video', size: 24, color: p.accent),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _basename(path),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (_fileBytes > 0) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        _formatBytes(_fileBytes),
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11.8,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            Image.file(
              File(path),
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Center(
                child: SolarIcon('photo', size: 32, color: p.textMuted),
              ),
            ),
          Positioned(
            top: 10,
            right: 10,
            child: GestureDetector(
              onTap: _submitting ? null : _pickMedia,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xB3080B10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SolarIcon('edit', size: 13, color: Colors.white),
                      const SizedBox(width: 5),
                      Text(
                        'Change',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.8,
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
          width: 460,
          maxHeight: 690,
          fontFamily: fontFamily,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildPreviewBox(p, cfg, fontFamily),
                const SizedBox(height: 12),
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
                      onSwitchChanged: (v) => setState(() => _noForwards = v),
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
                        label: _submitting ? 'Posting Story...' : 'Post Story',
                        onTap: (_selectedPath != null && !_submitting)
                            ? _submit
                            : null,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
