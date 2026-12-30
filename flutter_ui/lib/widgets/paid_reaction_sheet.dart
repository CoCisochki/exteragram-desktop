import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'apple_emoji_atlas.dart';
import 'extera_settings_modal.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'solar_icon.dart';

const Color _kStarsGold = Color(0xFFF5A623);
const Color _kStarsGoldLight = Color(0xFFFFCF54);
const Color _kStarsGoldDark = Color(0xFFD98200);
const Color _kGoldInk = Color(0xFF1F1400);

class PaidReactionSheet {
  const PaidReactionSheet._();

  static Future<void> show(
    BuildContext context,
    ChatStore store,
    ChatMessage msg,
  ) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _PaidReactionDialog(store: store, initialMessage: msg),
    );
  }
}

class _PaidReactionDialog extends StatefulWidget {
  const _PaidReactionDialog({
    required this.store,
    required this.initialMessage,
  });

  final ChatStore store;
  final ChatMessage initialMessage;

  @override
  State<_PaidReactionDialog> createState() => _PaidReactionDialogState();
}

class _PaidReactionDialogState extends State<_PaidReactionDialog> {
  static const int _kMaxStars = 2500;
  static const List<int> _kQuickAmounts = <int>[
    1,
    5,
    10,
    50,
    100,
    500,
    2500,
  ];

  int _amount = 10;
  late bool _anonymous;
  bool? _pendingPrevAnonymous;
  bool _submitting = false;
  bool _togglingPrivacy = false;
  String _errorText = '';
  int _lastEconomySeq = 0;

  @override
  void initState() {
    super.initState();
    _anonymous = widget.initialMessage.paidReactionsAnonymous;
    _lastEconomySeq =
        (widget.store.economyActionNotifier.value?['seq'] as num?)?.toInt() ??
            0;
    widget.store.economyActionNotifier.addListener(_onEconomyEvent);
    widget.store.loadPremiumStars();
  }

  @override
  void dispose() {
    widget.store.economyActionNotifier.removeListener(_onEconomyEvent);
    super.dispose();
  }

  ChatMessage _resolveMessage() {
    for (final m in widget.store.messages) {
      if (m.peerId == widget.initialMessage.peerId &&
          m.msgId == widget.initialMessage.msgId) {
        return m;
      }
    }
    return widget.initialMessage;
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

    if (action == 'toggle_paid_reaction_privacy') {
      setState(() {
        _togglingPrivacy = false;
        if (!ok) {
          if (_pendingPrevAnonymous != null) {
            _anonymous = _pendingPrevAnonymous!;
          }
          if (err.isNotEmpty) {
            _errorText = err;
          }
        }
        _pendingPrevAnonymous = null;
      });
      return;
    }

    if (action == 'send_paid_reaction' && _submitting) {
      if (ok) {
        widget.store.showToast('Sent ${_formatInt(_amount)} Stars');
        Navigator.of(context).pop();
      } else {
        setState(() {
          _submitting = false;
          _errorText =
              err.isNotEmpty ? err : 'Failed to send paid reaction';
        });
      }
    }
  }

  void _onPrivacyChanged(bool anonymous, ChatMessage msg) {
    if (_anonymous == anonymous) {
      return;
    }
    final prev = _anonymous;
    setState(() {
      _anonymous = anonymous;
      _errorText = '';
    });
    if (msg.myPaidReactions > 0 && msg.peerId != 0 && msg.msgId != 0) {
      setState(() {
        _pendingPrevAnonymous = prev;
        _togglingPrivacy = true;
      });
      widget.store.paidReactionAction(<String, dynamic>{
        'action': 'toggle_privacy',
        'peerId': msg.peerId,
        'msgId': msg.msgId,
        'privacy': anonymous ? 'anonymous' : 'default',
      });
    }
  }

  void _openBuyStars() {
    final hostContext = Navigator.of(context).overlay?.context ?? context;
    Navigator.of(context).pop();
    showExteraSettingsModal(hostContext, widget.store, initialPage: 'stars');
  }

  void _submit(ChatMessage msg) {
    if (_submitting || msg.peerId == 0 || msg.msgId == 0) {
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = '';
    });
    widget.store.paidReactionAction(<String, dynamic>{
      'action': 'send',
      'peerId': msg.peerId,
      'msgId': msg.msgId,
      'count': _amount,
      'privacy': _anonymous ? 'anonymous' : 'default',
    });
  }

  static String _formatInt(int value) {
    final s = value.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(s[i]);
    }
    return value < 0 ? '-$buf' : buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final msg = _resolveMessage();
        final starsBalance = widget.store.premiumStars.starsBalance;
        final insufficient =
            widget.store.premiumStars.loaded && _amount > starsBalance;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Paid Reaction',
          fontFamily: fontFamily,
          width: 444,
          maxHeight: 680,
          headerActions: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _kStarsGold.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const SolarIcon('star', size: 13.5, color: _kStarsGold),
                  const SizedBox(width: 5),
                  Text(
                    widget.store.premiumStars.loaded
                        ? _formatInt(starsBalance)
                        : '—',
                    style: TextStyle(
                      color: _kStarsGold,
                      fontSize: 12.2,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
            ),
          ],
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cfg.sectionRadius,
                  showDividers: false,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: _kStarsGold.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Center(
                            child: SolarIcon(
                              'settings_stars',
                              size: 23,
                              color: _kStarsGold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Flexible(
                                    child: Text(
                                      '${_formatInt(_amount)} Stars',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 20.0,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                  if (msg.myPaidReactions > 0) ...<Widget>[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.accentSoft,
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Text(
                                        'Sent: ${_formatInt(msg.myPaidReactions)}',
                                        style: TextStyle(
                                          color: p.accent,
                                          fontSize: 11.2,
                                          fontWeight: FontWeight.w600,
                                          fontFamily: fontFamily,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                msg.paidReactionsCount > 0
                                    ? 'Total on post: ${_formatInt(msg.paidReactionsCount)} Stars'
                                    : 'Support this post with Telegram Stars',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.2,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _LogGoldStarsSlider(
                      palette: p,
                      value: _amount.clamp(1, _kMaxStars),
                      maxValue: _kMaxStars,
                      fontFamily: fontFamily,
                      formatValue: _formatInt,
                      onChanged: (next) {
                        if (next != _amount) {
                          setState(() {
                            _amount = next;
                            _errorText = '';
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: _kQuickAmounts.map((preset) {
                        final selected = _amount == preset;
                        return _AmountPill(
                          amount: preset,
                          label: _formatInt(preset),
                          selected: selected,
                          fontFamily: fontFamily,
                          onTap: () => setState(() {
                            _amount = preset;
                            _errorText = '';
                          }),
                        );
                      }).toList(growable: false),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ExteraPillSelector<bool>(
                  palette: p,
                  fontFamily: fontFamily,
                  value: _anonymous,
                  options: const <({bool value, String label})>[
                    (value: false, label: 'Show My Name'),
                    (value: true, label: 'Send Anonymously'),
                  ],
                  onChanged: (next) => _onPrivacyChanged(next, msg),
                ),
                if (_togglingPrivacy) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    'Updating reaction privacy...',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 11.6,
                      fontFamily: fontFamily,
                    ),
                  ),
                ],
                if (insufficient) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _kStarsGold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: <Widget>[
                        const SolarIcon('info', size: 15, color: _kStarsGold),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Insufficient balance (${_formatInt(starsBalance)} Stars available)',
                            style: TextStyle(
                              color: p.isDark ? _kStarsGoldLight : _kStarsGoldDark,
                              fontSize: 12.2,
                              fontWeight: FontWeight.w500,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_errorText.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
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
                if (insufficient)
                  _GoldActionButton(
                    label: 'Buy Stars',
                    fontFamily: fontFamily,
                    onTap: _openBuyStars,
                  )
                else
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: _submitting ? null : 'star',
                    label: _submitting
                        ? 'Sending...'
                        : 'Send ${_formatInt(_amount)} Stars',
                    onTap: _submitting ? null : () => _submit(msg),
                  ),
                if (msg.topPaidReactors.isNotEmpty) ...<Widget>[
                  ExteraSectionHeader(
                    title: 'Top Paid Reactors',
                    palette: p,
                    fontFamily: fontFamily,
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                  ),
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: cfg.sectionRadius,
                    dividerIndent: 58,
                    children: <Widget>[
                      for (var i = 0; i < msg.topPaidReactors.length; i++)
                        _ReactorRow(
                          rank: i + 1,
                          reactor: msg.topPaidReactors[i],
                          store: widget.store,
                          palette: p,
                          fontFamily: fontFamily,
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

class _LogGoldStarsSlider extends StatefulWidget {
  const _LogGoldStarsSlider({
    required this.palette,
    required this.value,
    required this.maxValue,
    required this.fontFamily,
    required this.formatValue,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final int value;
  final int maxValue;
  final String fontFamily;
  final String Function(int) formatValue;
  final ValueChanged<int> onChanged;

  @override
  State<_LogGoldStarsSlider> createState() => _LogGoldStarsSliderState();
}

class _LogGoldStarsSliderState extends State<_LogGoldStarsSlider> {
  bool _dragging = false;
  bool _hovered = false;

  double _valueToFrac(int v) {
    final clamped = v.clamp(1, widget.maxValue);
    return (math.log(clamped) / math.log(widget.maxValue)).clamp(0.0, 1.0);
  }

  int _fracToValue(double f) {
    final clamped = f.clamp(0.0, 1.0);
    return math
        .exp(clamped * math.log(widget.maxValue))
        .round()
        .clamp(1, widget.maxValue);
  }

  void _updateFromDx(double dx, double width) {
    const thumbRadius = 11.0;
    final usable = math.max(1.0, width - thumbRadius * 2.0);
    final frac = ((dx - thumbRadius) / usable).clamp(0.0, 1.0);
    widget.onChanged(_fracToValue(frac));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final frac = _valueToFrac(widget.value);
    final showElevated = _dragging || _hovered;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const thumbRadius = 11.0;
        const trackHeight = 10.0;
        final usable = math.max(1.0, width - thumbRadius * 2.0);
        final thumbCx = thumbRadius + frac * usable;
        final bubbleWidth = math.max(58.0, 42.0 + widget.formatValue(widget.value).length * 7.8);
        final bubbleLeft = (thumbCx - bubbleWidth * 0.5)
            .clamp(0.0, math.max(0.0, width - bubbleWidth))
            .toDouble();
        final tailDx =
            (thumbCx - bubbleLeft).clamp(10.0, bubbleWidth - 10.0).toDouble();

        return MouseRegion(
          cursor: _dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _updateFromDx(d.localPosition.dx, width),
            onHorizontalDragStart: (d) {
              setState(() => _dragging = true);
              _updateFromDx(d.localPosition.dx, width);
            },
            onHorizontalDragUpdate: (d) =>
                _updateFromDx(d.localPosition.dx, width),
            onHorizontalDragEnd: (_) => setState(() => _dragging = false),
            onHorizontalDragCancel: () => setState(() => _dragging = false),
            child: SizedBox(
              height: 70,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  // Animated floating star counter bubble above thumb
                  Positioned(
                    left: bubbleLeft,
                    top: 0,
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 120),
                      curve: Curves.easeOutCubic,
                      scale: _dragging ? 1.09 : (showElevated ? 1.04 : 1.0),
                      alignment: Alignment.bottomCenter,
                      child: SizedBox(
                        width: bubbleWidth,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Container(
                              width: bubbleWidth,
                              height: 28,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[_kStarsGoldLight, _kStarsGold],
                                ),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: _kStarsGold.withValues(
                                      alpha: _dragging ? 0.45 : 0.28,
                                    ),
                                    blurRadius: _dragging ? 12 : 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const SolarIcon(
                                    'star',
                                    size: 12.5,
                                    color: _kGoldInk,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    widget.formatValue(widget.value),
                                    style: TextStyle(
                                      color: _kGoldInk,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: widget.fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.only(left: tailDx - 5.0),
                              child: CustomPaint(
                                size: const Size(10, 5),
                                painter: const _BubbleTailPainter(_kStarsGold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Track + thumb
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 10,
                    height: thumbRadius * 2.0,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: <Widget>[
                        // Inactive track
                        Container(
                          margin: const EdgeInsets.symmetric(
                            horizontal: thumbRadius - trackHeight * 0.5,
                          ),
                          height: trackHeight,
                          decoration: BoxDecoration(
                            color: p.isDark
                                ? Colors.white.withValues(alpha: 0.11)
                                : Colors.black.withValues(alpha: 0.09),
                            borderRadius: BorderRadius.circular(trackHeight * 0.5),
                          ),
                        ),
                        // Active golden gradient track
                        Positioned(
                          left: thumbRadius - trackHeight * 0.5,
                          width: math.max(trackHeight, thumbCx - (thumbRadius - trackHeight * 0.5) + trackHeight * 0.5),
                          child: Container(
                            height: trackHeight,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: <Color>[
                                  _kStarsGoldLight,
                                  _kStarsGold,
                                  _kStarsGoldDark,
                                ],
                              ),
                              borderRadius:
                                  BorderRadius.circular(trackHeight * 0.5),
                            ),
                          ),
                        ),
                        // Thumb
                        Positioned(
                          left: thumbCx - thumbRadius,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 110),
                            width: thumbRadius * 2.0,
                            height: thumbRadius * 2.0,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _kStarsGold,
                                width: _dragging ? 3.5 : 2.8,
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: _kStarsGold.withValues(
                                    alpha: _dragging ? 0.50 : 0.30,
                                  ),
                                  blurRadius: _dragging ? 12 : 7,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Min / max micro labels
                  Positioned(
                    left: 2,
                    right: 2,
                    bottom: 0,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          '1',
                          style: TextStyle(
                            color: p.textSecondary.withValues(alpha: 0.65),
                            fontSize: 10.2,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                          ),
                        ),
                        Text(
                          widget.formatValue(widget.maxValue),
                          style: TextStyle(
                            color: p.textSecondary.withValues(alpha: 0.65),
                            fontSize: 10.2,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BubbleTailPainter extends CustomPainter {
  const _BubbleTailPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width * 0.5, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _GoldActionButton extends StatefulWidget {
  const _GoldActionButton({
    required this.label,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_GoldActionButton> createState() => _GoldActionButtonState();
}

class _GoldActionButtonState extends State<_GoldActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 44,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: _hovered
                  ? const <Color>[Color(0xFFFFD86E), Color(0xFFF7AE33)]
                  : const <Color>[_kStarsGoldLight, _kStarsGold],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SolarIcon('star', size: 15.5, color: _kGoldInk),
              const SizedBox(width: 7),
              Text(
                widget.label,
                style: TextStyle(
                  color: _kGoldInk,
                  fontSize: 14.2,
                  fontWeight: FontWeight.w700,
                  fontFamily: widget.fontFamily,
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

class _AmountPill extends StatefulWidget {
  const _AmountPill({
    required this.amount,
    required this.label,
    required this.selected,
    required this.fontFamily,
    required this.onTap,
  });

  final int amount;
  final String label;
  final bool selected;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_AmountPill> createState() => _AmountPillState();
}

class _AmountPillState extends State<_AmountPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.selected
        ? _kStarsGold
        : (_hovered
            ? _kStarsGold.withValues(alpha: 0.22)
            : _kStarsGold.withValues(alpha: 0.12));
    // Dark espresso ink on gold yields strong readability compared to white-on-gold.
    final fg = widget.selected ? _kGoldInk : _kStarsGold;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('star', size: 12.5, color: fg),
              const SizedBox(width: 4),
              Text(
                widget.label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.6,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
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

class _ReactorRow extends StatefulWidget {
  const _ReactorRow({
    required this.rank,
    required this.reactor,
    required this.store,
    required this.palette,
    required this.fontFamily,
  });

  final int rank;
  final PaidReactionReactorItem reactor;
  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;

  @override
  State<_ReactorRow> createState() => _ReactorRowState();
}

class _ReactorRowState extends State<_ReactorRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final reactor = widget.reactor;
    final isAnon = reactor.isAnonymous || reactor.peerId == 0;
    final name = isAnon
        ? 'Anonymous'
        : (reactor.name.trim().isNotEmpty
            ? reactor.name.trim()
            : 'User ${reactor.peerId}');
    final tappable = !isAnon && reactor.peerId != 0;

    final row = AnimatedContainer(
      duration: const Duration(milliseconds: 110),
      color: (_hovered && tappable) ? p.hoverRow : Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 24,
            child: Text(
              '#${widget.rank}',
              style: TextStyle(
                color: widget.rank <= 3 ? _kStarsGold : p.textSecondary,
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
                fontFamily: widget.fontFamily,
              ),
            ),
          ),
          const SizedBox(width: 6),
          if (isAnon)
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: p.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: SolarIcon('incognito', size: 17, color: p.accent),
              ),
            )
          else
            PeerAvatar(
              size: 34,
              colorIndex: reactor.colorIndex,
              initials: reactor.initials,
              avatarCorners: widget.store.config.avatarCorners,
              store: widget.store,
              peerId: reactor.peerId,
              hasAvatar: reactor.hasAvatar,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              children: <Widget>[
                Flexible(
                  child: RichText(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    text: TextSpan(
                      children: buildAppleEmojiSpans(
                        name,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.6,
                          fontWeight: FontWeight.w500,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ),
                ),
                if (reactor.isMe) ...<Widget>[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'You',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 10.6,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _kStarsGold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SolarIcon('star', size: 12, color: _kStarsGold),
                const SizedBox(width: 4),
                Text(
                  '${reactor.count}',
                  style: TextStyle(
                    color: _kStarsGold,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: widget.fontFamily,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (!tappable) {
      return row;
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showPeerProfileModal(
          context,
          widget.store,
          peerId: reactor.peerId,
        ),
        child: row,
      ),
    );
  }
}
