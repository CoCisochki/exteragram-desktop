import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'extera_m3_controls.dart';
import 'extera_settings_modal.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'solar_icon.dart';

const Color _kStarsGold = Color(0xFFF5A623);
const Color _kSuccessGreen = Color(0xFF34C759);

const Set<String> _kZeroDecimalCurrencies = <String>{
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

String _formatGroupedInt(int value) {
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

String _formatCurrencyAmount(
  int amount,
  String currency, {
  bool isStars = false,
}) {
  final cur = currency.trim().toUpperCase();
  if (isStars || cur == 'XTR') {
    return '${_formatGroupedInt(amount)} Stars';
  }
  if (cur.isEmpty) {
    return _formatGroupedInt(amount);
  }
  if (_kZeroDecimalCurrencies.contains(cur)) {
    return '${_formatGroupedInt(amount)} $cur';
  }
  final neg = amount < 0;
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
  final number = '${_formatGroupedInt(whole)}.$cents';
  final signed = neg ? '-$number' : number;
  return symbol.isNotEmpty ? '$symbol$signed' : '$signed $cur';
}

String _formatSubscriptionPeriod(int seconds) {
  if (seconds <= 0) {
    return '';
  }
  final days = (seconds / 86400).round();
  if (days >= 360 && days <= 370) {
    return 'Yearly';
  }
  if (days >= 88 && days <= 93) {
    return 'Quarterly';
  }
  if (days >= 28 && days <= 31) {
    return 'Monthly';
  }
  if (days == 7) {
    return 'Weekly';
  }
  if (days == 1) {
    return 'Daily';
  }
  if (days > 0) {
    return 'Every $days days';
  }
  return 'Recurring';
}

String _formatUnixDate(int unixSeconds) {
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
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} · $hh:$mm';
}

class InvoiceCheckoutModal {
  const InvoiceCheckoutModal._();

  static Future<void> show(
    BuildContext context,
    ChatStore store, {
    int peerId = 0,
    int msgId = 0,
    String slug = '',
  }) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _InvoiceCheckoutDialog(
        store: store,
        peerId: peerId,
        msgId: msgId,
        slug: slug,
      ),
    );
  }
}

class _ShippingOptionEntry {
  const _ShippingOptionEntry({
    required this.id,
    required this.title,
    required this.amount,
  });

  final String id;
  final String title;
  final int amount;
}

class _InvoiceCheckoutDialog extends StatefulWidget {
  const _InvoiceCheckoutDialog({
    required this.store,
    required this.peerId,
    required this.msgId,
    required this.slug,
  });

  final ChatStore store;
  final int peerId;
  final int msgId;
  final String slug;

  @override
  State<_InvoiceCheckoutDialog> createState() => _InvoiceCheckoutDialogState();
}

class _InvoiceCheckoutDialogState extends State<_InvoiceCheckoutDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _streetCtrl = TextEditingController();
  final TextEditingController _cityCtrl = TextEditingController();
  final TextEditingController _countryCtrl = TextEditingController();
  final TextEditingController _postCodeCtrl = TextEditingController();
  final TextEditingController _customTipCtrl = TextEditingController();

  PaymentFormData? _initialSnapshot;
  bool _loading = true;
  bool _validating = false;
  bool _submitting = false;
  bool _pendingPayAfterValidate = false;
  bool _pendingPayStars = false;
  bool _saveInfo = true;
  bool _prefilled = false;
  String _requestedInfoId = '';
  List<_ShippingOptionEntry> _shippingOptions = const <_ShippingOptionEntry>[];
  String _selectedShippingId = '';
  int _tipAmount = 0;
  String _errorText = '';
  int _lastEconomySeq = 0;

  @override
  void initState() {
    super.initState();
    _initialSnapshot = widget.store.paymentForm;
    _lastEconomySeq =
        (widget.store.economyActionNotifier.value?['seq'] as num?)?.toInt() ??
            0;
    widget.store.addListener(_onStoreChanged);
    widget.store.economyActionNotifier.addListener(_onEconomyEvent);
    widget.store.loadPremiumStars();
    _loadForm();
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    widget.store.economyActionNotifier.removeListener(_onEconomyEvent);
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _streetCtrl.dispose();
    _cityCtrl.dispose();
    _countryCtrl.dispose();
    _postCodeCtrl.dispose();
    _customTipCtrl.dispose();
    super.dispose();
  }

  void _loadForm() {
    setState(() {
      _loading = true;
      _errorText = '';
    });
    widget.store.paymentAction(<String, dynamic>{
      'action': 'load_form',
      if (widget.peerId != 0) 'peerId': widget.peerId,
      if (widget.msgId != 0) 'msgId': widget.msgId,
      if (widget.slug.isNotEmpty) 'slug': widget.slug,
    });
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final form = widget.store.paymentForm;
    if (_loading && form != null && !identical(form, _initialSnapshot)) {
      _loading = false;
      if (form.error.isNotEmpty) {
        _errorText = form.error;
      } else {
        _prefillFromForm(form);
      }
    }
    setState(() {});
  }

  void _prefillFromForm(PaymentFormData form) {
    if (_prefilled) {
      return;
    }
    _prefilled = true;
    if (form.savedInfoName.isNotEmpty) {
      _nameCtrl.text = form.savedInfoName;
    }
    if (form.savedInfoPhone.isNotEmpty) {
      _phoneCtrl.text = form.savedInfoPhone;
    }
    if (form.savedInfoEmail.isNotEmpty) {
      _emailCtrl.text = form.savedInfoEmail;
    }
  }

  void _onEconomyEvent() {
    final res = widget.store.economyActionNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq <= _lastEconomySeq) {
      return;
    }
    _lastEconomySeq = seq;
    final action = res['action'] as String? ?? '';
    final ok = res['ok'] as bool? ?? false;
    final err = res['error'] as String? ?? '';

    if (action == 'load_form' && !ok) {
      setState(() {
        _loading = false;
        _errorText = err.isNotEmpty ? err : 'Failed to load payment form';
      });
      return;
    }

    if (action == 'validate_info' && _validating) {
      _validating = false;
      if (ok) {
        _requestedInfoId = res['requestedInfoId'] as String? ?? '';
        final rawShip = res['shippingOptions'] as List<dynamic>? ?? const [];
        final parsed = <_ShippingOptionEntry>[];
        for (final item in rawShip) {
          if (item is Map<String, dynamic>) {
            parsed.add(
              _ShippingOptionEntry(
                id: item['id'] as String? ?? '',
                title: item['title'] as String? ?? 'Shipping',
                amount: (item['amount'] as num?)?.toInt() ?? 0,
              ),
            );
          }
        }
        setState(() {
          _shippingOptions = parsed;
          _selectedShippingId = parsed.isNotEmpty ? parsed.first.id : '';
          _errorText = '';
        });
        if (_pendingPayAfterValidate) {
          _pendingPayAfterValidate = false;
          final form = widget.store.paymentForm;
          if (form != null && (parsed.length <= 1)) {
            _sendPayment(form, isStars: _pendingPayStars);
          } else {
            setState(() => _submitting = false);
          }
        }
      } else {
        setState(() {
          _pendingPayAfterValidate = false;
          _submitting = false;
          _errorText = err.isNotEmpty ? err : 'Validation failed';
        });
      }
      return;
    }

    if ((action == 'pay_stars' || action == 'pay_form') && _submitting) {
      if (ok) {
        widget.store.showToast('Payment completed');
        Navigator.of(context).pop();
      } else {
        final verifyUrl = res['url'] as String? ?? '';
        setState(() {
          _submitting = false;
          _errorText = err.isNotEmpty ? err : 'Payment failed';
        });
        if (verifyUrl.isNotEmpty) {
          unawaited(openExternalUrl(verifyUrl));
        }
      }
    }
  }

  bool _needsInfo(PaymentFormData form) =>
      form.needName ||
      form.needPhone ||
      form.needEmail ||
      form.needShippingAddress;

  void _validateInfo(PaymentFormData form, {bool payAfter = false, bool isStars = false}) {
    if (form.needName && _nameCtrl.text.trim().isEmpty) {
      setState(() => _errorText = 'Enter your full name');
      return;
    }
    if (form.needPhone && _phoneCtrl.text.trim().isEmpty) {
      setState(() => _errorText = 'Enter your phone number');
      return;
    }
    if (form.needEmail && _emailCtrl.text.trim().isEmpty) {
      setState(() => _errorText = 'Enter your email address');
      return;
    }
    final countryIso2 = _countryCtrl.text.trim().toUpperCase();
    if (form.needShippingAddress &&
        (_streetCtrl.text.trim().isEmpty || _cityCtrl.text.trim().isEmpty)) {
      setState(() => _errorText = 'Enter street and city for shipping');
      return;
    }
    if (form.needShippingAddress &&
        !RegExp(r'^[A-Z]{2}$').hasMatch(countryIso2)) {
      setState(() => _errorText = 'Enter a 2-letter country code');
      return;
    }
    setState(() {
      _validating = true;
      _pendingPayAfterValidate = payAfter;
      _pendingPayStars = isStars;
      if (payAfter) {
        _submitting = true;
      }
      _errorText = '';
    });
    widget.store.paymentAction(<String, dynamic>{
      'action': 'validate_info',
      if (widget.peerId != 0) 'peerId': widget.peerId,
      if (widget.msgId != 0) 'msgId': widget.msgId,
      if (widget.slug.isNotEmpty) 'slug': widget.slug,
      'saveInfo': _saveInfo,
      'requestedInfo': <String, dynamic>{
        if (form.needName || _nameCtrl.text.trim().isNotEmpty)
          'name': _nameCtrl.text.trim(),
        if (form.needPhone || _phoneCtrl.text.trim().isNotEmpty)
          'phone': _phoneCtrl.text.trim(),
        if (form.needEmail || _emailCtrl.text.trim().isNotEmpty)
          'email': _emailCtrl.text.trim(),
        if (form.needShippingAddress)
          'shippingAddress': <String, dynamic>{
            'street1': _streetCtrl.text.trim(),
            'street2': '',
            'city': _cityCtrl.text.trim(),
            'state': '',
            'countryIso2': countryIso2,
            'postCode': _postCodeCtrl.text.trim(),
          },
      },
    });
  }

  void _openBuyStars() {
    final hostContext = Navigator.of(context).overlay?.context ?? context;
    Navigator.of(context).pop();
    showExteraSettingsModal(hostContext, widget.store, initialPage: 'stars');
  }

  int? _parseTipInput(String raw, PaymentFormData form) {
    final normalized = raw.trim().replaceAll(',', '.');
    if (normalized.isEmpty) {
      return 0;
    }
    final cur = form.currency.trim().toUpperCase();
    final zeroDecimal =
        form.isStars || cur == 'XTR' || _kZeroDecimalCurrencies.contains(cur);
    if (zeroDecimal) {
      final parsed = int.tryParse(normalized);
      if (parsed == null || parsed < 0) {
        return null;
      }
      return parsed;
    }
    final val = double.tryParse(normalized);
    if (val == null || val < 0 || val.isNaN || val.isInfinite) {
      return null;
    }
    return (val * 100.0).round();
  }

  String _formatTipInput(int amount, PaymentFormData form) {
    if (amount <= 0) {
      return '';
    }
    final cur = form.currency.trim().toUpperCase();
    final zeroDecimal =
        form.isStars || cur == 'XTR' || _kZeroDecimalCurrencies.contains(cur);
    if (zeroDecimal) {
      return '$amount';
    }
    final whole = amount ~/ 100;
    final cents = (amount % 100).toString().padLeft(2, '0');
    return '$whole.$cents';
  }

  ChatMessage? _findInvoiceMessage() {
    if (widget.peerId == 0 || widget.msgId == 0) {
      return null;
    }
    for (final m in widget.store.messages) {
      if (m.peerId == widget.peerId && m.msgId == widget.msgId) {
        return m;
      }
    }
    return null;
  }

  Widget _buildProductThumbnail(ExteraPalette p, PaymentFormData form) {
    final fallback = Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: (form.isStars ? _kStarsGold : p.accent).withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Center(
        child: SolarIcon(
          form.isStars ? 'settings_stars' : 'filter_money',
          size: 24,
          color: form.isStars ? _kStarsGold : p.accent,
        ),
      ),
    );
    final msg = _findInvoiceMessage();
    if (msg == null) {
      return fallback;
    }
    final docThumb = widget.store.docThumbFor(msg.peerId, msg.msgId);
    final photoBytes = widget.store.photoFor(msg.peerId, msg.msgId);
    final bytes = photoBytes ?? docThumb;
    if (bytes != null && bytes.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Image.memory(
          bytes,
          width: 52,
          height: 52,
          cacheWidth: 104,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => fallback,
        ),
      );
    }
    if (msg.webPageThumbDocId != 0) {
      return ValueListenableBuilder<int>(
        valueListenable: widget.store.docThumbByIdNotifier(msg.webPageThumbDocId),
        builder: (_, __, ___) {
          final thumb = widget.store.docThumbById(msg.webPageThumbDocId);
          if (thumb == null || thumb.isEmpty) {
            return fallback;
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Image.memory(
              thumb,
              width: 52,
              height: 52,
              cacheWidth: 104,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => fallback,
            ),
          );
        },
      );
    }
    return fallback;
  }

  void _sendPayment(PaymentFormData form, {required bool isStars}) {
    if (_needsInfo(form) && _requestedInfoId.isEmpty) {
      _validateInfo(form, payAfter: true, isStars: isStars);
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = '';
    });
    if (isStars) {
      widget.store.paymentAction(<String, dynamic>{
        'action': 'pay_stars',
        if (widget.peerId != 0) 'peerId': widget.peerId,
        if (widget.msgId != 0) 'msgId': widget.msgId,
        if (widget.slug.isNotEmpty) 'slug': widget.slug,
        'formId': form.formId,
      });
      return;
    }
    if (form.savedCredentialsId.isNotEmpty) {
      widget.store.paymentAction(<String, dynamic>{
        'action': 'pay_form',
        if (widget.peerId != 0) 'peerId': widget.peerId,
        if (widget.msgId != 0) 'msgId': widget.msgId,
        if (widget.slug.isNotEmpty) 'slug': widget.slug,
        'formId': form.formId,
        if (_requestedInfoId.isNotEmpty) 'requestedInfoId': _requestedInfoId,
        if (_selectedShippingId.isNotEmpty)
          'shippingOptionId': _selectedShippingId,
        if (_tipAmount > 0) 'tipAmount': _tipAmount,
        'credentialsId': form.savedCredentialsId,
      });
      return;
    }
    if (form.url.isNotEmpty) {
      setState(() => _submitting = false);
      unawaited(
        openExternalUrl(form.url).then((ok) {
          if (!ok && mounted) {
            Clipboard.setData(ClipboardData(text: form.url));
            widget.store.showToast('Checkout link copied');
          }
        }),
      );
      return;
    }
    setState(() {
      _submitting = false;
      _errorText = 'No supported payment method available on this form';
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final form = widget.store.paymentForm;

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Checkout',
      fontFamily: fontFamily,
      width: 460,
      maxHeight: 680,
      headerActions: form != null && form.isStars
          ? <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: _kStarsGold.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const SolarIcon('star', size: 13, color: _kStarsGold),
                    const SizedBox(width: 4),
                    Text(
                      widget.store.premiumStars.loaded
                          ? _formatGroupedInt(
                              widget.store.premiumStars.starsBalance,
                            )
                          : '—',
                      style: TextStyle(
                        color: _kStarsGold,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
            ]
          : const <Widget>[],
      child: _buildBody(p, cfg, fontFamily, form),
    );
  }

  Widget _buildBody(
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
    PaymentFormData? form,
  ) {
    if (_loading || form == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ExteraM3Loader(
                color: p.accent,
                size: 30,
                enabled: widget.store.config.newLoadingStyle,
              ),
              const SizedBox(height: 12),
              Text(
                'Loading invoice...',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.2,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (form.error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('info', size: 32, color: p.danger),
              const SizedBox(height: 10),
              Text(
                form.error,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.4,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(height: 14),
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Retry',
                expanded: false,
                onTap: _loadForm,
              ),
            ],
          ),
        ),
      );
    }

    final selectedShipping = _shippingOptions
        .where((s) => s.id == _selectedShippingId)
        .firstOrNull;
    final tipSuggestions = form.suggestedTips
        .where((v) => v > 0 && (form.maxTipAmount <= 0 || v <= form.maxTipAmount))
        .toList(growable: false);
    final hasTips =
        !form.isStars && (tipSuggestions.isNotEmpty || form.maxTipAmount > 0);
    final effectiveTip = hasTips ? _tipAmount : 0;
    final totalWithShipping =
        form.totalAmount + (selectedShipping?.amount ?? 0) + effectiveTip;
    final totalLabel = _formatCurrencyAmount(
      totalWithShipping,
      form.currency,
      isStars: form.isStars,
    );
    final recurringLabel = form.isRecurring
        ? _formatSubscriptionPeriod(form.subscriptionPeriod)
        : '';
    final insufficientStars = form.isStars &&
        widget.store.premiumStars.loaded &&
        totalWithShipping > widget.store.premiumStars.starsBalance;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: widget.store.config.sectionRadius,
            showDividers: false,
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _buildProductThumbnail(p, form),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                form.title.isNotEmpty
                                    ? form.title
                                    : 'Invoice',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            if (recurringLabel.isNotEmpty) ...<Widget>[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: p.accentSoft,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  recurringLabel.toUpperCase(),
                                  style: TextStyle(
                                    color: p.accent,
                                    fontSize: 10.0,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                            ],
                            if (form.isTest) ...<Widget>[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _kStarsGold.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'TEST',
                                  style: TextStyle(
                                    color: _kStarsGold,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (form.description.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(
                            form.description,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.8,
                              height: 1.35,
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
            ],
          ),
          const SizedBox(height: 12),
          ExteraSectionHeader(
            title: 'Price Breakdown',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
          ),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: widget.store.config.sectionRadius,
            dividerIndent: 16,
            children: <Widget>[
              for (final item in form.prices)
                _KeyValueRow(
                  palette: p,
                  label: item.label.isNotEmpty ? item.label : 'Item',
                  value: _formatCurrencyAmount(
                    item.amount,
                    form.currency,
                    isStars: form.isStars,
                  ),
                  fontFamily: fontFamily,
                ),
              if (selectedShipping != null)
                _KeyValueRow(
                  palette: p,
                  label: 'Shipping · ${selectedShipping.title}',
                  value: _formatCurrencyAmount(
                    selectedShipping.amount,
                    form.currency,
                    isStars: form.isStars,
                  ),
                  fontFamily: fontFamily,
                ),
              if (effectiveTip > 0)
                _KeyValueRow(
                  palette: p,
                  label: 'Tip',
                  value: _formatCurrencyAmount(
                    effectiveTip,
                    form.currency,
                    isStars: form.isStars,
                  ),
                  fontFamily: fontFamily,
                ),
              if (form.isRecurring && recurringLabel.isNotEmpty)
                _KeyValueRow(
                  palette: p,
                  label: 'Billing Cycle',
                  value: recurringLabel,
                  fontFamily: fontFamily,
                ),
              _KeyValueRow(
                palette: p,
                label: 'Total',
                value: totalLabel,
                emphasize: true,
                valueColor: form.isStars ? _kStarsGold : p.accent,
                fontFamily: fontFamily,
              ),
            ],
          ),
          if (hasTips) ...<Widget>[
            ExteraSectionHeader(
              title: form.maxTipAmount > 0
                  ? 'Add a Tip (up to ${_formatCurrencyAmount(form.maxTipAmount, form.currency, isStars: form.isStars)})'
                  : 'Add a Tip',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            ),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: <Widget>[
                _TipOptionPill(
                  palette: p,
                  label: 'No tip',
                  selected: _tipAmount == 0,
                  fontFamily: fontFamily,
                  onTap: () => setState(() {
                    _tipAmount = 0;
                    _customTipCtrl.clear();
                    _errorText = '';
                  }),
                ),
                for (final tip in tipSuggestions)
                  _TipOptionPill(
                    palette: p,
                    label: _formatCurrencyAmount(
                      tip,
                      form.currency,
                      isStars: form.isStars,
                    ),
                    selected: _tipAmount == tip,
                    fontFamily: fontFamily,
                    onTap: () => setState(() {
                      _tipAmount = tip;
                      _customTipCtrl.text = _formatTipInput(tip, form);
                      _errorText = '';
                    }),
                  ),
              ],
            ),
            if (form.maxTipAmount > 0) ...<Widget>[
              const SizedBox(height: 8),
              ExteraTextField(
                controller: _customTipCtrl,
                palette: p,
                fontFamily: fontFamily,
                labelText: 'Custom Tip (${form.currency.toUpperCase()})',
                hintText: '0.00',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (raw) {
                  final parsed = _parseTipInput(raw, form);
                  setState(() {
                    if (parsed == null) {
                      _errorText = 'Enter a valid tip amount';
                    } else if (parsed > form.maxTipAmount) {
                      _tipAmount = form.maxTipAmount;
                      _errorText =
                          'Maximum tip is ${_formatCurrencyAmount(form.maxTipAmount, form.currency, isStars: form.isStars)}';
                    } else {
                      _tipAmount = parsed;
                      _errorText = '';
                    }
                  });
                },
              ),
            ],
          ],
          if (_needsInfo(form)) ...<Widget>[
            ExteraSectionHeader(
              title: 'Order Information',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            ),
            if (form.needName) ...<Widget>[
              ExteraTextField(
                controller: _nameCtrl,
                palette: p,
                fontFamily: fontFamily,
                labelText: 'Full Name',
                hintText: 'John Doe',
                prefixIcon: 'profile',
              ),
              const SizedBox(height: 8),
            ],
            if (form.needPhone) ...<Widget>[
              ExteraTextField(
                controller: _phoneCtrl,
                palette: p,
                fontFamily: fontFamily,
                labelText: 'Phone Number',
                hintText: '+1 555 0100',
                prefixIcon: 'calls',
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 8),
            ],
            if (form.needEmail) ...<Widget>[
              ExteraTextField(
                controller: _emailCtrl,
                palette: p,
                fontFamily: fontFamily,
                labelText: 'Email',
                hintText: 'name@example.com',
                prefixIcon: 'info',
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 8),
            ],
            if (form.needShippingAddress) ...<Widget>[
              ExteraTextField(
                controller: _streetCtrl,
                palette: p,
                fontFamily: fontFamily,
                labelText: 'Street Address',
                hintText: '123 Main St',
                prefixIcon: 'pin',
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 2,
                    child: ExteraTextField(
                      controller: _cityCtrl,
                      palette: p,
                      fontFamily: fontFamily,
                      labelText: 'City',
                      hintText: 'City',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ExteraTextField(
                      controller: _countryCtrl,
                      palette: p,
                      fontFamily: fontFamily,
                      labelText: 'Country',
                      hintText: 'US',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ExteraTextField(
                      controller: _postCodeCtrl,
                      palette: p,
                      fontFamily: fontFamily,
                      labelText: 'ZIP',
                      hintText: '10001',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: widget.store.config.sectionRadius,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'save',
                  title: 'Save info for future payments',
                  switchValue: _saveInfo,
                  md3Controls: widget.store.config.md3Controls,
                  transitionMode: widget.store.config.transitionMode,
                  onSwitchChanged: (v) => setState(() => _saveInfo = v),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ExteraTonalButton(
              palette: p,
              fontFamily: fontFamily,
              icon: _validating ? null : 'check_circle',
              label: _validating
                  ? 'Validating...'
                  : (_requestedInfoId.isNotEmpty
                      ? 'Details Validated · Re-validate'
                      : 'Validate Details'),
              onTap: _validating ? null : () => _validateInfo(form),
            ),
          ],
          if (_shippingOptions.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Shipping Method',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            ),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: widget.store.config.sectionRadius,
              dividerIndent: 16,
              children: _shippingOptions.map((opt) {
                final selected = opt.id == _selectedShippingId;
                return ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: selected ? 'check_circle' : 'pin',
                  iconColor: selected ? p.accent : p.iconSecondary,
                  title: opt.title,
                  trailingText: _formatCurrencyAmount(
                    opt.amount,
                    form.currency,
                    isStars: form.isStars,
                  ),
                  onTap: () => setState(() => _selectedShippingId = opt.id),
                );
              }).toList(growable: false),
            ),
          ],
          if (!form.isStars && form.savedCredentialsTitle.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Payment Method',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            ),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: widget.store.config.sectionRadius,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'filter_money',
                  iconColor: p.accent,
                  title: form.savedCredentialsTitle,
                  subtitle: 'Saved payment credentials',
                ),
              ],
            ),
          ],
          if (insufficientStars) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: _kStarsGold.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Insufficient Stars balance (${_formatGroupedInt(widget.store.premiumStars.starsBalance)} available)',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _kStarsGold,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ],
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: p.danger.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  SolarIcon('info', size: 15, color: p.danger),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorText,
                      style: TextStyle(
                        color: p.danger,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (form.isStars)
            insufficientStars
                ? ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'star',
                    label: 'Buy Stars',
                    onTap: _openBuyStars,
                  )
                : ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: _submitting ? null : 'star',
                    label: _submitting ? 'Processing...' : 'Pay $totalLabel',
                    onTap: _submitting
                        ? null
                        : () => _sendPayment(form, isStars: true),
                  )
          else ...<Widget>[
            if (form.savedCredentialsId.isNotEmpty)
              ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                icon: _submitting ? null : 'check_circle',
                label: _submitting ? 'Processing...' : 'Pay $totalLabel',
                onTap: _submitting
                    ? null
                    : () => _sendPayment(form, isStars: false),
              ),
            if (form.url.isNotEmpty) ...<Widget>[
              if (form.savedCredentialsId.isNotEmpty) const SizedBox(height: 8),
              form.savedCredentialsId.isEmpty
                  ? ExteraPrimaryButton(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'external',
                      label: 'Pay $totalLabel Externally',
                      onTap: () => _sendPayment(form, isStars: false),
                    )
                  : ExteraTonalButton(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'external',
                      label: 'Open External Checkout',
                      onTap: () => unawaited(openExternalUrl(form.url)),
                    ),
            ],
            if (form.termsUrl.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Center(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => unawaited(openExternalUrl(form.termsUrl)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        'Merchant Terms of Service',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class PaymentReceiptModal {
  const PaymentReceiptModal._();

  static Future<void> show(
    BuildContext context,
    ChatStore store, {
    required int peerId,
    required int msgId,
  }) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _PaymentReceiptDialog(
        store: store,
        peerId: peerId,
        msgId: msgId,
      ),
    );
  }
}

class _PaymentReceiptDialog extends StatefulWidget {
  const _PaymentReceiptDialog({
    required this.store,
    required this.peerId,
    required this.msgId,
  });

  final ChatStore store;
  final int peerId;
  final int msgId;

  @override
  State<_PaymentReceiptDialog> createState() => _PaymentReceiptDialogState();
}

class _PaymentReceiptDialogState extends State<_PaymentReceiptDialog> {
  @override
  void initState() {
    super.initState();
    widget.store.paymentAction(<String, dynamic>{
      'action': 'load_receipt',
      'peerId': widget.peerId,
      'msgId': widget.msgId,
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final receipt = widget.store.paymentReceipt;
        final matches = receipt != null &&
            receipt.peerId == widget.peerId &&
            receipt.msgId == widget.msgId;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Payment Receipt',
          fontFamily: fontFamily,
          width: 430,
          maxHeight: 600,
          child: !matches
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(38),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ExteraM3Loader(
                          color: p.accent,
                          size: 30,
                          enabled: cfg.newLoadingStyle,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Loading receipt...',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.2,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : receipt.error.isNotEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          receipt.error,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.danger,
                            fontSize: 13.2,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          ExteraSectionCard(
                            palette: p,
                            margin: EdgeInsets.zero,
                            radius: cfg.sectionRadius,
                            showDividers: false,
                            padding: const EdgeInsets.all(16),
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color:
                                          _kSuccessGreen.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                    child: const Center(
                                      child: SolarIcon(
                                        'check_circle',
                                        size: 23,
                                        color: _kSuccessGreen,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          receipt.title.isNotEmpty
                                              ? receipt.title
                                              : 'Receipt',
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w600,
                                            fontFamily: fontFamily,
                                            fontFamilyFallback:
                                                ExteraTypography.fallbackChain,
                                          ),
                                        ),
                                        if (receipt.date > 0) ...<Widget>[
                                          const SizedBox(height: 2),
                                          Text(
                                            _formatUnixDate(receipt.date),
                                            style: TextStyle(
                                              color: p.textSecondary,
                                              fontSize: 12.2,
                                              fontFamily: fontFamily,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (receipt.description.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 10),
                                Text(
                                  receipt.description,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12.8,
                                    height: 1.32,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          ExteraSectionCard(
                            palette: p,
                            margin: EdgeInsets.zero,
                            radius: cfg.sectionRadius,
                            dividerIndent: 16,
                            children: <Widget>[
                              for (final item in receipt.prices)
                                _KeyValueRow(
                                  palette: p,
                                  label: item.label.isNotEmpty
                                      ? item.label
                                      : 'Item',
                                  value: _formatCurrencyAmount(
                                    item.amount,
                                    receipt.currency,
                                    isStars: receipt.isStars,
                                  ),
                                  fontFamily: fontFamily,
                                ),
                              if (receipt.shippingAmount > 0)
                                _KeyValueRow(
                                  palette: p,
                                  label: receipt.shippingTitle.isNotEmpty
                                      ? receipt.shippingTitle
                                      : 'Shipping',
                                  value: _formatCurrencyAmount(
                                    receipt.shippingAmount,
                                    receipt.currency,
                                    isStars: receipt.isStars,
                                  ),
                                  fontFamily: fontFamily,
                                ),
                              if (receipt.tipAmount > 0)
                                _KeyValueRow(
                                  palette: p,
                                  label: 'Tip',
                                  value: _formatCurrencyAmount(
                                    receipt.tipAmount,
                                    receipt.currency,
                                    isStars: receipt.isStars,
                                  ),
                                  fontFamily: fontFamily,
                                ),
                              _KeyValueRow(
                                palette: p,
                                label: 'Total Paid',
                                value: _formatCurrencyAmount(
                                  receipt.totalAmount,
                                  receipt.currency,
                                  isStars: receipt.isStars,
                                ),
                                emphasize: true,
                                valueColor:
                                    receipt.isStars ? _kStarsGold : p.accent,
                                fontFamily: fontFamily,
                              ),
                            ],
                          ),
                          if (receipt.credentialsTitle.isNotEmpty ||
                              receipt.transactionId.isNotEmpty ||
                              receipt.infoName.isNotEmpty ||
                              receipt.infoEmail.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 12),
                            ExteraSectionCard(
                              palette: p,
                              margin: EdgeInsets.zero,
                              radius: cfg.sectionRadius,
                              dividerIndent: 16,
                              children: <Widget>[
                                if (receipt.credentialsTitle.isNotEmpty)
                                  _KeyValueRow(
                                    palette: p,
                                    label: 'Payment Method',
                                    value: receipt.credentialsTitle,
                                    fontFamily: fontFamily,
                                  ),
                                if (receipt.infoName.isNotEmpty)
                                  _KeyValueRow(
                                    palette: p,
                                    label: 'Name',
                                    value: receipt.infoName,
                                    fontFamily: fontFamily,
                                  ),
                                if (receipt.infoPhone.isNotEmpty)
                                  _KeyValueRow(
                                    palette: p,
                                    label: 'Phone',
                                    value: receipt.infoPhone,
                                    fontFamily: fontFamily,
                                  ),
                                if (receipt.infoEmail.isNotEmpty)
                                  _KeyValueRow(
                                    palette: p,
                                    label: 'Email',
                                    value: receipt.infoEmail,
                                    fontFamily: fontFamily,
                                  ),
                                if (receipt.transactionId.isNotEmpty)
                                  ExteraSettingsRow(
                                    palette: p,
                                    fontFamily: fontFamily,
                                    icon: 'copy',
                                    title: 'Transaction ID',
                                    subtitle: receipt.transactionId,
                                    onTap: () {
                                      Clipboard.setData(
                                        ClipboardData(
                                          text: receipt.transactionId,
                                        ),
                                      );
                                      widget.store
                                          .showToast('Transaction ID copied');
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
        );
      },
    );
  }
}

class GiveawayInfoModal {
  const GiveawayInfoModal._();

  static Future<void> show(
    BuildContext context,
    ChatStore store, {
    required int peerId,
    required int msgId,
  }) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _GiveawayInfoDialog(
        store: store,
        peerId: peerId,
        msgId: msgId,
      ),
    );
  }
}

class _GiveawayInfoDialog extends StatefulWidget {
  const _GiveawayInfoDialog({
    required this.store,
    required this.peerId,
    required this.msgId,
  });

  final ChatStore store;
  final int peerId;
  final int msgId;

  @override
  State<_GiveawayInfoDialog> createState() => _GiveawayInfoDialogState();
}

class _GiveawayInfoDialogState extends State<_GiveawayInfoDialog> {
  bool _applying = false;
  bool _applied = false;
  String _applyError = '';
  int _lastEconomySeq = 0;

  @override
  void initState() {
    super.initState();
    _lastEconomySeq =
        (widget.store.economyActionNotifier.value?['seq'] as num?)?.toInt() ??
            0;
    widget.store.economyActionNotifier.addListener(_onEconomyEvent);
    widget.store.loadGiveawayInfo(widget.peerId, widget.msgId);
  }

  @override
  void dispose() {
    widget.store.economyActionNotifier.removeListener(_onEconomyEvent);
    super.dispose();
  }

  void _onEconomyEvent() {
    final res = widget.store.economyActionNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq <= _lastEconomySeq) {
      return;
    }
    _lastEconomySeq = seq;
    final action = res['action'] as String? ?? '';
    if (action == 'apply_gift_code' && _applying) {
      final ok = res['ok'] as bool? ?? false;
      final err = res['error'] as String? ?? '';
      setState(() {
        _applying = false;
        if (ok) {
          _applied = true;
          _applyError = '';
          widget.store.showToast('Gift code activated');
        } else {
          _applyError = err.isNotEmpty ? err : 'Failed to activate gift code';
        }
      });
    }
  }

  String _formatReason(GiveawayInfoData info) {
    final r = info.disallowedReason.trim();
    if (r == 'preparing_results') {
      return 'Preparing giveaway results...';
    }
    if (r == 'joined_too_early') {
      return 'You were already subscribed before the giveaway started.';
    }
    if (r == 'admin_disallowed') {
      return 'Channel admins are not eligible to participate.';
    }
    if (r == 'refunded') {
      return 'This giveaway was refunded.';
    }
    if (r.startsWith('country:')) {
      final code = r.substring('country:'.length);
      return 'Not available in your region ($code).';
    }
    return r;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final info = widget.store.giveawayInfo;
        final matches = info != null &&
            info.peerId == widget.peerId &&
            info.msgId == widget.msgId;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Giveaway Info',
          fontFamily: fontFamily,
          width: 430,
          maxHeight: 580,
          child: !matches
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(38),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ExteraM3Loader(
                          color: p.accent,
                          size: 30,
                          enabled: cfg.newLoadingStyle,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Loading giveaway info...',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.2,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : info.error.isNotEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          info.error,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.danger,
                            fontSize: 13.2,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                    )
                  : _buildDetails(p, cfg, fontFamily, info),
        );
      },
    );
  }

  Widget _buildDetails(
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
    GiveawayInfoData info,
  ) {
    final statusTitle = info.isWinner
        ? 'You Won!'
        : (info.finished
            ? (info.refunded ? 'Giveaway Refunded' : 'Giveaway Finished')
            : (info.participating
                ? 'You Are Participating'
                : 'Giveaway Active'));
    final statusColor = info.isWinner || info.participating
        ? _kSuccessGreen
        : (info.refunded ? p.danger : p.accent);
    final prizeText = info.stars > 0
        ? '${_formatGroupedInt(info.stars)} Stars'
        : (info.months > 0
            ? '${info.months} ${info.months == 1 ? 'month' : 'months'} Telegram Premium'
            : 'Telegram Premium');
    final reasonText = _formatReason(info);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: widget.store.config.sectionRadius,
            showDividers: false,
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Center(
                      child: SolarIcon(
                        info.isWinner ? 'gift' : 'settings_gift',
                        size: 22,
                        color: statusColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          statusTitle,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 15.2,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          reasonText.isNotEmpty
                              ? reasonText
                              : (info.finished
                                  ? (info.isWinner
                                      ? 'Your prize is ready to claim.'
                                      : 'Winners were randomly selected by Telegram.')
                                  : 'Stay subscribed until the draw date to qualify.'),
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.6,
                            height: 1.32,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: widget.store.config.sectionRadius,
            dividerIndent: 16,
            children: <Widget>[
              _KeyValueRow(
                palette: p,
                label: 'Prize',
                value: prizeText,
                fontFamily: fontFamily,
              ),
              if (info.prizeDescription.isNotEmpty)
                _KeyValueRow(
                  palette: p,
                  label: 'Additional Prize',
                  value: info.prizeDescription,
                  fontFamily: fontFamily,
                ),
              if (info.winnersCount > 0)
                _KeyValueRow(
                  palette: p,
                  label: 'Winners',
                  value: '${_formatGroupedInt(info.winnersCount)}',
                  fontFamily: fontFamily,
                ),
              if (info.activatedCount > 0)
                _KeyValueRow(
                  palette: p,
                  label: 'Activated Codes',
                  value: '${_formatGroupedInt(info.activatedCount)}',
                  fontFamily: fontFamily,
                ),
              if (info.startDate > 0)
                _KeyValueRow(
                  palette: p,
                  label: 'Started',
                  value: _formatUnixDate(info.startDate),
                  fontFamily: fontFamily,
                ),
              if (info.untilDate > 0)
                _KeyValueRow(
                  palette: p,
                  label: info.finished ? 'Ended' : 'Draw Date',
                  value: _formatUnixDate(info.untilDate),
                  fontFamily: fontFamily,
                ),
              if (info.countries.isNotEmpty)
                _KeyValueRow(
                  palette: p,
                  label: 'Countries',
                  value: info.countries.join(', '),
                  fontFamily: fontFamily,
                ),
            ],
          ),
          if (info.channelIds.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Participating Channels',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            ),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: widget.store.config.sectionRadius,
              dividerIndent: 58,
              children: info.channelIds.map((channelId) {
                DialogItem? channel;
                for (final d in widget.store.dialogs) {
                  if (d.peerId == channelId) {
                    channel = d;
                    break;
                  }
                }
                final title = (channel != null && channel.title.trim().isNotEmpty)
                    ? channel.title.trim()
                    : 'Channel $channelId';
                final initials = channel?.initials ?? '#';
                final colorIndex = channel?.colorIndex ?? 0;
                final hasAvatar = channel?.hasAvatar ?? false;
                return ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  leading: PeerAvatar(
                    size: 34,
                    colorIndex: colorIndex,
                    initials: initials,
                    avatarCorners: cfg.avatarCorners,
                    store: widget.store,
                    peerId: channelId,
                    hasAvatar: hasAvatar,
                  ),
                  title: title,
                  subtitle: 'View channel',
                  showChevron: true,
                  onTap: () {
                    final hostContext =
                        Navigator.of(context).overlay?.context ?? context;
                    Navigator.of(context).pop();
                    showPeerProfileModal(
                      hostContext,
                      widget.store,
                      peerId: channelId,
                    );
                  },
                );
              }).toList(growable: false),
            ),
          ],
          if (info.isWinner && info.giftCodeSlug.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            if (_applyError.isNotEmpty) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _applyError,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.danger,
                    fontSize: 12.2,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ],
            ExteraPrimaryButton(
              palette: p,
              fontFamily: fontFamily,
              icon: _applied ? 'check_circle' : 'gift',
              label: _applied
                  ? 'Gift Code Activated'
                  : (_applying ? 'Activating...' : 'Activate Gift Code'),
              onTap: (_applying || _applied)
                  ? null
                  : () {
                      setState(() {
                        _applying = true;
                        _applyError = '';
                      });
                      widget.store.giftCodeAction(
                        info.giftCodeSlug,
                        apply: true,
                      );
                    },
            ),
          ],
        ],
      ),
    );
  }
}

class _TipOptionPill extends StatefulWidget {
  const _TipOptionPill({
    required this.palette,
    required this.label,
    required this.selected,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String label;
  final bool selected;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_TipOptionPill> createState() => _TipOptionPillState();
}

class _TipOptionPillState extends State<_TipOptionPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.selected
        ? p.accent
        : (_hovered
            ? p.accent.withValues(alpha: 0.16)
            : p.settingsCard);
    final fg = widget.selected ? Colors.white : p.textPrimary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: fg,
              fontSize: 12.6,
              fontWeight: FontWeight.w600,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow({
    required this.palette,
    required this.label,
    required this.value,
    required this.fontFamily,
    this.emphasize = false,
    this.valueColor,
  });

  final ExteraPalette palette;
  final String label;
  final String value;
  final String fontFamily;
  final bool emphasize;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: emphasize ? palette.textPrimary : palette.textSecondary,
                fontSize: emphasize ? 14.0 : 13.0,
                fontWeight: emphasize ? FontWeight.w600 : FontWeight.w400,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: valueColor ?? palette.textPrimary,
                fontSize: emphasize ? 14.5 : 13.2,
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
