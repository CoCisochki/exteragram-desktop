part of '../channel_stats_modal.dart';

class _KpiSpec {
  const _KpiSpec({
    required this.label,
    required this.icon,
    required this.current,
    required this.previous,
    this.isPercent = false,
    this.subtitleOverride,
  });

  final String label;
  final String icon;
  final double current;
  final double previous;
  final bool isPercent;
  final String? subtitleOverride;
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.spec,
    required this.palette,
    required this.fontFamily,
  });

  final _KpiSpec spec;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final hasDelta = !spec.isPercent && spec.previous > 0;
    final delta = spec.current - spec.previous;
    final pct = hasDelta ? (delta / spec.previous) * 100.0 : 0.0;
    final isPositive = delta >= 0;
    final badgeColor = delta == 0
        ? p.textSecondary
        : (isPositive ? p.onlineDot : p.danger);

    final valueText = spec.isPercent
        ? '${spec.current.toStringAsFixed(1)}%'
        : _formatCompactNumber(spec.current);

    final deltaPrefix = delta > 0 ? '+' : '';
    final deltaText = hasDelta
        ? '$deltaPrefix${_formatCompactNumber(delta)} '
            '($deltaPrefix${pct.toStringAsFixed(1)}%)'
        : (spec.subtitleOverride ?? '');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              SolarIcon(spec.icon, size: 14.5, color: p.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  spec.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            valueText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 20.0,
              fontWeight: FontWeight.w700,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          if (deltaText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                deltaText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: badgeColor,
                  fontSize: 10.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecentPostRow extends StatefulWidget {
  const _RecentPostRow({
    required this.post,
    required this.palette,
    required this.fontFamily,
    this.onTap,
  });

  final ChannelStatsPostItem post;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback? onTap;

  @override
  State<_RecentPostRow> createState() => _RecentPostRowState();
}

class _RecentPostRowState extends State<_RecentPostRow> {
  bool _hovered = false;

  String _formatDate(int sec) {
    if (sec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(sec * 1000).toLocal();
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
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} · $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final post = widget.post;
    final title = post.preview.trim().isNotEmpty
        ? post.preview.trim()
        : (post.isStory ? 'Story #${post.msgId}' : 'Post #${post.msgId}');
    final dateText = _formatDate(post.date);

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: (_hovered && widget.onTap != null)
              ? p.hoverRow
              : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  post.isStory ? 'play' : 'channel',
                  size: 16,
                  color: p.accent,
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
                        fontSize: 13.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (dateText.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        dateText,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.4,
                          fontFamily: widget.fontFamily,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _PostStatPill(
                    icon: 'eye',
                    value: _formatCompactNumber(post.views.toDouble()),
                    palette: p,
                    fontFamily: widget.fontFamily,
                  ),
                  const SizedBox(width: 6),
                  _PostStatPill(
                    icon: 'forward',
                    value: _formatCompactNumber(post.forwards.toDouble()),
                    palette: p,
                    fontFamily: widget.fontFamily,
                  ),
                  const SizedBox(width: 6),
                  _PostStatPill(
                    icon: 'reactions',
                    value: _formatCompactNumber(post.reactions.toDouble()),
                    palette: p,
                    fontFamily: widget.fontFamily,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PostStatPill extends StatelessWidget {
  const _PostStatPill({
    required this.icon,
    required this.value,
    required this.palette,
    required this.fontFamily,
  });

  final String icon;
  final String value;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: palette.hoverRow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon(icon, size: 12.5, color: palette.textSecondary),
          const SizedBox(width: 4),
          Text(
            value,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 11.2,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
            ),
          ),
        ],
      ),
    );
  }
}

class _TopPosterRow extends StatelessWidget {
  const _TopPosterRow({
    required this.poster,
    required this.store,
    required this.palette,
    required this.fontFamily,
  });

  final ChannelStatsPosterItem poster;
  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: <Widget>[
          PeerAvatar(
            size: 36,
            colorIndex: poster.colorIndex,
            initials: poster.initials,
            avatarCorners: store.config.avatarCorners,
            store: store,
            peerId: poster.peerId,
            hasAvatar: poster.peerId != 0,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  poster.name.isNotEmpty
                      ? poster.name
                      : 'User ${poster.peerId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${poster.messagesCount} messages · ${poster.avgChars} avg chars',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.6,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _formatCompactNumber(double value) {
  final abs = value.abs();
  if (abs >= 1000000) {
    final v = (value / 1000000.0).toStringAsFixed(1);
    return '${v.endsWith('.0') ? v.substring(0, v.length - 2) : v}M';
  }
  if (abs >= 1000) {
    final v = (value / 1000.0).toStringAsFixed(1);
    return '${v.endsWith('.0') ? v.substring(0, v.length - 2) : v}K';
  }
  if (value == value.roundToDouble()) {
    return '${value.round()}';
  }
  return value.toStringAsFixed(1);
}

String _formatChartValue(double value, {required bool isPercent}) {
  if (isPercent) {
    return '${value.toStringAsFixed(1)}%';
  }
  return _formatCompactNumber(value);
}
