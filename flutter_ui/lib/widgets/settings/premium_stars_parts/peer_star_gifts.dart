part of '../premium_stars_pages.dart';

Widget _buildStarGiftRow({
  required ChatStore store,
  required ExteraPalette palette,
  required StarGiftItem gift,
  required String? fontFamily,
}) {
  final p = palette;
  final displayTitle =
      gift.number > 0 ? '${gift.title} #${gift.number}' : gift.title;
  final isLimited = gift.limitedCount > 0;
  final dateStr = _formatTimestamp(gift.date);
  final senderText = gift.anonymous ? 'Anonymous' : gift.fromName;

  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: _kStarsGold.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(13),
          ),
          clipBehavior: Clip.antiAlias,
          child: gift.docId != 0
              ? ValueListenableBuilder<int>(
                  valueListenable: store.docThumbByIdNotifier(gift.docId),
                  builder: (context, _, __) {
                    final thumbBytes = store.docThumbById(gift.docId);
                    if (thumbBytes != null) {
                      return Image.memory(
                        thumbBytes,
                        width: 48,
                        height: 48,
                        cacheWidth: 96,
                        cacheHeight: 96,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                      );
                    }
                    return const Center(
                      child: SolarIcon(
                        'settings_stars',
                        size: 24,
                        color: _kStarsGold,
                      ),
                    );
                  },
                )
              : const Center(
                  child: SolarIcon(
                    'settings_stars',
                    size: 24,
                    color: _kStarsGold,
                  ),
                ),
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
                    child: Text(
                      displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        _formatGroupedInt(gift.stars),
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.2,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(width: 3),
                      const SolarIcon('star', size: 12.5, color: _kStarsGold),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 2.5),
              Text(
                dateStr.isNotEmpty
                    ? 'From $senderText · $dateStr'
                    : 'From $senderText',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (gift.message.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  gift.message.trim(),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.8,
                    height: 1.3,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
              if (gift.upgradable || isLimited || gift.pinned) ...<Widget>[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: <Widget>[
                    if (gift.upgradable)
                      _BadgePill(
                        label: 'Upgradable',
                        bg: p.accent.withValues(alpha: 0.14),
                        fg: p.accent,
                        fontFamily: fontFamily,
                      ),
                    if (isLimited)
                      _BadgePill(
                        label: gift.limitedLeft > 0
                            ? 'Limited · ${_formatGroupedInt(gift.limitedLeft)} left'
                            : 'Limited · ${_formatGroupedInt(gift.limitedCount)}',
                        bg: _kStarsGold.withValues(alpha: 0.15),
                        fg: _kStarsGold,
                        fontFamily: fontFamily,
                      ),
                    if (gift.pinned)
                      _BadgePill(
                        label: 'Pinned',
                        bg: p.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.06),
                        fg: p.textSecondary,
                        fontFamily: fontFamily,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

Future<void> showPeerStarGiftsModal(
  BuildContext context,
  ChatStore store,
  int peerId,
  String peerTitle,
) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _PeerStarGiftsDialog(
      store: store,
      peerId: peerId,
      peerTitle: peerTitle,
    ),
  );
}

class _PeerStarGiftsDialog extends StatefulWidget {
  const _PeerStarGiftsDialog({
    required this.store,
    required this.peerId,
    required this.peerTitle,
  });

  final ChatStore store;
  final int peerId;
  final String peerTitle;

  @override
  State<_PeerStarGiftsDialog> createState() => _PeerStarGiftsDialogState();
}

class _PeerStarGiftsDialogState extends State<_PeerStarGiftsDialog> {
  @override
  void initState() {
    super.initState();
    widget.store.loadStarGifts(peerId: widget.peerId);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final gifts = widget.store.starGiftsFor(widget.peerId);
        final title = widget.peerTitle.trim().isNotEmpty
            ? 'Star Gifts · ${widget.peerTitle.trim()}'
            : 'Star Gifts';

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: title,
          fontFamily: fontFamily,
          width: 440,
          maxHeight: 560,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: gifts.isEmpty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(24, 34, 24, 34),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: _kStarsGold.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: SolarIcon(
                              'settings_gift',
                              size: 25,
                              color: _kStarsGold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No Star Gifts',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 15.0,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Star Gifts displayed on this profile will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.0,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  )
                : ExteraSectionCard(
                    palette: p,
                    radius: cfg.sectionRadius,
                    dividerIndent: 76,
                    children: gifts
                        .map(
                          (g) => _buildStarGiftRow(
                            store: widget.store,
                            palette: p,
                            gift: g,
                            fontFamily: fontFamily,
                          ),
                        )
                        .toList(growable: false),
                  ),
          ),
        );
      },
    );
  }
}
