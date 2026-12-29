part of '../wallet_modal.dart';

// =============================================================================
// Transaction History Rows, Details, Collectibles, TON Connect
// =============================================================================

class _TxDetailRow extends StatelessWidget {
  const _TxDetailRow({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.value,
    this.useEmoji = false,
    this.monospace = false,
    this.maxLines = 3,
    this.onCopy,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String label;
  final String value;
  final bool useEmoji;
  final bool monospace;
  final int maxLines;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: palette.textPrimary,
      fontSize: monospace ? 12.2 : 13.2,
      fontWeight: FontWeight.w500,
      fontFamily: monospace ? 'RobotoMono' : fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13.0,
              fontFamily: fontFamily,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: useEmoji
                  ? RichText(
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      text: TextSpan(
                        children: buildAppleEmojiSpans(value, style: style),
                      ),
                    )
                  : Text(
                      value,
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: style,
                    ),
            ),
          ),
          if (onCopy != null) ...<Widget>[
            const SizedBox(width: 8),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onCopy,
                child: Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: SolarIcon(
                    'copy',
                    size: 14.5,
                    color: palette.iconSecondary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TransferRow extends StatefulWidget {
  const _TransferRow({
    required this.tx,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.matchedPeer,
    required this.friendlyCounterparty,
    required this.amountText,
    required this.dateLabel,
    required this.sanitizedComment,
    required this.onTap,
  });

  final WalletTransferItem tx;
  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final DialogItem? matchedPeer;
  final String friendlyCounterparty;
  final String amountText;
  final String dateLabel;
  final String sanitizedComment;
  final VoidCallback onTap;

  @override
  State<_TransferRow> createState() => _TransferRowState();
}

class _TransferRowState extends State<_TransferRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final tx = widget.tx;
    final hasNamedCounterparty = tx.counterpartyName.trim().isNotEmpty;
    final hasNftName = tx.nftName.trim().isNotEmpty;
    final isFriendly = widget.friendlyCounterparty.length >= 16;

    final baseSubtitle = widget.sanitizedComment.isNotEmpty
        ? widget.sanitizedComment
        : (tx.stakingKind.trim().isNotEmpty
            ? tx.stakingKind.trim()
            : (tx.incoming ? 'Incoming transfer' : 'Outgoing transfer'));
    final subtitle = tx.failed
        ? '$baseSubtitle · Failed'
        : (tx.pending ? '$baseSubtitle · Pending' : baseSubtitle);

    final amountColor = tx.failed
        ? p.danger
        : (tx.incoming ? _kIncomeGreen : p.textPrimary);

    final titleStyle = TextStyle(
      color: p.textPrimary,
      fontSize: 14.5,
      fontWeight: FontWeight.w600,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );

    final subtitleStyle = TextStyle(
      color: tx.failed ? p.danger : p.textSecondary,
      fontSize: 13.0,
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
          color: _hovered
              ? (p.isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.035))
              : Colors.transparent,
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              if (widget.matchedPeer != null)
                PeerAvatar(
                  size: 42,
                  colorIndex: widget.matchedPeer!.colorIndex,
                  initials: widget.matchedPeer!.initials,
                  store: widget.store,
                  peerId: widget.matchedPeer!.peerId,
                  hasAvatar: widget.matchedPeer!.hasAvatar,
                  avatarCorners: 21.0,
                )
              else
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: tx.failed ? p.danger : _kRowIconBlue,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: CustomPaint(
                    size: const Size(42, 42),
                    painter: _TransferDirectionPainter(
                      incoming: tx.incoming,
                      accentColor: tx.failed ? p.danger : _kRowIconBlue,
                    ),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (hasNamedCounterparty)
                      RichText(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          children: buildAppleEmojiSpans(
                            tx.counterpartyName.trim(),
                            style: titleStyle,
                          ),
                        ),
                      )
                    else if (hasNftName)
                      RichText(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          children: buildAppleEmojiSpans(
                            tx.nftName.trim(),
                            style: titleStyle,
                          ),
                        ),
                      )
                    else if (isFriendly)
                      _AddressMicroPills(
                        friendlyAddress: widget.friendlyCounterparty,
                        palette: p,
                        fontFamily: widget.fontFamily,
                      )
                    else
                      Text(
                        tx.incoming ? 'Received TON' : 'Sent TON',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle,
                      ),
                    const SizedBox(height: 2),
                    RichText(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        children: buildAppleEmojiSpans(
                          subtitle,
                          style: subtitleStyle,
                        ),
                      ),
                    ),
                    if (widget.dateLabel.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        widget.dateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary.withValues(alpha: 0.72),
                          fontSize: 12.2,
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
                  Text(
                    widget.amountText,
                    style: TextStyle(
                      color: amountColor,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const _TonDiamondIcon(
                    size: 13,
                    color: Color(0xFF2395F7),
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

class _AddressMicroPills extends StatelessWidget {
  const _AddressMicroPills({
    required this.friendlyAddress,
    required this.palette,
    required this.fontFamily,
  });

  final String friendlyAddress;
  final ExteraPalette palette;
  final String fontFamily;

  Widget _buildPill({
    required Color bgColor,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.0),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6.5),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final trimmed = friendlyAddress.trim();
    final len = trimmed.length;
    final pillBg = p.isDark ? const Color(0xFF0A0E14) : p.elevatedBg;
    final baseStyle = TextStyle(
      color: p.textPrimary,
      fontSize: 13.0,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.15,
      height: 1.15,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
      fontFeatures: const <ui.FontFeature>[ui.FontFeature.tabularFigures()],
    );

    if (len <= 10) {
      return _buildPill(
        bgColor: pillBg,
        child: Text(
          trimmed,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: baseStyle,
        ),
      );
    }

    final first = trimmed.substring(0, 4);
    final midStart = (len - 4) ~/ 2;
    final mid = trimmed.substring(midStart, midStart + 4);
    final last = trimmed.substring(len - 4);
    final midOuterStyle =
        baseStyle.copyWith(color: p.textPrimary.withValues(alpha: 0.82));
    final midInnerStyle =
        baseStyle.copyWith(color: p.textPrimary.withValues(alpha: 0.34));

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _buildPill(
            bgColor: pillBg,
            child: Text(first, maxLines: 1, style: baseStyle),
          ),
          const SizedBox(width: 4),
          _buildPill(
            bgColor: pillBg,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(text: mid[0], style: midOuterStyle),
                      TextSpan(text: mid[1], style: midInnerStyle),
                    ],
                  ),
                  maxLines: 1,
                ),
                const SizedBox(width: 2.5),
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(text: mid[2], style: midInnerStyle),
                      TextSpan(text: mid[3], style: midOuterStyle),
                    ],
                  ),
                  maxLines: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          _buildPill(
            bgColor: pillBg,
            child: Text(last, maxLines: 1, style: baseStyle),
          ),
        ],
      ),
    );
  }
}

class _TransferDirectionPainter extends CustomPainter {
  const _TransferDirectionPainter({
    required this.incoming,
    this.accentColor = _kRowIconBlue,
  });

  final bool incoming;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final discRadius = size.width * 0.30;

    // Solid white inner disc matching phone_12_wallet.png.
    canvas.drawCircle(
      Offset(cx, cy),
      discRadius,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill,
    );

    final arrowPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.062
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final span = discRadius * 0.52;
    if (incoming) {
      canvas.drawLine(
        Offset(cx, cy - span),
        Offset(cx, cy + span * 0.92),
        arrowPaint,
      );
      final head = Path()
        ..moveTo(cx - span * 0.78, cy + span * 0.16)
        ..lineTo(cx, cy + span * 0.98)
        ..lineTo(cx + span * 0.78, cy + span * 0.16);
      canvas.drawPath(head, arrowPaint);
    } else {
      canvas.drawLine(
        Offset(cx, cy + span),
        Offset(cx, cy - span * 0.92),
        arrowPaint,
      );
      final head = Path()
        ..moveTo(cx - span * 0.78, cy - span * 0.16)
        ..lineTo(cx, cy - span * 0.98)
        ..lineTo(cx + span * 0.78, cy - span * 0.16);
      canvas.drawPath(head, arrowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TransferDirectionPainter oldDelegate) {
    return oldDelegate.incoming != incoming ||
        oldDelegate.accentColor != accentColor;
  }
}
