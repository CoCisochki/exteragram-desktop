import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

const Color _kStarsGold = Color(0xFFF5A623);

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
  static const List<int> _kQuickAmounts = <int>[1, 5, 10, 50, 100, 500];

  int _amount = 10;
  late bool _anonymous;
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
        if (!ok && err.isNotEmpty) {
          _errorText = err;
        }
      });
      return;
    }

    if (action == 'send_paid_reaction' && _submitting) {
      if (ok) {
        widget.store.showToast('Sent $_amount Stars');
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
    setState(() {
      _anonymous = anonymous;
      _errorText = '';
    });
    if (msg.myPaidReactions > 0 && msg.peerId != 0 && msg.msgId != 0) {
      setState(() => _togglingPrivacy = true);
      widget.store.paidReactionAction(<String, dynamic>{
        'action': 'toggle_privacy',
        'peerId': msg.peerId,
        'msgId': msg.msgId,
        'privacy': anonymous ? 'anonymous' : 'default',
      });
    }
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
          width: 432,
          maxHeight: 650,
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
                    const SizedBox(height: 14),
                    ExteraM3Slider(
                      palette: p,
                      value: _amount.toDouble().clamp(1.0, 500.0),
                      min: 1.0,
                      max: 500.0,
                      divisions: 499,
                      md3: cfg.md3Controls,
                      onChanged: (val) {
                        final rounded = math.max(1, val.round());
                        if (rounded != _amount) {
                          setState(() {
                            _amount = rounded;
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
                          palette: p,
                          amount: preset,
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
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: _kStarsGold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Insufficient balance (${_formatInt(starsBalance)} Stars available)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _kStarsGold,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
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
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: _submitting ? null : 'star',
                  label: _submitting
                      ? 'Sending...'
                      : 'Send ${_formatInt(_amount)} Stars',
                  onTap: (_submitting || insufficient)
                      ? null
                      : () => _submit(msg),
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

class _AmountPill extends StatefulWidget {
  const _AmountPill({
    required this.palette,
    required this.amount,
    required this.selected,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final int amount;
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
    final p = widget.palette;
    final bg = widget.selected
        ? _kStarsGold
        : (_hovered
            ? _kStarsGold.withValues(alpha: 0.20)
            : _kStarsGold.withValues(alpha: 0.12));
    final fg = widget.selected ? Colors.white : _kStarsGold;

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
                '${widget.amount}',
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

class _ReactorRow extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final p = palette;
    final isAnon = reactor.isAnonymous || reactor.peerId == 0;
    final name = isAnon
        ? 'Anonymous'
        : (reactor.name.trim().isNotEmpty
            ? reactor.name.trim()
            : 'User ${reactor.peerId}');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 24,
            child: Text(
              '#$rank',
              style: TextStyle(
                color: rank <= 3 ? _kStarsGold : p.textSecondary,
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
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
              avatarCorners: store.config.avatarCorners,
              store: store,
              peerId: reactor.peerId,
              hasAvatar: reactor.hasAvatar,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.6,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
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
                        fontFamily: fontFamily,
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
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
