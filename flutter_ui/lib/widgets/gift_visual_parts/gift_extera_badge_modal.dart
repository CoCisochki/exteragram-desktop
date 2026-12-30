part of '../gift_visual_helpers.dart';

const Set<String> _kGenericExteraBadgeTexts = <String>{
  'exteraGram Developer',
  'Official exteraGram Channel',
  'exteraGram Supporter',
  'exteraGram Supporter Channel',
  'Verified exteraGram Badge',
  'exteraGram Custom Badge',
};

Future<void> showExteraBadgePerksModal(
  BuildContext context,
  ChatStore store, {
  int? peerId,
  String? peerTitle,
  bool isChannel = false,
}) {
  final selfId = store.session.selfId;
  final targetPeerId = (peerId != null && peerId != 0) ? peerId : selfId;
  final bareId =
      targetPeerId != 0 ? ExteraBadgesService.peerIdToBareId(targetPeerId) : 0;
  if (bareId > 0) {
    unawaited(
      store.exteraBadges.fetchProfileDetail(bareId, isChannel: isChannel),
    );
  }

  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black54,
    builder: (dlgCtx) => ExteraDialogShell(
      palette: p,
      config: cfg,
      title: '',
      width: 400,
      maxHeight: 620,
      fontFamily: ff,
      child: ValueListenableBuilder<int>(
        valueListenable: store.badgesTick,
        builder: (ctx, _, __) {
          final badge = targetPeerId != 0
              ? store.exteraBadges.badgeForPeer(
                  targetPeerId,
                  isChannel: isChannel,
                )
              : null;
          final status = badge?.status;
          final underlying = badge?.underlyingStatus;
          final isDev = status == ExteraBadgeStatus.developer ||
              underlying == ExteraBadgeStatus.developer;
          final isOfficial = status == ExteraBadgeStatus.officialChannel ||
              underlying == ExteraBadgeStatus.officialChannel;
          final isSupCh = status == ExteraBadgeStatus.supporterChannel ||
              underlying == ExteraBadgeStatus.supporterChannel ||
              (isChannel && status == ExteraBadgeStatus.supporter);
          final isSupUser = status == ExteraBadgeStatus.supporter ||
              underlying == ExteraBadgeStatus.supporter;
          final isSelf = peerId == null ||
              peerId == 0 ||
              (selfId != 0 && targetPeerId == selfId);

          final trimmedPeerTitle = (peerTitle ?? '').trim();
          final fallbackProfileTitle = isSelf
              ? (store.selfProfile?.title.trim() ?? '')
              : (store.peerInfo?.peerId == targetPeerId
                  ? store.peerInfo!.title.trim()
                  : '');
          final effectiveTitle = trimmedPeerTitle.isNotEmpty
              ? trimmedPeerTitle
              : fallbackProfileTitle;

          final String headerTitle;
          if (isDev && isSelf) {
            headerTitle = 'Your Perks';
          } else if (isDev) {
            headerTitle = 'exteraGram Developer';
          } else if (isOfficial) {
            headerTitle = 'Official exteraGram Channel';
          } else if (isSelf && (isSupUser || badge == null)) {
            headerTitle = 'Thank You for Your Support!';
          } else if (effectiveTitle.isNotEmpty) {
            headerTitle = '$effectiveTitle supports exteraGram';
          } else if (isSupCh || isChannel) {
            headerTitle = 'Verified Supporter Channel';
          } else {
            headerTitle = 'exteraGram Supporter';
          }

          final String rolePillLabel;
          if (isDev) {
            rolePillLabel = 'Developer';
          } else if (isOfficial) {
            rolePillLabel = 'Official Channel';
          } else if (isSupCh || isChannel) {
            rolePillLabel = 'Supporter Channel';
          } else if (isSupUser || badge == null) {
            rolePillLabel = 'exteraGram Supporter';
          } else {
            rolePillLabel = 'Custom Badge';
          }

          final number = badge?.number;
          final String formattedNumber = (number != null && number > 0)
              ? number.toString().replaceAllMapped(
                    RegExp(r'(\d)(?=(\d{3})+$)'),
                    (m) => '${m[1]},',
                  )
              : '';
          final rawText = badge?.text.trim() ?? '';
          final hasCustomCaption = rawText.isNotEmpty &&
              !_kGenericExteraBadgeTexts.contains(rawText);
          final captionName = trimmedPeerTitle.isNotEmpty
              ? trimmedPeerTitle
              : (effectiveTitle.isNotEmpty ? effectiveTitle : 'User');
          final resolvedCaption =
              rawText.replaceAll('{name}', captionName);

          final showPerksList =
              isDev || isSupUser || isSupCh || badge == null;
          final String subtitleText;
          if (isSelf) {
            subtitleText = formattedNumber.isNotEmpty && !isDev
                ? 'Badge #$formattedNumber — here\'s what you get:'
                : 'Here\'s what you have now:';
          } else if (showPerksList) {
            subtitleText = 'Supporters get these perks:';
          } else {
            subtitleText = '';
          }

          void handleUrlTap(String url) {
            final lower = url.toLowerCase();
            if (lower.startsWith('tg:') ||
                lower.contains('t.me/') ||
                lower.contains('telegram.me/')) {
              Navigator.of(dlgCtx).maybePop();
            }
            unawaited(openExternalUrl(url));
          }

          void handleUsernameTap(String username) {
            Navigator.of(dlgCtx).maybePop();
            store.resolveUsernameInfo(username);
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: p.accent.withValues(alpha: 0.24),
                        width: 1.0,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: AnimatedCustomEmoji(
                      store: store,
                      docId: badge?.documentId ?? 0,
                      size: 52,
                      color: Color.lerp(p.accent, Colors.white, 0.22) ??
                          p.accent,
                      animate: true,
                      fallbackWidget: SolarIcon(
                        'extera_filled',
                        size: 32,
                        color: p.accent,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  headerTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 20.0,
                    fontWeight: FontWeight.w700,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                if (subtitleText.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    subtitleText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.2,
                      height: 1.35,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      _ExteraBadgePill(
                        palette: p,
                        fontFamily: ff,
                        icon: 'extera',
                        label: rolePillLabel,
                      ),
                      if (number != null && number > 0)
                        _ExteraBadgePill(
                          palette: p,
                          fontFamily: ff,
                          label: '#$formattedNumber',
                          emphasized: true,
                        ),
                    ],
                  ),
                ),
                if (hasCustomCaption) ...<Widget>[
                  const SizedBox(height: 14),
                  _ExteraBadgeCaptionCard(
                    caption: resolvedCaption,
                    palette: p,
                    fontFamily: ff,
                    onTapUrl: handleUrlTap,
                    onTapUsername: handleUsernameTap,
                  ),
                ],
                if (showPerksList) ...<Widget>[
                  const SizedBox(height: 18),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'extera',
                    title: 'Numbered Badge',
                    description:
                        'A badge with your number next to your name, visible to everyone on exteraGram.',
                  ),
                  const SizedBox(height: 13),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'play',
                    title: 'Now Playing',
                    description:
                        'Show the track you\'re playing on Last.fm or stats.fm in your profile.',
                  ),
                  const SizedBox(height: 13),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'history',
                    title: 'Registration Dates',
                    description:
                        'More accurate account creation dates in profiles.',
                  ),
                  const SizedBox(height: 13),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'settings_features',
                    title: 'Early Builds',
                    description:
                        'A private channel with test versions before they\'re released.',
                  ),
                ] else if (isOfficial) ...<Widget>[
                  const SizedBox(height: 18),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'verified',
                    title: 'Official Resource',
                    description:
                        'Verified official channel maintained by the exteraGram development team.',
                  ),
                ] else if (!hasCustomCaption) ...<Widget>[
                  const SizedBox(height: 18),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'verified',
                    title: 'Verified Badge',
                    description:
                        'Custom profile badge verified by exteraGram.',
                  ),
                ],
                if (!isSelf && !isDev && !isOfficial) ...<Widget>[
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'How to Get',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w600,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'extera_filled',
                    title: badge?.isCustom == true
                        ? 'Choose Your Badge'
                        : 'Receive Your Badge',
                    description: badge?.isCustom == true
                        ? 'Right after donating, tap the badge in your profile to set any emoji and an optional caption.'
                        : 'A numbered badge appears on your profile right after supporting exteraGram.',
                  ),
                  const SizedBox(height: 11),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => handleUsernameTap('@exteraOwner'),
                      child: _ExteraPerkRow(
                        palette: p,
                        fontFamily: ff,
                        icon: 'info',
                        title: 'Payment Issues',
                        description:
                            'If the badge didn\'t appear, message @exteraOwner.',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: ff,
                  radius: 22,
                  height: 44,
                  label: (!isSelf && showPerksList) ? 'Got It' : 'Close',
                  onTap: () => Navigator.of(dlgCtx).pop(),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _ExteraBadgePill extends StatelessWidget {
  const _ExteraBadgePill({
    required this.palette,
    required this.fontFamily,
    required this.label,
    this.icon,
    this.emphasized = false,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String label;
  final String? icon;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final bgAlpha = emphasized ? 0.18 : 0.12;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.accent.withValues(alpha: bgAlpha),
        borderRadius: BorderRadius.circular(999),
        border: emphasized
            ? Border.all(
                color: palette.accent.withValues(alpha: 0.34),
                width: 1.0,
              )
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            SolarIcon(icon!, size: 13, color: palette.accent),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: palette.accent,
              fontSize: 12.2,
              fontWeight: emphasized ? FontWeight.w700 : FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExteraBadgeCaptionCard extends StatefulWidget {
  const _ExteraBadgeCaptionCard({
    required this.caption,
    required this.palette,
    required this.fontFamily,
    required this.onTapUrl,
    required this.onTapUsername,
  });

  final String caption;
  final ExteraPalette palette;
  final String? fontFamily;
  final ValueChanged<String> onTapUrl;
  final ValueChanged<String> onTapUsername;

  @override
  State<_ExteraBadgeCaptionCard> createState() =>
      _ExteraBadgeCaptionCardState();
}

class _ExteraBadgeCaptionCardState extends State<_ExteraBadgeCaptionCard> {
  static final RegExp _kTokenPattern = RegExp(
    r'\[([^\]]+)\]\(([^)\s]+)\)|\*\*([^*]+)\*\*|(?<![A-Za-z0-9_.])(@[A-Za-z][A-Za-z0-9_]{2,31})|(https?://[^\s<>\]\)]+)',
  );

  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];
  late InlineSpan _rootSpan;

  @override
  void initState() {
    super.initState();
    _rebuildSpan();
  }

  @override
  void didUpdateWidget(covariant _ExteraBadgeCaptionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.caption != widget.caption ||
        oldWidget.palette != widget.palette ||
        oldWidget.fontFamily != widget.fontFamily) {
      _disposeRecognizers();
      _rebuildSpan();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TapGestureRecognizer _addRecognizer(VoidCallback onTap) {
    final rec = TapGestureRecognizer()..onTap = onTap;
    _recognizers.add(rec);
    return rec;
  }

  void _rebuildSpan() {
    final p = widget.palette;
    final baseStyle = TextStyle(
      color: p.textPrimary,
      fontSize: 13.8,
      height: 1.4,
      fontWeight: FontWeight.w400,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    _rootSpan = TextSpan(
      style: baseStyle,
      children: _parseSegments(
        widget.caption,
        baseStyle,
        p.accent,
      ),
    );
  }

  List<InlineSpan> _parseSegments(
    String input,
    TextStyle baseStyle,
    Color linkColor, {
    bool bold = false,
    String? activeUrl,
  }) {
    final spans = <InlineSpan>[];
    var cursor = 0;

    TextStyle styleFor({bool isLink = false}) {
      return baseStyle.copyWith(
        fontWeight: bold
            ? FontWeight.w700
            : (isLink ? FontWeight.w600 : FontWeight.w400),
        color: isLink ? linkColor : baseStyle.color,
      );
    }

    void addPlain(String text) {
      if (text.isEmpty) {
        return;
      }
      if (activeUrl != null) {
        final target = activeUrl;
        spans.add(
          TextSpan(
            text: text,
            style: styleFor(isLink: true),
            recognizer: _addRecognizer(() => widget.onTapUrl(target)),
          ),
        );
      } else {
        spans.add(TextSpan(text: text, style: styleFor()));
      }
    }

    for (final match in _kTokenPattern.allMatches(input)) {
      if (match.start > cursor) {
        addPlain(input.substring(cursor, match.start));
      }
      final linkLabel = match.group(1);
      final linkUrl = match.group(2);
      final boldInner = match.group(3);
      final username = match.group(4);
      final bareUrl = match.group(5);

      if (linkLabel != null && linkUrl != null) {
        spans.addAll(
          _parseSegments(
            linkLabel,
            baseStyle,
            linkColor,
            bold: bold,
            activeUrl: linkUrl,
          ),
        );
      } else if (boldInner != null) {
        spans.addAll(
          _parseSegments(
            boldInner,
            baseStyle,
            linkColor,
            bold: true,
            activeUrl: activeUrl,
          ),
        );
      } else if (username != null) {
        if (activeUrl != null) {
          addPlain(username);
        } else {
          final handle = username;
          spans.add(
            TextSpan(
              text: handle,
              style: styleFor(isLink: true),
              recognizer: _addRecognizer(() => widget.onTapUsername(handle)),
            ),
          );
        }
      } else if (bareUrl != null) {
        var cleanUrl = bareUrl;
        var trailing = '';
        while (cleanUrl.isNotEmpty &&
            '.,;:!?'.contains(cleanUrl[cleanUrl.length - 1])) {
          trailing = cleanUrl[cleanUrl.length - 1] + trailing;
          cleanUrl = cleanUrl.substring(0, cleanUrl.length - 1);
        }
        if (cleanUrl.isNotEmpty) {
          final target = activeUrl ?? cleanUrl;
          spans.add(
            TextSpan(
              text: cleanUrl,
              style: styleFor(isLink: true),
              recognizer: _addRecognizer(() => widget.onTapUrl(target)),
            ),
          );
        }
        if (trailing.isNotEmpty) {
          addPlain(trailing);
        }
      }
      cursor = match.end;
    }

    if (cursor < input.length) {
      addPlain(input.substring(cursor));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: p.textPrimary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: p.divider.withValues(alpha: 0.65),
          width: 1.0,
        ),
      ),
      child: Text.rich(
        _rootSpan,
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _ExteraPerkRow extends StatelessWidget {
  const _ExteraPerkRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.title,
    required this.description,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: palette.accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: SolarIcon(
            icon,
            size: 18,
            color: palette.accent,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12.2,
                  height: 1.35,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
