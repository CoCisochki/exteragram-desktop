part of '../bubble_rich_cards.dart';

const Color _kRichStarsGold = Color(0xFFF5A623);
const Color _kRichGreen = Color(0xFF34C759);
const Color _kRichTonBlue = Color(0xFF0098EA);

String _formatRichInt(int value) {
  final neg = value < 0;
  final s = value.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) {
      buf.write(',');
    }
    buf.write(s[i]);
  }
  return neg ? '-$buf' : buf.toString();
}

String _formatRichCurrency(
  int amount,
  String currency, {
  bool isStars = false,
}) {
  final cur = currency.trim().toUpperCase();
  if (isStars || cur == 'XTR') {
    return '${_formatRichInt(amount)} Stars';
  }
  if (cur.isEmpty) {
    return _formatRichInt(amount);
  }
  const zeroDec = <String>{
    'BIF',
    'CLP',
    'DJF',
    'GNF',
    'HUF',
    'ISK',
    'JPY',
    'KMF',
    'KRW',
    'MGA',
    'PYG',
    'RWF',
    'UGX',
    'VND',
    'VUV',
    'XAF',
    'XOF',
    'XPF',
  };
  if (zeroDec.contains(cur)) {
    return '${_formatRichInt(amount)} $cur';
  }
  final abs = amount.abs();
  final whole = abs ~/ 100;
  final cents = (abs % 100).toString().padLeft(2, '0');
  final symbol = switch (cur) {
    'USD' => '\$',
    'EUR' => '€',
    'GBP' => '£',
    'RUB' => '₽',
    _ => '',
  };
  final numStr = '${_formatRichInt(whole)}.$cents';
  final signed = amount < 0 ? '-$numStr' : numStr;
  return symbol.isNotEmpty ? '$symbol$signed' : '$signed $cur';
}

String _formatRichDate(int unixSeconds) {
  if (unixSeconds <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000).toLocal();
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
  return '${months[dt.month - 1]} ${dt.day} · $hh:$mm';
}

class BubbleInvoiceCard extends StatelessWidget {
  const BubbleInvoiceCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final isStars = message.invoiceIsStars ||
        message.invoiceCurrency.trim().toUpperCase() == 'XTR';
    final hasReceipt = message.invoiceReceiptMsgId != 0;
    final priceLabel = _formatRichCurrency(
      message.invoiceTotalAmount,
      message.invoiceCurrency,
      isStars: isStars,
    );
    final accentColor =
        isStars ? _kRichStarsGold : (isOut ? Colors.white : p.accent);
    final subColor =
        isOut ? textColor.withValues(alpha: 0.80) : p.textSecondary;

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: textColor.withValues(alpha: isOut ? 0.12 : 0.06),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Center(
                      child: SolarIcon(
                        isStars ? 'settings_stars' : 'filter_money',
                        size: 19,
                        color: accentColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                message.invoiceTitle.isNotEmpty
                                    ? message.invoiceTitle
                                    : 'Invoice',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 13.8,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            if (message.invoiceIsTest) ...<Widget>[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      _kRichStarsGold.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  'TEST',
                                  style: TextStyle(
                                    color: _kRichStarsGold,
                                    fontSize: 10.0,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (message.invoiceDescription.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 3),
                          Text(
                            message.invoiceDescription,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: subColor,
                              fontSize: 12.2,
                              height: 1.28,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              MouseRegion(
                cursor:
                    forPreview ? MouseCursor.defer : SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: forPreview
                      ? null
                      : () {
                          if (hasReceipt) {
                            PaymentReceiptModal.show(
                              context,
                              store,
                              peerId: message.peerId,
                              msgId: message.invoiceReceiptMsgId,
                            );
                          } else {
                            InvoiceCheckoutModal.show(
                              context,
                              store,
                              peerId: message.peerId,
                              msgId: message.msgId,
                              slug: message.invoiceStartParam,
                            );
                          }
                        },
                  child: Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: hasReceipt
                          ? _kRichGreen.withValues(alpha: 0.18)
                          : (isStars
                              ? _kRichStarsGold
                              : (isOut
                                  ? Colors.white.withValues(alpha: 0.22)
                                  : p.accent)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SolarIcon(
                          hasReceipt
                              ? 'check_circle'
                              : (isStars ? 'star' : 'filter_money'),
                          size: 14.5,
                          color: hasReceipt ? _kRichGreen : Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          hasReceipt ? 'View Receipt' : 'Pay $priceLabel',
                          style: TextStyle(
                            color: hasReceipt ? _kRichGreen : Colors.white,
                            fontSize: 12.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BubbleGiveawayCard extends StatelessWidget {
  const BubbleGiveawayCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final isStars = message.giveawayStars > 0;
    final accent =
        isStars ? _kRichStarsGold : (isOut ? Colors.white : p.accent);
    final subColor =
        isOut ? textColor.withValues(alpha: 0.80) : p.textSecondary;
    final title =
        message.giveawayIsResults ? 'Giveaway Results' : 'Telegram Giveaway';
    final prizeLine = isStars
        ? '${_formatRichInt(message.giveawayStars)} Stars'
        : (message.giveawayMonths > 0
            ? '${message.giveawayMonths} ${message.giveawayMonths == 1 ? 'month' : 'months'} Premium'
            : 'Telegram Premium');
    final qtyText = message.giveawayQuantity > 0
        ? '${_formatRichInt(message.giveawayQuantity)} prizes'
        : (message.giveawayWinnersCount > 0
            ? '${_formatRichInt(message.giveawayWinnersCount)} winners'
            : '');
    final untilText = _formatRichDate(message.giveawayUntilDate);

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: textColor.withValues(alpha: isOut ? 0.12 : 0.06),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: SolarIcon(
                        isStars ? 'settings_stars' : 'gift',
                        size: 20,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          qtyText.isNotEmpty
                              ? '$prizeLine · $qtyText'
                              : prizeLine,
                          style: TextStyle(
                            color: accent,
                            fontSize: 12.6,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (message.giveawayPrizeDescription.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 2),
                          Text(
                            message.giveawayPrizeDescription,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: subColor,
                              fontSize: 12.0,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                        if (untilText.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 2),
                          Text(
                            message.giveawayIsResults
                                ? 'Ended $untilText'
                                : 'Draw: $untilText',
                            style: TextStyle(
                              color: subColor,
                              fontSize: 11.6,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              MouseRegion(
                cursor:
                    forPreview ? MouseCursor.defer : SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: forPreview
                      ? null
                      : () => GiveawayInfoModal.show(
                            context,
                            store,
                            peerId: message.peerId,
                            msgId: message.msgId,
                          ),
                  child: Container(
                    height: 35,
                    decoration: BoxDecoration(
                      color: isOut
                          ? Colors.white.withValues(alpha: 0.20)
                          : p.accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'View Giveaway',
                      style: TextStyle(
                        color: isOut ? Colors.white : p.accent,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BubbleGiftOfferCard extends StatelessWidget {
  const BubbleGiftOfferCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  String _formatOfferPrice() {
    if (message.giftOfferIsTon) {
      final nano = message.giftOfferNanoTon != 0
          ? message.giftOfferNanoTon
          : message.giftOfferPrice;
      final whole = nano ~/ 1000000000;
      final frac = ((nano % 1000000000) / 1e9)
          .toStringAsFixed(3)
          .substring(1)
          .replaceFirst(RegExp(r'0+$'), '');
      return '${_formatRichInt(whole)}${frac == '.' ? '' : frac} TON';
    }
    final stars = message.giftOfferStars > 0
        ? message.giftOfferStars
        : message.giftOfferPrice;
    return '${_formatRichInt(stars)} Stars';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final accent =
        message.giftOfferIsTon ? _kRichTonBlue : _kRichStarsGold;
    final subColor =
        isOut ? textColor.withValues(alpha: 0.80) : p.textSecondary;
    final title = message.giftOfferTitle.isNotEmpty
        ? message.giftOfferTitle
        : 'Star Gift Offer';
    final isResolved = message.giftOfferAccepted ||
        message.giftOfferDeclined ||
        message.giftOfferCanceled;
    final statusLabel = message.giftOfferAccepted
        ? 'Accepted'
        : (message.giftOfferDeclined
            ? 'Declined'
            : (message.giftOfferCanceled ? 'Canceled' : 'Pending Offer'));
    final statusColor = message.giftOfferAccepted
        ? _kRichGreen
        : ((message.giftOfferDeclined || message.giftOfferCanceled)
            ? p.danger
            : accent);

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: textColor.withValues(alpha: isOut ? 0.12 : 0.06),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Center(
                      child: SolarIcon(
                        'gift',
                        size: 19,
                        color: accent,
                      ),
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
                            color: textColor,
                            fontSize: 13.6,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Offer: ${_formatOfferPrice()}',
                          style: TextStyle(
                            color: accent,
                            fontSize: 12.8,
                            fontWeight: FontWeight.w700,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                ],
              ),
              if (message.giftOfferExpiresAt > 0 && !isResolved) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  'Expires ${_formatRichDate(message.giftOfferExpiresAt)}',
                  style: TextStyle(
                    color: subColor,
                    fontSize: 11.4,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
              if (!isResolved && !message.isOut && !forPreview) ...<Widget>[
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => store.starGiftOfferAction(
                            <String, dynamic>{
                              'action': 'decline',
                              'offerMsgId': message.msgId,
                            },
                          ),
                          child: Container(
                            height: 34,
                            decoration: BoxDecoration(
                              color: p.danger.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Decline',
                              style: TextStyle(
                                color: p.danger,
                                fontSize: 12.6,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => store.starGiftOfferAction(
                            <String, dynamic>{
                              'action': 'accept',
                              'offerMsgId': message.msgId,
                            },
                          ),
                          child: Container(
                            height: 34,
                            decoration: BoxDecoration(
                              color: _kRichGreen,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Accept',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.6,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class BubblePaidReactionPill extends StatelessWidget {
  const BubblePaidReactionPill({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final chosen = message.myPaidReactions > 0;
    final bg = chosen
        ? _kRichStarsGold.withValues(alpha: isOut ? 0.34 : 0.22)
        : _kRichStarsGold.withValues(alpha: isOut ? 0.20 : 0.12);
    final fg = isOut && chosen ? Colors.white : _kRichStarsGold;

    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: forPreview ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: forPreview
              ? null
              : () => PaidReactionSheet.show(context, store, message),
          child: Container(
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SolarIcon('star', size: 13.5, color: fg),
                const SizedBox(width: 4),
                Text(
                  message.paidReactionsCount > 0
                      ? _formatRichInt(message.paidReactionsCount)
                      : '+ Paid',
                  style: TextStyle(
                    color: fg,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
