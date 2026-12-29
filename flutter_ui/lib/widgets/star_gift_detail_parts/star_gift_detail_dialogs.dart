part of '../star_gift_detail_modal.dart';

extension _StarGiftDetailDialogs on _StarGiftDetailDialogState {
  void _showAboutStarsDialog(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: config,
        title: 'About Telegram Stars',
        width: 390,
        maxHeight: 360,
        fontFamily: fontFamily,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Telegram Stars pay for digital goods and services inside bots and mini apps, star reactions, paid messages, channel subscriptions, and Star Gifts.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.2,
                  height: 1.4,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Gifts received from users can be displayed on your profile, upgraded to collectibles, or converted into Stars.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.2,
                  height: 1.4,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 18),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                radius: 22,
                height: 42,
                label: 'Got It',
                onTap: () => Navigator.of(dlgCtx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }


  void _showConvertGiftConfirmDialog(
    BuildContext context,
    ChatStore store,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    StarGiftItem gift,
    int pid,
    int convertStars,
  ) {
    showExteraDialog<void>(
      context: context,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: config,
        title: 'Convert Gift',
        width: 360,
        maxHeight: 280,
        fontFamily: fontFamily,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                convertStars > 0
                    ? 'This gift will be permanently exchanged for ${_StarGiftDetailDialogState._formatCount(convertStars)} Stars.'
                    : 'This gift will be permanently exchanged for Stars.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  height: 1.35,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: fontFamily,
                      label: 'Cancel',
                      onTap: () => Navigator.of(dlgCtx).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraDangerButton(
                      palette: p,
                      fontFamily: fontFamily,
                      label: 'Convert',
                      onTap: () {
                        Navigator.of(dlgCtx).pop();
                        store.manageStarGift(
                          pid,
                          gift.savedId,
                          'convert',
                        );
                        store.showToast('Converting gift to Stars...');
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }


  void _showShareGiftDialog(
    BuildContext context,
    ChatStore store,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    StarGiftItem gift,
  ) {
    final link = gift.slug.isNotEmpty ? 'https://t.me/nft/${gift.slug}' : '';
    if (link.isEmpty) {
      store.showToast('Gift link unavailable');
      return;
    }
    final dialogs = store.dialogs.take(40).toList(growable: false);
    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: config,
        title: 'Share Gift',
        width: 380,
        maxHeight: 500,
        fontFamily: fontFamily,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                icon: 'copy',
                label: 'Copy Link',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: link));
                  store.showToast('Link copied');
                  Navigator.of(dlgCtx).pop();
                },
              ),
              if (dialogs.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  'Send to chat',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: dialogs.length,
                    itemBuilder: (_, idx) {
                      final d = dialogs[idx];
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            store.sendMessageEx(d.peerId, link);
                            store.showToast('Shared to ${d.title}');
                            Navigator.of(dlgCtx).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 7,
                            ),
                            child: Row(
                              children: <Widget>[
                                PeerAvatar(
                                  size: 34,
                                  colorIndex: d.colorIndex,
                                  initials: d.initials,
                                  store: store,
                                  peerId: d.peerId,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    d.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13.6,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                                SolarIcon(
                                  'send',
                                  size: 16,
                                  color: p.accent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }


  void _showValueInfoDialog(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    StarGiftItem gift,
  ) {
    if (gift.slug.isNotEmpty) {
      widget.store.requestUniqueGiftValueInfo(gift.slug);
    }
    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: config,
        title: '',
        width: 420,
        maxHeight: 680,
        fontFamily: fontFamily,
        child: _UniqueGiftValueDialogBody(
          store: widget.store,
          palette: p,
          fontFamily: fontFamily,
          gift: gift,
          effectivePeerId: _effectivePeerId,
          onOpenTelegramResale: () {
            final navCtx = Navigator.of(context).context;
            Navigator.of(dlgCtx).pop();
            Navigator.of(context).pop();
            widget.store.loadResaleStarGifts(gift.id);
            showSendStarGiftModal(
              navCtx,
              widget.store,
              peerId: _effectivePeerId,
            );
          },
          onClose: () => Navigator.of(dlgCtx).pop(),
        ),
      ),
    );
  }

  void _showBuyResaleConfirmDialog(
    BuildContext context,
    ChatStore store,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    StarGiftItem gift,
  ) {
    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (_) => _BuyResaleConfirmDialog(
        store: store,
        palette: p,
        config: config,
        fontFamily: fontFamily,
        gift: gift,
        onConfirm: (payTon, message, showName) {
          _setState(() {
            _busy = true;
            _errorText = '';
          });
          store.buyResaleStarGift(
            gift.slug,
            toPeerId: store.session.selfId,
            payTon: payTon,
            message: message,
            showName: showName,
          );
        },
      ),
    );
  }
}

class _BuyResaleConfirmDialog extends StatefulWidget {
  const _BuyResaleConfirmDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.gift,
    required this.onConfirm,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final StarGiftItem gift;
  final void Function(bool payTon, String message, bool showName) onConfirm;

  @override
  State<_BuyResaleConfirmDialog> createState() =>
      _BuyResaleConfirmDialogState();
}

class _BuyResaleConfirmDialogState extends State<_BuyResaleConfirmDialog> {
  final TextEditingController _msgCtrl = TextEditingController();
  late bool _payTon;
  bool _showName = true;

  @override
  void initState() {
    super.initState();
    final hasStars =
        widget.gift.resaleStars > 0 && !widget.gift.resaleTonOnly;
    final hasTon = widget.gift.resaleNanoTon > 0;
    _payTon = widget.gift.resaleTonOnly || (!hasStars && hasTon);
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = widget.fontFamily;
    final gift = widget.gift;
    final hasStars = gift.resaleStars > 0 && !gift.resaleTonOnly;
    final hasTon = gift.resaleNanoTon > 0;
    final numVal = gift.num > 0 ? gift.num : gift.number;
    final giftTitle = numVal > 0 ? '${gift.title} #$numVal' : gift.title;
    final starsBal = widget.store.premiumStars.starsBalance;
    final tonBal = widget.store.walletState.balanceNano;
    final insufficient = _payTon
        ? (tonBal > 0 && gift.resaleNanoTon > tonBal)
        : (starsBal > 0 && gift.resaleStars > starsBal);
    final priceLabel = _payTon
        ? '${_StarGiftDetailDialogState._formatTon(gift.resaleNanoTon)} TON'
        : '${formatGroupedInt(gift.resaleStars)} Stars';
    return ExteraDialogShell(
      palette: p,
      config: config,
      title: 'Buy Collectible Gift',
      width: 400,
      maxHeight: 480,
      fontFamily: fontFamily,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Buy $giftTitle for $priceLabel and add it to your profile?',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 13.0,
                height: 1.38,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            if (hasStars && hasTon) ...<Widget>[
              const SizedBox(height: 12),
              ExteraPillSelector<bool>(
                palette: p,
                fontFamily: fontFamily,
                value: _payTon,
                options: <({bool value, String label})>[
                  (
                    value: false,
                    label: '${formatGroupedInt(gift.resaleStars)} Stars',
                  ),
                  (
                    value: true,
                    label:
                        '${_StarGiftDetailDialogState._formatTon(gift.resaleNanoTon)} TON',
                  ),
                ],
                onChanged: (v) => setState(() => _payTon = v),
              ),
            ],
            const SizedBox(height: 12),
            ExteraTextField(
              controller: _msgCtrl,
              palette: p,
              fontFamily: fontFamily,
              hintText: 'Message (optional)',
              maxLines: 2,
            ),
            const SizedBox(height: 10),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: config.sectionRadius,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'eye',
                  title: 'Show my name',
                  subtitle: 'Display your profile as buyer',
                  switchValue: _showName,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (v) => setState(() => _showName = v),
                ),
              ],
            ),
            if (insufficient) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _payTon
                    ? 'Insufficient TON balance (${_StarGiftDetailDialogState._formatTon(tonBal)} TON available)'
                    : 'Insufficient Stars balance (${formatGroupedInt(starsBal)} available)',
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    height: 42,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    height: 42,
                    icon: _payTon ? 'filter_money' : 'star',
                    label: 'Buy · $priceLabel',
                    onTap: () {
                      final msg = _msgCtrl.text.trim();
                      final payTon = _payTon;
                      final showName = _showName;
                      Navigator.of(context).pop();
                      widget.onConfirm(payTon, msg, showName);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
