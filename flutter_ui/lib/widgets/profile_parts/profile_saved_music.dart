part of '../profile_modal.dart';

class ProfileSavedMusicCard extends StatefulWidget {
  const ProfileSavedMusicCard({
    super.key,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.peerId,
    required this.tracks,
    this.hasCollectible = false,
    this.patternDocId = 0,
    this.patternColor = Colors.white,
    this.compact = false,
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    this.radius = 20.0,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final int peerId;
  final List<SavedMusicTrack> tracks;
  final bool hasCollectible;
  final int patternDocId;
  final Color patternColor;
  final bool compact;
  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  State<ProfileSavedMusicCard> createState() => _ProfileSavedMusicCardState();
}

class _ProfileSavedMusicCardState extends State<ProfileSavedMusicCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (widget.tracks.isEmpty) {
      return const SizedBox.shrink();
    }
    final p = widget.palette;
    final lead = widget.tracks.first;
    final title = lead.title.trim().isNotEmpty
        ? lead.title.trim()
        : (lead.fileName.trim().isNotEmpty ? lead.fileName.trim() : 'Audio Track');
    final performer = lead.performer.trim().isNotEmpty
        ? lead.performer.trim()
        : (lead.durationSec > 0
            ? _formatSavedMusicDuration(lead.durationSec)
            : 'Saved Music');
    final artSize = widget.compact ? 38.0 : 46.0;
    final artRadius = widget.compact ? 10.0 : 12.0;

    return ExteraSectionCard(
      palette: p,
      margin: widget.margin,
      radius: widget.radius,
      showDividers: false,
      children: <Widget>[
        MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showSavedMusicPlaylistDialog(
              context,
              widget.store,
              peerId: widget.peerId,
              tracks: widget.tracks,
            ),
            child: Stack(
              children: <Widget>[
                if (widget.hasCollectible && widget.patternDocId != 0)
                  Positioned(
                    right: -10,
                    top: -12,
                    bottom: -12,
                    width: 170,
                    child: IgnorePointer(
                      child: TelegramGiftPatternOverlay(
                        store: widget.store,
                        patternDocId: widget.patternDocId,
                        patternColor: widget.patternColor,
                        small: true,
                        opacityScale: 0.42,
                      ),
                    ),
                  ),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 12 : 16,
                    vertical: widget.compact ? 10 : 12,
                  ),
                  color: _hovered ? p.hoverRow : Colors.transparent,
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: artSize,
                        height: artSize,
                        decoration: BoxDecoration(
                          color: p.isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(artRadius),
                        ),
                        alignment: Alignment.center,
                        child: CustomPaint(
                          size: Size.square(artSize * 0.56),
                          painter: _SavedMusicDiscPainter(
                            color: p.isDark
                                ? Colors.white.withValues(alpha: 0.28)
                                : p.textSecondary.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text.rich(
                              TextSpan(
                                children: buildAppleEmojiSpans(
                                  title,
                                  style: TextStyle(
                                    color: p.isDark ? Colors.white : p.textPrimary,
                                    fontSize: widget.compact ? 13.4 : 14.5,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text.rich(
                              TextSpan(
                                children: buildAppleEmojiSpans(
                                  performer,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: widget.compact ? 12.0 : 13.0,
                                    fontWeight: FontWeight.w400,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SavedMusicDiscPainter extends CustomPainter {
  const _SavedMusicDiscPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2;
    final outerPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, outerPaint);

    final innerRingPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.34, innerRingPaint);

    final centerDotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.14, centerDotPaint);
  }

  @override
  bool shouldRepaint(covariant _SavedMusicDiscPainter oldDelegate) =>
      oldDelegate.color != color;
}

String _formatSavedMusicDuration(int durationSec) {
  if (durationSec <= 0) {
    return '';
  }
  final mins = durationSec ~/ 60;
  final secs = (durationSec % 60).toString().padLeft(2, '0');
  return '$mins:$secs';
}

ChatMessage? _findMatchingMusicMessage(
  ChatStore store,
  int peerId,
  int docId,
) {
  if (docId == 0) {
    return null;
  }
  for (final m in store.sharedMediaFor(peerId, 'music')) {
    if (m.docId == docId) {
      return m;
    }
  }
  final selfId = store.session.selfId;
  if (selfId != 0 && selfId != peerId) {
    for (final m in store.sharedMediaFor(selfId, 'music')) {
      if (m.docId == docId) {
        return m;
      }
    }
  }
  for (final m in store.messages) {
    if (m.docId == docId) {
      return m;
    }
  }
  return null;
}

Future<void> showSavedMusicPlaylistDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required List<SavedMusicTrack> tracks,
}) {
  final p = store.palette;
  final config = store.config;
  final fontFamily = ExteraTypography.fontFamily(config.fontMode);

  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => ExteraDialogShell(
      palette: p,
      config: config,
      title: 'Your Playlist',
      width: 420,
      maxHeight: 540,
      fontFamily: fontFamily,
      child: ListenableBuilder(
        listenable: store.voicePlaybackNotifier,
        builder: (ctx, _) {
          final vp = store.voicePlaybackNotifier.value;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
            child: ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: 18,
              showDividers: true,
              dividerIndent: 68,
              children: <Widget>[
                for (final track in tracks)
                  _SavedPlaylistTrackRow(
                    store: store,
                    palette: p,
                    fontFamily: fontFamily,
                    peerId: peerId,
                    track: track,
                    voicePlayback: vp,
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _SavedPlaylistTrackRow extends StatefulWidget {
  const _SavedPlaylistTrackRow({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.peerId,
    required this.track,
    required this.voicePlayback,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final int peerId;
  final SavedMusicTrack track;
  final VoicePlaybackState? voicePlayback;

  @override
  State<_SavedPlaylistTrackRow> createState() => _SavedPlaylistTrackRowState();
}

class _SavedPlaylistTrackRowState extends State<_SavedPlaylistTrackRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final t = widget.track;
    final match = _findMatchingMusicMessage(
      widget.store,
      widget.peerId,
      t.docId,
    );
    final vp = widget.voicePlayback;
    final isCurrent = match != null &&
        vp != null &&
        !vp.stopped &&
        vp.peerId == match.peerId &&
        vp.msgId == match.msgId;
    final isPlaying = isCurrent && vp.playing && !vp.paused;

    final title = t.title.trim().isNotEmpty
        ? t.title.trim()
        : (t.fileName.trim().isNotEmpty ? t.fileName.trim() : 'Audio Track');
    final performer =
        t.performer.trim().isNotEmpty ? t.performer.trim() : 'Unknown Artist';
    final durLabel = _formatSavedMusicDuration(t.durationSec);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (match != null) {
            widget.store.playAudioFromPlaylist(match);
          } else {
            if (widget.peerId != 0) {
              widget.store.loadSharedMedia(widget.peerId, 'music');
            }
            widget.store.showToast('Open track in chat to play audio');
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: p.accent,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  isPlaying ? 'pause' : 'play',
                  size: 18,
                  color: p.onAccent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          title,
                          style: TextStyle(
                            color: p.isDark ? Colors.white : p.textPrimary,
                            fontSize: 14.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          performer,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w400,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (durLabel.isNotEmpty) ...<Widget>[
                const SizedBox(width: 10),
                Text(
                  durLabel,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
