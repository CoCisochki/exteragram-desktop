part of '../profile_modal.dart';

class ProfileBusinessHoursRow extends StatefulWidget {
  const ProfileBusinessHoursRow({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.summary,
    this.isOpen,
    this.weekLines = const <String>[],
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String summary;
  final bool? isOpen;
  final List<String> weekLines;

  @override
  State<ProfileBusinessHoursRow> createState() =>
      _ProfileBusinessHoursRowState();
}

class _ProfileBusinessHoursRowState extends State<ProfileBusinessHoursRow> {
  bool _expanded = false;
  bool _hovered = false;

  List<String> _scheduleLines() {
    if (widget.weekLines.isNotEmpty) {
      return widget.weekLines
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
    }
    final raw = widget.summary.trim();
    if (raw.isEmpty) {
      return const <String>[];
    }
    return raw
        .split(RegExp(r'[\n;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }

  ({String day, String hours}) _splitDayLine(String line) {
    final tabIdx = line.indexOf('\t');
    if (tabIdx > 0) {
      return (
        day: line.substring(0, tabIdx).trim(),
        hours: line.substring(tabIdx + 1).trim(),
      );
    }
    final colonMatch = RegExp(r'^([A-Za-z]+)\s*[:\-–]\s*(.+)$').firstMatch(line);
    if (colonMatch != null) {
      return (
        day: colonMatch.group(1)!.trim(),
        hours: colonMatch.group(2)!.trim(),
      );
    }
    return (day: line, hours: '');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final lines = _scheduleLines();
    final hasSchedule = lines.isNotEmpty;
    final statusText = widget.isOpen == null
        ? 'Business Hours'
        : (widget.isOpen! ? 'Open' : 'Closed');
    final statusColor = widget.isOpen == null
        ? p.textPrimary
        : (widget.isOpen! ? const Color(0xFF34C759) : const Color(0xFFEF4444));
    final todaySummary =
        widget.summary.trim().isNotEmpty ? widget.summary.trim() : (lines.isNotEmpty ? lines.first : '');

    return MouseRegion(
      cursor: hasSchedule ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: hasSchedule
            ? () => setState(() => _expanded = !_expanded)
            : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          color: _hovered && hasSchedule ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          statusText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 14.2,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Business hours',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.2,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (todaySummary.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 168),
                      child: Text(
                        todaySummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.2,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ],
                  if (hasSchedule) ...<Widget>[
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _expanded ? 0.75 : 0.25,
                      duration: const Duration(milliseconds: 160),
                      child: SolarIcon(
                        'chevron_right',
                        size: 14,
                        color: p.iconSecondary,
                      ),
                    ),
                  ],
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: (_expanded && lines.isNotEmpty)
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: p.isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : Colors.black.withValues(alpha: 0.03),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              for (var i = 0; i < lines.length; i++) ...<Widget>[
                                if (i > 0) const SizedBox(height: 5),
                                Builder(
                                  builder: (context) {
                                    final parsed = _splitDayLine(lines[i]);
                                    if (parsed.hours.isEmpty) {
                                      return Text(
                                        parsed.day,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 12.2,
                                          fontFamily: widget.fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      );
                                    }
                                    return Row(
                                      children: <Widget>[
                                        Text(
                                          parsed.day,
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 12.2,
                                            fontWeight: FontWeight.w500,
                                            fontFamily: widget.fontFamily,
                                            fontFamilyFallback:
                                                ExteraTypography.fallbackChain,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            parsed.hours,
                                            textAlign: TextAlign.right,
                                            style: TextStyle(
                                              color: p.textSecondary,
                                              fontSize: 12.2,
                                              fontFamily: widget.fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography.fallbackChain,
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PersonalChannelCard extends StatefulWidget {
  const PersonalChannelCard({
    super.key,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.channelId,
    required this.title,
    required this.subscribersCount,
    required this.preview,
    required this.dateUnix,
    required this.colorIndex,
    required this.onTap,
    this.photoId = 0,
    this.postMsgId = 0,
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    this.radius = 20.0,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final int channelId;
  final String title;
  final int subscribersCount;
  final String preview;
  final int dateUnix;
  final int photoId;
  final int postMsgId;
  final int colorIndex;
  final VoidCallback onTap;
  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  State<PersonalChannelCard> createState() => _PersonalChannelCardState();
}

class _PersonalChannelCardState extends State<PersonalChannelCard> {
  static final RegExp _kMediaPrefixRegex = RegExp(
    r'^(Photo|Video|GIF|Sticker|Voice message|Video message|Document|Audio)\b',
  );

  bool _hovered = false;

  String _initials(String name) {
    final t = name.trim();
    if (t.isEmpty) return '#';
    return t.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final subLabel = widget.subscribersCount > 0
        ? '${formatGroupedInt(widget.subscribersCount)} ${widget.subscribersCount == 1 ? 'subscriber' : 'subscribers'}'
        : '';
    final dateLabel = formatChannelPostDate(widget.dateUnix);
    final previewText =
        widget.preview.trim().isNotEmpty ? widget.preview.trim() : 'Open channel';
    final mediaMatch = _kMediaPrefixRegex.firstMatch(previewText);
    final mediaPrefix = mediaMatch?.group(0) ?? '';
    final mediaRest = mediaPrefix.isNotEmpty
        ? previewText.substring(mediaPrefix.length)
        : previewText;
    final hasPostMedia = widget.photoId != 0 || mediaPrefix.isNotEmpty;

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
            onTap: widget.onTap,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 13),
              color: _hovered ? p.hoverRow : Colors.transparent,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        'Channel',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 13.0,
                          fontWeight: FontWeight.w600,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      if (subLabel.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: p.accent.withValues(alpha: p.isDark ? 0.18 : 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            subLabel,
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 10.8,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      PeerAvatar(
                        size: 44,
                        colorIndex: widget.colorIndex,
                        initials: _initials(widget.title),
                        store: widget.store,
                        peerId: widget.channelId,
                        avatarCorners: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: buildAppleEmojiSpans(
                                        widget.title,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 14.2,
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
                                ),
                                if (dateLabel.isNotEmpty) ...<Widget>[
                                  const SizedBox(width: 6),
                                  SolarIcon(
                                    'check_double',
                                    size: 13,
                                    color: p.accent,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    dateLabel,
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 11.4,
                                      fontFamily: widget.fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: <Widget>[
                                if (hasPostMedia) ...<Widget>[
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: widget.postMsgId != 0
                                        ? ValueListenableBuilder<int>(
                                            valueListenable: widget.store
                                                .photoNotifier(
                                                    widget.channelId,
                                                    widget.postMsgId),
                                            builder: (context, _, __) {
                                              return ValueListenableBuilder<int>(
                                                valueListenable: widget.store
                                                    .docThumbNotifier(
                                                        widget.channelId,
                                                        widget.postMsgId),
                                                builder: (context, _, __) {
                                                  final bytes = widget.store
                                                          .photoFor(
                                                              widget.channelId,
                                                              widget
                                                                  .postMsgId) ??
                                                      widget.store.docThumbFor(
                                                          widget.channelId,
                                                          widget.postMsgId);
                                                  if (bytes != null) {
                                                    return Image.memory(
                                                      bytes,
                                                      width: 16,
                                                      height: 16,
                                                      cacheWidth: 48,
                                                      fit: BoxFit.cover,
                                                      gaplessPlayback: true,
                                                    );
                                                  }
                                                  return PeerAvatar(
                                                    size: 16,
                                                    colorIndex:
                                                        widget.colorIndex,
                                                    initials: _initials(
                                                        widget.title),
                                                    store: widget.store,
                                                    peerId: widget.channelId,
                                                    avatarCorners: 4,
                                                  );
                                                },
                                              );
                                            },
                                          )
                                        : PeerAvatar(
                                            size: 16,
                                            colorIndex: widget.colorIndex,
                                            initials: _initials(widget.title),
                                            store: widget.store,
                                            peerId: widget.channelId,
                                            avatarCorners: 4,
                                          ),
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: <InlineSpan>[
                                        if (mediaPrefix.isNotEmpty)
                                          TextSpan(
                                            text: mediaPrefix,
                                            style: TextStyle(
                                              color: p.accent,
                                              fontSize: 12.8,
                                              fontWeight: FontWeight.w500,
                                              fontFamily: widget.fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                        if (mediaRest.isNotEmpty)
                                          ...buildAppleEmojiSpans(
                                            mediaRest,
                                            style: TextStyle(
                                              color: p.textSecondary,
                                              fontSize: 12.8,
                                              fontFamily: widget.fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                      ],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
