part of '../profile_modal.dart';

class _CommonGroupRow extends StatefulWidget {
  const _CommonGroupRow({
    required this.store,
    required this.palette,
    required this.group,
    required this.avatarCorners,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final CommonGroupItem group;
  final double avatarCorners;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_CommonGroupRow> createState() => _CommonGroupRowState();
}

class _CommonGroupRowState extends State<_CommonGroupRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final g = widget.group;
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
              PeerAvatar(
                size: 40,
                colorIndex: g.colorIndex,
                initials: g.initials,
                store: widget.store,
                peerId: g.peerId,
                hasAvatar: g.hasAvatar,
                avatarCorners: widget.avatarCorners,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      g.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.8,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (g.membersCount > 0) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        '${_PeerProfileModalState._formatCount(g.membersCount)} members',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.0,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SolarIcon('chevron_right', size: 16, color: p.iconSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileBioRow extends StatefulWidget {
  const _ProfileBioRow({
    required this.palette,
    required this.fontFamily,
    required this.value,
    required this.label,
    required this.copied,
    required this.onTap,
    this.onTapUsername,
    this.onTapUrl,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String value;
  final String label;
  final bool copied;
  final VoidCallback onTap;
  final ValueChanged<String>? onTapUsername;
  final ValueChanged<String>? onTapUrl;

  @override
  State<_ProfileBioRow> createState() => _ProfileBioRowState();
}

class _ProfileBioRowState extends State<_ProfileBioRow> {
  static final RegExp _kEntityRegex = RegExp(
    r'(https?:\/\/[^\s]+|t\.me\/[^\s]+|@[A-Za-z0-9_]{3,})',
    caseSensitive: false,
  );

  bool _hovered = false;
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  List<InlineSpan> _buildRichBioSpans(TextStyle baseStyle, Color linkColor) {
    _disposeRecognizers();
    final raw = widget.value;
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _kEntityRegex.allMatches(raw)) {
      if (match.start > cursor) {
        spans.addAll(
          buildAppleEmojiSpans(
            raw.substring(cursor, match.start),
            style: baseStyle,
          ),
        );
      }
      var token = match.group(0)!;
      var trailing = '';
      while (token.isNotEmpty &&
          RegExp(r'[.,;:!?\)\]]').hasMatch(token[token.length - 1])) {
        trailing = token[token.length - 1] + trailing;
        token = token.substring(0, token.length - 1);
      }
      if (token.isNotEmpty) {
        final isMention = token.startsWith('@');
        final recognizer = TapGestureRecognizer()
          ..onTap = () {
            if (isMention) {
              if (widget.onTapUsername != null) {
                widget.onTapUsername!(token);
              }
            } else {
              final url =
                  token.toLowerCase().startsWith('http') ? token : 'https://$token';
              if (widget.onTapUrl != null) {
                widget.onTapUrl!(url);
              }
            }
          };
        _recognizers.add(recognizer);
        spans.add(
          TextSpan(
            text: token,
            style: baseStyle.copyWith(color: linkColor),
            recognizer: recognizer,
          ),
        );
      }
      if (trailing.isNotEmpty) {
        spans.add(TextSpan(text: trailing, style: baseStyle));
      }
      cursor = match.end;
    }
    if (cursor < raw.length) {
      spans.addAll(
        buildAppleEmojiSpans(raw.substring(cursor), style: baseStyle),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final baseStyle = TextStyle(
      color: p.textPrimary,
      fontSize: 14.0,
      fontWeight: FontWeight.w400,
      height: 1.32,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: _buildRichBioSpans(baseStyle, p.accent),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.label,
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
              const SizedBox(width: 8),
              if (widget.copied)
                _CopiedBadge(palette: p, fontFamily: widget.fontFamily)
              else
                AnimatedOpacity(
                  opacity: _hovered ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 120),
                  child: SolarIcon('copy', size: 15, color: p.iconSecondary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileMemberRow extends StatefulWidget {
  const _ProfileMemberRow({
    required this.store,
    required this.palette,
    required this.member,
    required this.avatarCorners,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ChatParticipantItem member;
  final double avatarCorners;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_ProfileMemberRow> createState() => _ProfileMemberRowState();
}

class _ProfileMemberRowState extends State<_ProfileMemberRow> {
  bool _hovered = false;

  String? _badgeLabel(ChatParticipantItem m) {
    if (m.role == 'creator') {
      return m.rank.isNotEmpty ? m.rank : 'Owner';
    }
    if (m.role == 'admin') {
      return m.rank.isNotEmpty ? m.rank : 'Admin';
    }
    if (m.rank.isNotEmpty) {
      return m.rank;
    }
    return null;
  }

  Color _badgeColor(ChatParticipantItem m, ExteraPalette p) {
    if (m.role == 'creator') {
      return const Color(0xFF8E6CEF);
    }
    if (m.role == 'admin') {
      return const Color(0xFF2A82F0);
    }
    return p.accent;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.member;
    final displayName = m.name.trim().isNotEmpty ? m.name.trim() : 'User';
    final badge = _badgeLabel(m);
    final fallbackSub = m.username.isNotEmpty
        ? '@${m.username}'
        : (m.role == 'creator'
            ? 'Owner'
            : (m.role == 'admin' ? 'Admin' : 'Member'));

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
              PeerAvatar(
                size: 40,
                colorIndex: m.colorIndex,
                initials: m.initials,
                store: widget.store,
                peerId: m.peerId,
                hasAvatar: m.hasAvatar,
                avatarCorners: widget.avatarCorners,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          displayName,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    ValueListenableBuilder<({bool isOnline, String onlineText})>(
                      valueListenable: widget.store.onlineNotifier(m.peerId),
                      builder: (context, _, __) {
                        final isOnline = widget.store.isPeerOnline(m.peerId);
                        final onlineText = widget.store.onlineTextFor(m.peerId);
                        final subtitle = onlineText.isNotEmpty
                            ? onlineText
                            : (isOnline ? 'online' : fallbackSub);
                        final onlineVisual =
                            isOnline || subtitle == 'online';
                        return Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color:
                                onlineVisual ? p.onlineDot : p.textSecondary,
                            fontSize: 12.0,
                            fontWeight: onlineVisual
                                ? FontWeight.w500
                                : FontWeight.w400,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              if (badge != null) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _badgeColor(m, p).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _badgeColor(m, p),
                      fontSize: 10.8,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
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

List<String> secondaryUsernamesFor(PeerInfo? info, String primaryUsername) {
  if (info == null || info.usernames.isEmpty) {
    return const <String>[];
  }
  final primary = primaryUsername.trim().replaceFirst(RegExp(r'^@+'), '').toLowerCase();
  final seen = <String>{if (primary.isNotEmpty) primary};
  final result = <String>[];
  for (final raw in info.usernames) {
    final clean = raw.trim().replaceFirst(RegExp(r'^@+'), '');
    if (clean.isEmpty) {
      continue;
    }
    final key = clean.toLowerCase();
    if (seen.add(key)) {
      result.add('@$clean');
    }
  }
  return result;
}

class ProfileUsernameRow extends StatefulWidget {
  const ProfileUsernameRow({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.primaryUsername,
    required this.secondaryUsernames,
    required this.onTap,
    this.onTapSecondaryUsername,
    this.onTapQr,
    this.copied = false,
    this.trailing,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String primaryUsername;
  final List<String> secondaryUsernames;
  final VoidCallback onTap;
  final ValueChanged<String>? onTapSecondaryUsername;
  final VoidCallback? onTapQr;
  final bool copied;
  final Widget? trailing;

  @override
  State<ProfileUsernameRow> createState() => _ProfileUsernameRowState();
}

class _ProfileUsernameRowState extends State<ProfileUsernameRow> {
  bool _hovered = false;
  final List<TapGestureRecognizer> _secondaryRecognizers =
      <TapGestureRecognizer>[];

  void _disposeSecondaryRecognizers() {
    for (final r in _secondaryRecognizers) {
      r.dispose();
    }
    _secondaryRecognizers.clear();
  }

  @override
  void dispose() {
    _disposeSecondaryRecognizers();
    super.dispose();
  }

  List<InlineSpan> _buildSecondarySpans(ExteraPalette p) {
    _disposeSecondaryRecognizers();
    final spans = <InlineSpan>[
      TextSpan(
        text: 'also ',
        style: TextStyle(
          color: p.textSecondary,
          fontSize: 12.2,
          fontFamily: widget.fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      ),
    ];
    for (var i = 0; i < widget.secondaryUsernames.length; i++) {
      if (i > 0) {
        spans.add(
          TextSpan(
            text: ', ',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.2,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        );
      }
      final u = widget.secondaryUsernames[i];
      TapGestureRecognizer? rec;
      if (widget.onTapSecondaryUsername != null) {
        rec = TapGestureRecognizer()
          ..onTap = () => widget.onTapSecondaryUsername!(u);
        _secondaryRecognizers.add(rec);
      }
      spans.add(
        TextSpan(
          text: u,
          style: TextStyle(
            color: p.accent,
            fontSize: 12.2,
            fontWeight: FontWeight.w500,
            fontFamily: widget.fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
          recognizer: rec,
        ),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final hasSecondary = widget.secondaryUsernames.isNotEmpty;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          color: _hovered ? p.hoverRow : Colors.transparent,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      widget.primaryUsername,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (hasSecondary)
                      Text.rich(
                        TextSpan(children: _buildSecondarySpans(p)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      )
                    else
                      Text(
                        'Username',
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
              if (widget.trailing != null) ...<Widget>[
                const SizedBox(width: 8),
                widget.trailing!,
              ] else ...<Widget>[
                if (widget.copied) ...<Widget>[
                  const SizedBox(width: 8),
                  _CopiedBadge(
                    palette: p,
                    fontFamily: widget.fontFamily ?? '',
                  ),
                ] else ...<Widget>[
                  const SizedBox(width: 8),
                  AnimatedOpacity(
                    opacity: _hovered ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 120),
                    child: SolarIcon('copy', size: 15, color: p.iconSecondary),
                  ),
                ],
                if (widget.onTapQr != null) ...<Widget>[
                  const SizedBox(width: 6),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Tooltip(
                      message: 'QR Code',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onTapQr,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: SolarIcon('qr', size: 22, color: p.accent),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileHoverCopyRow extends StatefulWidget {
  const ProfileHoverCopyRow({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.copied = false,
    this.showCopyOnHover = true,
    this.persistentTrailing,
    this.icon,
    this.leading,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool copied;
  final bool showCopyOnHover;
  final Widget? persistentTrailing;
  final String? icon;
  final Widget? leading;

  @override
  State<ProfileHoverCopyRow> createState() => _ProfileHoverCopyRowState();
}

class _ProfileHoverCopyRowState extends State<ProfileHoverCopyRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final Widget? trailing;
    if (widget.copied) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (widget.persistentTrailing != null) ...<Widget>[
            widget.persistentTrailing!,
            const SizedBox(width: 6),
          ],
          _CopiedBadge(palette: p, fontFamily: widget.fontFamily),
        ],
      );
    } else if (widget.persistentTrailing != null) {
      trailing = widget.persistentTrailing!;
    } else if (widget.showCopyOnHover) {
      trailing = IgnorePointer(
        child: AnimatedOpacity(
          opacity: _hovered ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 120),
          child: SolarIcon('copy', size: 15, color: p.iconSecondary),
        ),
      );
    } else {
      trailing = null;
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSettingsRow(
        palette: p,
        fontFamily: widget.fontFamily,
        icon: widget.icon,
        leading: widget.leading,
        title: widget.title,
        subtitle: widget.subtitle,
        onTap: widget.onTap,
        trailing: trailing,
      ),
    );
  }
}
