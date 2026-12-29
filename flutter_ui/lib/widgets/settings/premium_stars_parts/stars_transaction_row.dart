part of '../premium_stars_pages.dart';

class _PillActionButton extends StatelessWidget {
  const _PillActionButton({
    required this.label,
    required this.color,
    required this.leading,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final Color color;
  final Widget leading;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              leading,
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14.2,
                  fontWeight: FontWeight.w600,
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
}

class _StarsTransactionRow extends StatefulWidget {
  const _StarsTransactionRow({
    required this.store,
    required this.palette,
    required this.config,
    required this.tx,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final StarsTransactionItem tx;
  final String? fontFamily;

  @override
  State<_StarsTransactionRow> createState() => _StarsTransactionRowState();
}

class _StarsTransactionRowState extends State<_StarsTransactionRow> {
  @override
  void initState() {
    super.initState();
    if (widget.tx.giftStickerDocId != 0) {
      widget.store.ensureDocThumbById(widget.tx.giftStickerDocId);
    }
  }

  @override
  void didUpdateWidget(covariant _StarsTransactionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tx.giftStickerDocId != 0 &&
        (oldWidget.store != widget.store ||
            oldWidget.tx.giftStickerDocId != widget.tx.giftStickerDocId)) {
      widget.store.ensureDocThumbById(widget.tx.giftStickerDocId);
    }
  }

  String _resolvedTitle(StarsTransactionItem tx) {
    if (tx.peerTitle.trim().isNotEmpty) {
      return tx.peerTitle.trim();
    }
    final raw = tx.title.trim();
    if (raw.isNotEmpty && raw != 'Transaction') {
      return raw;
    }
    return switch (tx.txKind) {
      'gift' || 'stargift' => tx.incoming ? 'Received Gift' : 'Sent Gift',
      'gift_resale' => 'Gift Resale',
      'gift_offer' => 'Gift Offer',
      'gift_upgraded' => 'Collectible Upgrade',
      'reaction' => 'Star Reaction',
      'paid_messages' => 'Paid Messages',
      'subscription' => 'Subscription',
      'topup' => 'Top Up',
      _ => raw.isNotEmpty ? raw : 'Stars Activity',
    };
  }

  String _resolvedSubtitle(StarsTransactionItem tx, String title) {
    if (tx.uniqueGiftTitle.trim().isNotEmpty) {
      final numPart = tx.uniqueGiftNumber > 0 ? ' #${tx.uniqueGiftNumber}' : '';
      return '${tx.uniqueGiftTitle.trim()}$numPart';
    }
    if (tx.description.trim().isNotEmpty) {
      return tx.description.trim();
    }
    final peerLabel = switch (tx.peerType) {
      'fragment' => tx.incoming ? 'Fragment Deposit' : 'Fragment',
      'premium_bot' => 'Telegram Stars',
      'app_store' => 'App Store',
      'play_market' => 'Play Market',
      'ads' => 'Telegram Ads',
      'api' => 'Bot API',
      _ => '',
    };
    if (peerLabel.isNotEmpty) {
      return peerLabel;
    }
    return switch (tx.txKind) {
      'reaction' => 'Star Reaction',
      'gift' || 'stargift' => tx.peerId == 0 ? 'Unknown User' : 'Gift',
      'paid_messages' =>
        '${tx.paidMessagesCount} Paid Message${tx.paidMessagesCount == 1 ? '' : 's'}',
      'subscription' => 'Subscription',
      'topup' => 'Top Up',
      'gift_resale' => 'Gift Resale',
      'gift_offer' => 'Gift Offer',
      'gift_upgraded' => 'Upgraded Gift',
      _ => tx.title.trim().isNotEmpty && tx.title.trim() != title
          ? tx.title.trim()
          : 'Telegram Stars',
    };
  }

  String _amountText(StarsTransactionItem tx) {
    if (tx.isTon) {
      return _formatTonNano(tx.incoming ? tx.amountNano.abs() : -tx.amountNano.abs());
    }
    final sign = tx.incoming ? '+' : '-';
    if (tx.amountNano != 0) {
      final parts = _splitStarsBalance(tx.amount.abs(), tx.amountNano.abs());
      return parts.frac.isEmpty
          ? '$sign${parts.whole}'
          : '$sign${parts.whole}${parts.frac}';
    }
    return '$sign${_formatGroupedInt(tx.amount.abs())}';
  }

  Widget _buildLeading(StarsTransactionItem tx, String title) {
    if (tx.giftStickerDocId != 0) {
      return ValueListenableBuilder<int>(
        valueListenable: widget.store.docThumbByIdNotifier(tx.giftStickerDocId),
        builder: (context, _, __) {
          final thumb = widget.store.docThumbById(tx.giftStickerDocId);
          return Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _kStarsGold.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            clipBehavior: Clip.antiAlias,
            child: thumb != null
                ? Image.memory(
                    thumb,
                    width: 40,
                    height: 40,
                    cacheWidth: 80,
                    cacheHeight: 80,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  )
                : const Center(
                    child: SolarIcon('gift', size: 20, color: _kStarsGold),
                  ),
          );
        },
      );
    }
    if (tx.peerId != 0) {
      return PeerAvatar(
        size: 40,
        colorIndex: tx.peerId.abs(),
        initials: title.isNotEmpty ? title.characters.first.toUpperCase() : '?',
        avatarCorners: 999,
        store: widget.store,
        peerId: tx.peerId,
        hasAvatar: true,
      );
    }
    if (tx.peerType == 'fragment') {
      return Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: Color(0xFF101318),
          shape: BoxShape.circle,
        ),
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CustomPaint(painter: _FragmentLogoPainter()),
          ),
        ),
      );
    }
    final (bg, icon) = switch (tx.peerType) {
      'premium_bot' => (const Color(0xFF8B5CF6), 'settings_premium'),
      'app_store' => (const Color(0xFF2EA6FF), 'settings_stars'),
      'play_market' => (const Color(0xFF34C759), 'settings_stars'),
      'ads' => (const Color(0xFFF59E0B), 'channel'),
      'api' => (const Color(0xFF6366F1), 'code'),
      _ => (
          tx.incoming ? _kIncomingGreen : _kStarsGold,
          tx.txKind == 'gift' || tx.txKind == 'stargift' ? 'gift' : 'star',
        ),
    };
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: SolarIcon(icon, size: 20, color: Colors.white),
      ),
    );
  }

  void _openDetail(
    String title,
    String subtitle,
    String amountStr,
    Color amountColor,
    String dateStr,
  ) {
    final p = widget.palette;
    final cfg = widget.config;
    final tx = widget.tx;
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: p,
        config: cfg,
        title: 'Transaction Details',
        fontFamily: widget.fontFamily,
        width: 400,
        maxHeight: 520,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(child: _buildLeading(tx, title)),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 17.0,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    amountStr,
                    style: TextStyle(
                      color: amountColor,
                      fontSize: 20.0,
                      fontWeight: FontWeight.w700,
                      fontFamily: widget.fontFamily,
                    ),
                  ),
                  if (!tx.isTon) ...<Widget>[
                    const SizedBox(width: 5),
                    const SolarIcon('star', size: 17, color: _kStarsGold),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              ExteraSectionCard(
                palette: p,
                radius: 16,
                margin: EdgeInsets.zero,
                dividerIndent: 14,
                children: <Widget>[
                  _RevenueKpiRow(
                    palette: p,
                    label: 'Details',
                    value: subtitle,
                    fontFamily: widget.fontFamily,
                  ),
                  if (dateStr.isNotEmpty)
                    _RevenueKpiRow(
                      palette: p,
                      label: 'Date',
                      value: dateStr,
                      fontFamily: widget.fontFamily,
                    ),
                  _RevenueKpiRow(
                    palette: p,
                    label: 'Status',
                    value: tx.failed
                        ? 'Failed'
                        : (tx.refunded
                            ? 'Refunded'
                            : (tx.pending ? 'Pending' : 'Completed')),
                    valueColor: tx.failed
                        ? p.danger
                        : (tx.pending ? _kStarsGold : _kIncomingGreen),
                    fontFamily: widget.fontFamily,
                  ),
                  if (tx.id.isNotEmpty)
                    _InteractiveCardRow(
                      palette: p,
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: tx.id));
                        widget.store.showToast('Transaction ID copied');
                      },
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: <Widget>[
                          Text(
                            'ID',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.0,
                              fontFamily: widget.fontFamily,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              tx.id,
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 12.2,
                                fontFamily: widget.fontFamily,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SolarIcon('copy', size: 14, color: p.textSecondary),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: widget.fontFamily,
                label: 'Done',
                onTap: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final tx = widget.tx;
    final title = _resolvedTitle(tx);
    final subtitle = _resolvedSubtitle(tx, title);
    final dateStr = _formatTxTimestamp(tx.date);
    final amountStr = _amountText(tx);
    final amountColor = tx.incoming && !tx.failed
        ? _kIncomingGreen
        : const Color(0xFFF25555);
    final statusSuffix = <String>[
      if (tx.pending) 'Pending',
      if (tx.refunded) 'Refunded',
      if (tx.failed) 'Failed',
    ].join(' · ');
    final line2 = statusSuffix.isNotEmpty
        ? (dateStr.isNotEmpty ? '$dateStr · $statusSuffix' : statusSuffix)
        : dateStr;

    return _InteractiveCardRow(
      palette: p,
      onTap: () => _openDetail(title, subtitle, amountStr, amountColor, dateStr),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          _buildLeading(tx, title),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.6,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.6,
                    height: 1.22,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                if (line2.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 1.5),
                  Text(
                    line2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tx.failed ? p.danger : p.textMuted,
                      fontSize: 12.0,
                      height: 1.2,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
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
              Text(
                amountStr,
                style: TextStyle(
                  color: amountColor,
                  fontSize: 14.6,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (!tx.isTon) ...<Widget>[
                const SizedBox(width: 4),
                const SolarIcon('star', size: 14, color: _kStarsGold),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
