part of '../profile_modal.dart';

class ProfileAutoDeleteTtlCard extends StatelessWidget {
  const ProfileAutoDeleteTtlCard({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.historyTtl,
    required this.canEdit,
    required this.onChanged,
    this.margin = const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
  });

  static const List<({int value, String label})> _ttlOptions =
      <({int value, String label})>[
    (value: 0, label: 'Off'),
    (value: 86400, label: '1d'),
    (value: 604800, label: '1w'),
    (value: 2592000, label: '1m'),
  ];

  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final int historyTtl;
  final bool canEdit;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry margin;

  String _formatTtl(int sec) {
    if (sec <= 0) return 'Off';
    if (sec < 3600) return '${(sec / 60).round()}m';
    if (sec < 86400) return '${(sec / 3600).round()}h';
    final days = (sec / 86400).round();
    if (days == 7) return '1 week';
    if (days == 30 || days == 31) return '1 month';
    return '$days ${days == 1 ? 'day' : 'days'}';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final activeVal =
        _ttlOptions.any((o) => o.value == historyTtl) ? historyTtl : 0;
    return ExteraSectionCard(
      palette: p,
      margin: margin,
      radius: cardRadius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      children: <Widget>[
        Row(
          children: <Widget>[
            SolarIcon('autodelete', size: 17, color: p.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Auto-Delete Messages',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.4,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: historyTtl > 0 ? p.accentSoft : p.hoverRow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _formatTtl(historyTtl),
                style: TextStyle(
                  color: historyTtl > 0 ? p.accent : p.textSecondary,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ],
        ),
        if (canEdit) ...<Widget>[
          const SizedBox(height: 10),
          ExteraPillSelector<int>(
            palette: p,
            fontFamily: fontFamily,
            options: _ttlOptions,
            value: activeVal,
            onChanged: onChanged,
          ),
        ],
      ],
    );
  }
}

class ProfileSimilarChannelsStripCard extends StatelessWidget {
  const ProfileSimilarChannelsStripCard({
    super.key,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.avatarCorners,
    required this.channels,
    required this.onTapChannel,
    this.margin = const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final double avatarCorners;
  final List<SimilarChannelItem> channels;
  final ValueChanged<SimilarChannelItem> onTapChannel;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ExteraSectionCard(
      palette: p,
      margin: margin,
      radius: cardRadius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 9),
          child: Row(
            children: <Widget>[
              SolarIcon('channel', size: 15.5, color: p.accent),
              const SizedBox(width: 7),
              Text(
                'Similar Channels',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.4,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: channels.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final ch = channels[idx];
              return _SimilarChannelStripTile(
                store: store,
                palette: p,
                fontFamily: fontFamily,
                avatarCorners: avatarCorners,
                channel: ch,
                onTap: () => onTapChannel(ch),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SimilarChannelStripTile extends StatefulWidget {
  const _SimilarChannelStripTile({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.avatarCorners,
    required this.channel,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final double avatarCorners;
  final SimilarChannelItem channel;
  final VoidCallback onTap;

  @override
  State<_SimilarChannelStripTile> createState() =>
      _SimilarChannelStripTileState();
}

class _SimilarChannelStripTileState extends State<_SimilarChannelStripTile> {
  bool _hovered = false;

  String _formatSubs(int count) {
    if (count <= 0) return '';
    if (!widget.store.config.disableNumberRounding) {
      if (count >= 1000000) {
        final m = (count / 1000000.0).toStringAsFixed(1);
        return '${m.endsWith('.0') ? m.substring(0, m.length - 2) : m}M subs';
      }
      if (count >= 1000) {
        final k = (count / 1000.0).toStringAsFixed(1);
        return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k}K subs';
      }
    }
    return '${formatGroupedInt(count)} subs';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ch = widget.channel;
    final subsText = _formatSubs(ch.subscribersCount);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 102,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : (p.isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.035)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              PeerAvatar(
                size: 40,
                colorIndex: ch.colorIndex,
                initials: ch.initials,
                avatarCorners: widget.avatarCorners,
                store: widget.store,
                peerId: ch.peerId,
                hasAvatar: ch.hasAvatar,
              ),
              const SizedBox(height: 7),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      ch.title.isNotEmpty ? ch.title : 'Channel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 11.8,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  if (ch.isVerified) ...<Widget>[
                    const SizedBox(width: 3),
                    SolarIcon('verified', size: 12, color: p.accent),
                  ],
                ],
              ),
              if (subsText.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  subsText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 10.4,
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

class ProfileAddToContactsCard extends StatelessWidget {
  const ProfileAddToContactsCard({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.onTap,
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  });

  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final VoidCallback onTap;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return ExteraSectionCard(
      palette: palette,
      margin: margin,
      radius: cardRadius,
      showDividers: false,
      children: <Widget>[
        ExteraSettingsRow(
          palette: palette,
          fontFamily: fontFamily,
          icon: 'contacts',
          iconColor: palette.accent,
          title: 'Add to contacts',
          titleColor: palette.accent,
          onTap: onTap,
        ),
      ],
    );
  }
}

class ProfileInlineMembersCard extends StatelessWidget {
  const ProfileInlineMembersCard({
    super.key,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.avatarCorners,
    required this.members,
    required this.canAddMembers,
    required this.onAddMembers,
    required this.onTapMember,
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final double avatarCorners;
  final List<ChatParticipantItem> members;
  final bool canAddMembers;
  final VoidCallback onAddMembers;
  final ValueChanged<ChatParticipantItem> onTapMember;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ExteraSectionCard(
      palette: p,
      margin: margin,
      radius: cardRadius,
      showDividers: store.config.dividerStyle == DividerStyle.line,
      dividerIndent: 62.0,
      children: <Widget>[
        if (canAddMembers)
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'add',
            iconColor: p.accent,
            title: 'Add Members',
            titleColor: p.accent,
            trailing: Text(
              '${members.length}',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
            onTap: onAddMembers,
          ),
        for (final m in members)
          _ProfileMemberRow(
            store: store,
            palette: p,
            member: m,
            avatarCorners: avatarCorners,
            fontFamily: fontFamily,
            onTap: () => onTapMember(m),
          ),
      ],
    );
  }
}
