part of '../profile_modal.dart';

Future<void> showRegistrationDateModal(
  BuildContext context, {
  required ExteraPalette palette,
  required ExteraConfig config,
  required int userId,
  String? fontFamily,
}) {
  final est = estimateTelegramRegDate(userId);
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black54,
    builder: (dlgCtx) => ExteraDialogShell(
      palette: palette,
      config: config,
      title: 'Registration Date',
      width: 340,
      maxHeight: 320,
      fontFamily: fontFamily,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                CalendarOutlineIcon(size: 20, color: palette.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    est.label,
                    style: TextStyle(
                      color: palette.accent,
                      fontSize: 18.0,
                      fontWeight: FontWeight.w700,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              est.detail,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 12.6,
                height: 1.4,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 16),
            ExteraPrimaryButton(
              palette: palette,
              fontFamily: fontFamily,
              radius: 12,
              label: 'OK',
              onTap: () => Navigator.of(dlgCtx).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showPeerContactEditorDialog(
  BuildContext context,
  ChatStore store, {
  required String peerTitle,
  required String phone,
  required bool isEdit,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _PeerContactEditorDialog(
      store: store,
      peerTitle: peerTitle,
      phone: phone,
      isEdit: isEdit,
    ),
  );
}

class _PeerContactEditorDialog extends StatefulWidget {
  const _PeerContactEditorDialog({
    required this.store,
    required this.peerTitle,
    required this.phone,
    required this.isEdit,
  });

  final ChatStore store;
  final String peerTitle;
  final String phone;
  final bool isEdit;

  @override
  State<_PeerContactEditorDialog> createState() =>
      _PeerContactEditorDialogState();
}

class _PeerContactEditorDialogState extends State<_PeerContactEditorDialog> {
  late final TextEditingController _firstCtrl;
  late final TextEditingController _lastCtrl;
  late final TextEditingController _phoneCtrl;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final parts = widget.peerTitle.trim().split(RegExp(r'\s+'));
    final initialFirst = parts.isNotEmpty ? parts.first : '';
    final initialLast = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    _firstCtrl = TextEditingController(text: initialFirst);
    _lastCtrl = TextEditingController(text: initialLast);
    _phoneCtrl = TextEditingController(text: widget.phone);
  }

  @override
  void dispose() {
    _firstCtrl.dispose();
    _lastCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: widget.isEdit ? 'Edit Contact' : 'Add to Contacts',
      width: 390,
      maxHeight: 460,
      fontFamily: ff,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _firstCtrl,
              palette: p,
              fontFamily: ff,
              labelText: 'First Name',
              prefixIcon: 'profile',
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _lastCtrl,
              palette: p,
              fontFamily: ff,
              labelText: 'Last Name (optional)',
              prefixIcon: 'profile',
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _phoneCtrl,
              palette: p,
              fontFamily: ff,
              labelText: 'Phone Number',
              hintText: '+1234567890',
              prefixIcon: 'calls',
            ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.2,
                  fontFamily: ff,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'check',
                    label: widget.isEdit ? 'Save' : 'Add Contact',
                    onTap: () {
                      final first = _firstCtrl.text.trim();
                      final phoneVal = _phoneCtrl.text.trim();
                      if (first.isEmpty) {
                        setState(() => _errorText = 'First name is required.');
                        return;
                      }
                      if (phoneVal.isEmpty) {
                        setState(
                          () => _errorText =
                              'Phone number with country code is required.',
                        );
                        return;
                      }
                      widget.store.addContact(
                        phone: phoneVal,
                        firstName: first,
                        lastName: _lastCtrl.text.trim(),
                      );
                      Navigator.of(context).pop();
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

Future<void> showShareContactModal(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
  required String phone,
  required String username,
  required int colorIndex,
  required String initials,
  required bool hasAvatar,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final formattedPhone = phone.isNotEmpty ? formatPhoneNumber(phone) : '';
  final handle = username.isNotEmpty ? '@${username.replaceFirst(RegExp(r'^@+'), '')}' : '';
  final link = handle.isNotEmpty
      ? 'https://t.me/${handle.substring(1)}'
      : 'tg://user?id=$peerId';

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Share Contact',
      width: 370,
      maxHeight: 380,
      fontFamily: ff,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.settingsCard,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: <Widget>[
                  PeerAvatar(
                    size: 48,
                    colorIndex: colorIndex,
                    initials: initials,
                    store: store,
                    peerId: peerId,
                    hasAvatar: hasAvatar,
                    avatarCorners: cfg.avatarCorners,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text.rich(
                          TextSpan(
                            children: buildAppleEmojiSpans(
                              title,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 15.0,
                                fontWeight: FontWeight.w600,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (formattedPhone.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 2),
                          Text(
                            formattedPhone,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.6,
                              fontFamily: ff,
                            ),
                          ),
                        ],
                        if (handle.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 1),
                          Text(
                            handle,
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 12.4,
                              fontFamily: ff,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'qr',
                    label: 'QR Code',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      showProfileQrModal(
                        context,
                        store,
                        title: title,
                        url: link,
                        subtitle: handle.isNotEmpty ? handle : formattedPhone,
                        peerId: peerId,
                        colorIndex: colorIndex,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'copy',
                    label: 'Copy Info',
                    onTap: () {
                      final lines = <String>[
                        title,
                        if (formattedPhone.isNotEmpty) formattedPhone,
                        if (handle.isNotEmpty) handle,
                        link,
                      ];
                      Clipboard.setData(ClipboardData(text: lines.join('\n')));
                      store.showToast('Contact copied');
                      Navigator.of(ctx).pop();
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

void showAnchoredRegDateTooltip(
  BuildContext context,
  ChatStore store, {
  required GlobalKey anchorKey,
  required int userId,
  required bool isSelf,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) {
    return;
  }
  final est = estimateTelegramRegDate(userId);
  final message = isSelf
      ? 'You created your account approximately on ${est.label}.'
      : 'This account was created approximately on ${est.label}.';
  final box = anchorKey.currentContext?.findRenderObject() as RenderBox?;
  final anchor = box != null
      ? box.localToGlobal(Offset(box.size.width, box.size.height + 6.0))
      : const Offset(280, 280);
  final ff = ExteraTypography.fontFamily(store.config.fontMode);

  final route = ModalRoute.of(context);
  final routeAnim = route?.animation;
  late final OverlayEntry entry;
  Timer? autoDismissTimer;
  var removed = false;
  late final VoidCallback removeEntry;

  void onRouteStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed) {
      removeEntry();
    }
  }

  removeEntry = () {
    if (removed) {
      return;
    }
    removed = true;
    autoDismissTimer?.cancel();
    routeAnim?.removeStatusListener(onRouteStatus);
    if (entry.mounted) {
      entry.remove();
    }
  };

  entry = OverlayEntry(
    builder: (ctx) {
      final screen = MediaQuery.sizeOf(ctx);
      const tooltipW = 258.0;
      final left = (anchor.dx - tooltipW)
          .clamp(12.0, math.max(12.0, screen.width - tooltipW - 12.0))
          .toDouble();
      final top = anchor.dy
          .clamp(12.0, math.max(12.0, screen.height - 96.0))
          .toDouble();

      return Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: removeEntry,
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: tooltipW,
            child: Material(
              type: MaterialType.transparency,
              child: DefaultTextStyle(
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.2,
                  height: 1.35,
                  decoration: TextDecoration.none,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: removeEntry,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    builder: (_, opacity, child) => Opacity(
                      opacity: opacity,
                      child: child,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: exteraOptionalBlur(
                        enabled: PerformanceController
                            .instance.policy.allowStaticBlur,
                        sigmaX: 18,
                        sigmaY: 18,
                        tileMode: TileMode.clamp,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: PerformanceController
                                    .instance.policy.allowStaticBlur
                                ? const Color(0xE6141820)
                                : const Color(0xFA141820),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                              width: 0.8,
                            ),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.32),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: CalendarOutlineIcon(
                                  size: 16,
                                  color: store.palette.accent,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  message,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.2,
                                    height: 1.35,
                                    decoration: TextDecoration.none,
                                    fontFamily: ff,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  overlay.insert(entry);
  routeAnim?.addStatusListener(onRouteStatus);
  route?.popped.whenComplete(removeEntry);
  autoDismissTimer = Timer(const Duration(seconds: 4), removeEntry);
}

Future<void> showFragmentCollectibleUsernameSheet(
  BuildContext context,
  ChatStore store, {
  required String username,
  required int peerId,
  required String peerTitle,
  required int colorIndex,
  required String initials,
  required bool hasAvatar,
}) {
  final clean = username.trim().replaceFirst(RegExp(r'^@+'), '');
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  String formatPurchaseDate(int unixSec) {
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    const months = <String>[
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[(dt.month - 1).clamp(0, 11)]} ${dt.day}, ${dt.year}';
  }

  String formatCrypto(int amount, String currency) {
    if (currency.toUpperCase() == 'TON') {
      return '${_PeerProfileModalState._formatTon(amount)} TON';
    }
    return '$amount $currency';
  }

  String formatFiat(int amount, String currency) {
    if (amount <= 0 || currency.isEmpty) {
      return '';
    }
    final upper = currency.toUpperCase();
    final major = (amount / 100.0).toStringAsFixed(amount % 100 == 0 ? 0 : 2);
    if (upper == 'USD') {
      return '\$$major';
    }
    if (upper == 'EUR') {
      return '€$major';
    }
    return '$major $upper';
  }

  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black54,
    builder: (dlgCtx) => ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Collectible Username',
      width: 376,
      maxHeight: 460,
      fontFamily: ff,
      child: ListenableBuilder(
        listenable: store.collectibleInfoTick,
        builder: (context, _) {
          final info = store.collectibleInfoFor(clean) ??
              store.collectibleInfoFor('@$clean');
          final learnMoreUrl = (info != null && info.url.trim().isNotEmpty)
              ? info.url.trim()
              : 'https://fragment.com/username/$clean';
          final linkUrl = 'https://t.me/$clean';

          Widget detailsWidget;
          if (info == null) {
            detailsWidget = Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                ExteraM3Loader(
                  color: p.accent,
                  size: 16,
                  enabled: cfg.newLoadingStyle,
                ),
                const SizedBox(width: 8),
                Text(
                  'Loading Fragment info...',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.6,
                    fontFamily: ff,
                  ),
                ),
              ],
            );
          } else if (info.hasError || info.purchaseDate <= 0) {
            detailsWidget = Text(
              'Collectible username on Fragment.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.8,
                height: 1.38,
                fontFamily: ff,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            );
          } else {
            final dateStr = formatPurchaseDate(info.purchaseDate);
            final cryptoStr = formatCrypto(info.cryptoAmount, info.cryptoCurrency);
            final fiatStr = formatFiat(info.amount, info.currency);
            final priceText =
                fiatStr.isNotEmpty ? '$cryptoStr ($fiatStr)' : cryptoStr;
            detailsWidget = Text(
              'This username was bought on Fragment on $dateStr for $priceText.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.8,
                height: 1.38,
                fontFamily: ff,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: Color(0xFF2A82F0),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '@',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                        fontFamily: ff,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '@$clean is a collectible username that belongs to',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(5, 4, 12, 4),
                    decoration: BoxDecoration(
                      color: p.settingsCard,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        PeerAvatar(
                          size: 22,
                          colorIndex: colorIndex,
                          initials: initials,
                          store: store,
                          peerId: peerId,
                          hasAvatar: hasAvatar,
                          avatarCorners: 11,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                peerTitle,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                detailsWidget,
                const SizedBox(height: 18),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: ff,
                  label: 'Learn More',
                  radius: 999,
                  height: 42,
                  onTap: () {
                    Navigator.of(dlgCtx).pop();
                    unawaited(
                      openExternalUrl(learnMoreUrl).then((ok) {
                        if (!ok) {
                          Clipboard.setData(ClipboardData(text: learnMoreUrl));
                          store.showToast('Fragment link copied');
                        }
                      }),
                    );
                  },
                ),
                const SizedBox(height: 8),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: ff,
                  label: 'Copy Link',
                  radius: 999,
                  height: 40,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: linkUrl));
                    store.showToast('Link copied');
                    Navigator.of(dlgCtx).pop();
                  },
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
