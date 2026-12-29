part of '../peer_info_panel.dart';

class _MediaGridTile extends StatefulWidget {
  const _MediaGridTile({
    required this.store,
    required this.palette,
    required this.message,
    required this.isVideo,
    required this.fontFamily,
    required this.onTap,
    this.isGif = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ChatMessage message;
  final bool isVideo;
  final String fontFamily;
  final VoidCallback onTap;
  final bool isGif;

  @override
  State<_MediaGridTile> createState() => _MediaGridTileState();
}

class _MediaGridTileState extends State<_MediaGridTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ValueListenableBuilder<int>(
                valueListenable: widget.store.photoNotifier(m.peerId, m.msgId),
                builder: (context, _, __) {
                  return ValueListenableBuilder<int>(
                    valueListenable:
                        widget.store.docThumbNotifier(m.peerId, m.msgId),
                    builder: (context, _, __) {
                      final bytes = widget.store.photoFor(m.peerId, m.msgId) ??
                          widget.store.docThumbFor(m.peerId, m.msgId);
                      if (bytes != null) {
                        return Image.memory(
                          bytes,
                          cacheWidth: 192,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                          gaplessPlayback: true,
                        );
                      }
                      return ColoredBox(
                        color: p.hoverRow,
                        child: Center(
                          child: SolarIcon(
                            widget.isGif
                                ? 'gif'
                                : (widget.isVideo ? 'video' : 'photo'),
                            size: 22,
                            color: p.iconSecondary,
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              if (widget.isGif)
                Positioned(
                  left: 5,
                  bottom: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x99000000),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'GIF',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                )
              else if (widget.isVideo)
                Positioned(
                  left: 5,
                  bottom: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x99000000),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const SolarIcon(
                          'play',
                          size: 13,
                          color: Colors.white,
                        ),
                        if (m.durationMs > 0) ...<Widget>[
                          const SizedBox(width: 3),
                          Text(
                            _formatMediaDuration(m.durationMs),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (_hovered)
                ColoredBox(
                  color: Colors.black.withValues(alpha: 0.14),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SharedFileRow extends StatefulWidget {
  const _SharedFileRow({
    required this.palette,
    required this.message,
    required this.newLoadingStyle,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final bool newLoadingStyle;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_SharedFileRow> createState() => _SharedFileRowState();
}

class _SharedFileRowState extends State<_SharedFileRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;
    final name = m.fileName.isNotEmpty
        ? m.fileName
        : (m.mediaLabel.isNotEmpty ? m.mediaLabel : 'File');
    final sizeText = _formatMediaFileSize(m.fileSize);
    final subtitle = m.isDownloading
        ? (sizeText.isNotEmpty
            ? '$sizeText · ${(m.downloadProgress * 100).round()}%'
            : '${(m.downloadProgress * 100).round()}%')
        : (sizeText.isNotEmpty
            ? sizeText
            : (m.mimeType.isNotEmpty ? m.mimeType : 'Document'));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: SolarIcon('file', size: 18, color: p.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11.5,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (m.isDownloading)
                ExteraM3Loader(
                  color: p.accent,
                  size: 18,
                  enabled: widget.newLoadingStyle,
                )
              else
                SolarIcon(
                  m.localFilePath.isNotEmpty ? 'save' : 'download',
                  size: 16,
                  color: _hovered ? p.accent : p.iconSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SharedLinkRow extends StatefulWidget {
  const _SharedLinkRow({
    required this.palette,
    required this.message,
    required this.fontFamily,
    required this.onOpenUrl,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final String fontFamily;
  final ValueChanged<String> onOpenUrl;

  @override
  State<_SharedLinkRow> createState() => _SharedLinkRowState();
}

class _SharedLinkRowState extends State<_SharedLinkRow> {
  bool _hovered = false;

  ({String title, String subtitle, String url}) _extractLinkInfo(
    ChatMessage m,
  ) {
    var url = m.webpageUrl.trim();
    if (url.isEmpty) {
      for (final e in m.entities) {
        if (e.type == 'url' || e.type == 'text_url' || e.type == 'custom_url') {
          if (e.data.isNotEmpty) {
            url = e.data.trim();
            break;
          }
          if (e.offset >= 0 && e.offset + e.length <= m.text.length) {
            url = m.text.substring(e.offset, e.offset + e.length).trim();
            break;
          }
        }
      }
    }
    final textTrimmed = m.text.trim();
    if (url.isEmpty) {
      url = textTrimmed;
    }

    final title = m.webpageTitle.trim().isNotEmpty
        ? m.webpageTitle.trim()
        : (m.webpageSite.trim().isNotEmpty
            ? m.webpageSite.trim()
            : (url.isNotEmpty ? url : 'Link'));

    final subtitle = (url.isNotEmpty && url != title)
        ? url
        : (textTrimmed.isNotEmpty && textTrimmed != title ? textTrimmed : '');

    return (
      title: title,
      subtitle: subtitle,
      url: url.isNotEmpty ? url : title,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final info = _extractLinkInfo(widget.message);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onOpenUrl(info.url),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: SolarIcon('link', size: 18, color: p.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      info.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (info.subtitle.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        info.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.5,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SolarIcon(
                'external',
                size: 14,
                color: _hovered ? p.accent : p.iconSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SharedVoiceRow extends StatefulWidget {
  const _SharedVoiceRow({
    required this.palette,
    required this.message,
    required this.voicePlayback,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final VoicePlaybackState? voicePlayback;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_SharedVoiceRow> createState() => _SharedVoiceRowState();
}

class _SharedVoiceRowState extends State<_SharedVoiceRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;
    final vp = widget.voicePlayback;
    final isCurrent = vp != null &&
        !vp.stopped &&
        vp.peerId == m.peerId &&
        vp.msgId == m.msgId;
    final isPlaying = isCurrent && vp.playing && !vp.paused;

    final sender = m.fromName.isNotEmpty
        ? m.fromName
        : (m.isOut ? 'You' : 'Voice message');
    final totalMs =
        (isCurrent && vp.durationMs > 0) ? vp.durationMs : m.durationMs;
    final durationLabel = isCurrent
        ? '${_formatMediaDuration(vp.positionMs)} / ${_formatMediaDuration(totalMs)}'
        : _formatMediaDuration(totalMs);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isPlaying ? p.accent : p.accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  isPlaying ? 'pause' : 'play',
                  size: 16,
                  color: isPlaying ? Colors.white : p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      sender,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      durationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isCurrent ? p.accent : p.textMuted,
                        fontSize: 11.5,
                        fontWeight:
                            isCurrent ? FontWeight.w600 : FontWeight.w400,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatMediaDuration(int durationMs) {
  final totalSeconds = (durationMs / 1000).round().clamp(0, 86400);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = hours > 0 ? minutes.toString().padLeft(2, '0') : '$minutes';
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}

String _formatMediaFileSize(int bytes) {
  if (bytes <= 0) {
    return '';
  }
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

class _PanelMusicRow extends StatefulWidget {
  const _PanelMusicRow({
    required this.palette,
    required this.message,
    required this.voicePlayback,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final VoicePlaybackState? voicePlayback;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_PanelMusicRow> createState() => _PanelMusicRowState();
}

class _PanelMusicRowState extends State<_PanelMusicRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;
    final vp = widget.voicePlayback;
    final isCurrent = vp != null &&
        !vp.stopped &&
        vp.peerId == m.peerId &&
        vp.msgId == m.msgId;
    final isPlaying = isCurrent && vp.playing && !vp.paused;

    final title = m.audioTitle.trim().isNotEmpty
        ? m.audioTitle.trim()
        : (m.fileName.trim().isNotEmpty ? m.fileName.trim() : 'Audio Track');
    final performer = m.audioPerformer.trim().isNotEmpty
        ? m.audioPerformer.trim()
        : (m.fromName.trim().isNotEmpty ? m.fromName.trim() : 'Unknown Artist');
    final totalMs =
        (isCurrent && vp.durationMs > 0) ? vp.durationMs : m.durationMs;
    final durLabel = totalMs > 0 ? _formatMediaDuration(totalMs) : '';
    final subtitle = durLabel.isNotEmpty ? '$performer · $durLabel' : performer;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isPlaying ? p.accent : p.accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  isPlaying ? 'pause' : 'play',
                  size: 15,
                  color: isPlaying ? Colors.white : p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isCurrent ? p.accent : p.textMuted,
                        fontSize: 11.5,
                        fontWeight:
                            isCurrent ? FontWeight.w600 : FontWeight.w400,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
