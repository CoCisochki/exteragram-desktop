import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../apple_emoji_atlas.dart';
import '../extera_m3_controls.dart';
import '../peer_avatar.dart';
import '../settings/settings_routes.dart';
import '../solar_icon.dart';

class PollBubble extends StatefulWidget {
  const PollBubble({
    super.key,
    required this.store,
    required this.message,
    required this.poll,
    required this.palette,
    required this.config,
    this.fontFamily,
    required this.isOut,
  });

  final ChatStore store;
  final ChatMessage message;
  final PollInfo poll;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final bool isOut;

  @override
  State<PollBubble> createState() => _PollBubbleState();
}

class _PollBubbleState extends State<PollBubble> {
  final Set<String> _selectedHex = <String>{};

  @override
  void didUpdateWidget(covariant PollBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.poll.id != widget.poll.id ||
        oldWidget.message.msgId != widget.message.msgId ||
        widget.poll.hasVoted ||
        widget.poll.closed) {
      _selectedHex.clear();
    }
  }

  String _headerLabel(PollInfo poll) {
    if (poll.closed) return 'Final results';
    if (poll.quiz) return 'Quiz';
    return poll.publicVotes ? 'Public Poll' : 'Anonymous Poll';
  }

  String _voteCountLabel(int count) {
    if (count <= 0) return 'No votes';
    return count == 1 ? '1 vote' : '$count votes';
  }

  void _onOptionTap(PollAnswerInfo opt) {
    final poll = widget.poll;
    if (poll.closed || poll.hasVoted) return;
    if (poll.multiChoice) {
      setState(() {
        if (_selectedHex.contains(opt.optionHex)) {
          _selectedHex.remove(opt.optionHex);
        } else {
          _selectedHex.add(opt.optionHex);
        }
      });
    } else {
      widget.store.votePoll(
        widget.message.peerId,
        widget.message.msgId,
        <String>[opt.optionHex],
      );
    }
  }

  void _submitMultiVote() {
    if (_selectedHex.isEmpty) return;
    final ordered = widget.poll.answers
        .where((a) => _selectedHex.contains(a.optionHex))
        .map((a) => a.optionHex)
        .toList(growable: false);
    if (ordered.isEmpty) return;
    widget.store.votePoll(
      widget.message.peerId,
      widget.message.msgId,
      ordered,
    );
  }

  void _retractVote() {
    widget.store.votePoll(
      widget.message.peerId,
      widget.message.msgId,
      const <String>[],
    );
  }

  Future<void> _confirmClosePoll() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Close Poll',
      message: 'Participants will no longer be able to vote once closed.',
      confirmLabel: 'Close Poll',
      destructive: true,
    );
    if (confirmed && mounted) {
      widget.store.closePoll(widget.message.peerId, widget.message.msgId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final poll = widget.poll;
    final isOut = widget.isOut;
    final showResults = poll.hasVoted || poll.closed;

    final primaryText = isOut ? p.outText : p.textPrimary;
    final secondaryText = isOut ? p.outTime : p.textSecondary;
    final accentColor = isOut ? p.outCheck : p.accent;
    final dividerColor = isOut
        ? p.outText.withValues(alpha: 0.14)
        : p.divider.withValues(alpha: p.isDark ? 0.45 : 0.85);

    final totalVotes = poll.totalVoters > 0
        ? poll.totalVoters
        : poll.answers.fold<int>(0, (sum, a) => sum + a.votes);

    final canRetract = poll.hasVoted && !poll.closed && !poll.quiz;
    final admin = widget.store.chatAdmin;
    final isAdmin = admin != null &&
        admin.peerId == widget.message.peerId &&
        (admin.canEditInfo ||
            admin.canManageAdmins ||
            admin.canBanUsers ||
            admin.canInvite);
    final canClose = (isOut || isAdmin) && !poll.closed;
    final canViewResults = showResults && poll.publicVotes && totalVotes > 0;
    final animDuration = Material3Tokens.durationFor(
      widget.config.transitionMode,
      springMs: 360,
      standardMs: 220,
    );
    final animCurve = Material3Tokens.curveFor(widget.config.transitionMode);

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 236, maxWidth: 356),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                _headerLabel(poll),
                style: TextStyle(
                  color: secondaryText,
                  fontSize: 12.0,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.1,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (poll.multiChoice && !poll.closed && !poll.quiz) ...<Widget>[
                const SizedBox(width: 6),
                Container(
                  width: 3,
                  height: 3,
                  decoration: BoxDecoration(
                    color: secondaryText.withValues(alpha: 0.7),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Multiple answers',
                  style: TextStyle(
                    color: secondaryText,
                    fontSize: 11.8,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: buildAppleEmojiSpans(
                poll.question,
                style: TextStyle(
                  color: primaryText,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  height: 1.32,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < poll.answers.length; i++) ...<Widget>[
            _PollOptionRow(
              option: poll.answers[i],
              poll: poll,
              showResults: showResults,
              totalVotes: totalVotes,
              selected: _selectedHex.contains(poll.answers[i].optionHex),
              palette: p,
              isOut: isOut,
              primaryText: primaryText,
              secondaryText: secondaryText,
              accentColor: accentColor,
              fontFamily: widget.fontFamily,
              animDuration: animDuration,
              animCurve: animCurve,
              store: widget.store,
              voters: (canViewResults && poll.answers[i].votes > 0)
                  ? widget.store.pollVotersFor(
                      widget.message.msgId,
                      poll.answers[i].optionHex,
                      peerId: widget.message.peerId,
                    )
                  : const <PollVoterItem>[],
              onTap: showResults ? null : () => _onOptionTap(poll.answers[i]),
            ),
            if (i < poll.answers.length - 1) const SizedBox(height: 6),
          ],
          if (!showResults && poll.multiChoice) ...<Widget>[
            const SizedBox(height: 10),
            if (isOut)
              _OutBubbleVoteButton(
                label: 'Vote',
                enabled: _selectedHex.isNotEmpty,
                textColor: p.outText,
                fontFamily: widget.fontFamily,
                onTap: _selectedHex.isNotEmpty ? _submitMultiVote : null,
              )
            else
              ExteraPrimaryButton(
                palette: p,
                label: 'Vote',
                fontFamily: widget.fontFamily,
                height: 36,
                radius: 11,
                onTap: _selectedHex.isNotEmpty ? _submitMultiVote : null,
              ),
          ],
          if (poll.quiz &&
              poll.hasVoted &&
              poll.solution.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _QuizExplanationBlock(
              solution: poll.solution,
              primaryText: primaryText,
              secondaryText: secondaryText,
              accentColor: accentColor,
              isOut: isOut,
              fontFamily: widget.fontFamily,
            ),
          ],
          const SizedBox(height: 10),
          Container(height: 0.75, color: dividerColor),
          const SizedBox(height: 7),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _voteCountLabel(
                    poll.totalVoters == 0 && totalVotes > 0
                        ? totalVotes
                        : poll.totalVoters,
                  ),
                  style: TextStyle(
                    color: secondaryText,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w400,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              if (canRetract)
                _PollFooterAction(
                  label: 'Retract Vote',
                  color: accentColor,
                  fontFamily: widget.fontFamily,
                  onTap: _retractVote,
                ),
              if (canRetract && canClose) const SizedBox(width: 10),
              if (canClose)
                _PollFooterAction(
                  label: 'Close Poll',
                  color: isOut ? p.outTime : p.danger,
                  fontFamily: widget.fontFamily,
                  onTap: _confirmClosePoll,
                ),
            ],
          ),
          if (canViewResults) ...<Widget>[
            const SizedBox(height: 8),
            _PollFooterAction(
              label: 'View Results',
              color: accentColor,
              fontFamily: widget.fontFamily,
              centered: true,
              tintedBg: isOut
                  ? p.outText.withValues(alpha: 0.12)
                  : p.accentSoft,
              onTap: () => _showPollResultsDialog(context),
            ),
          ],
        ],
      ),
    );
  }

  void _showPollResultsDialog(BuildContext context) {
    final poll = widget.poll;
    final firstWithVotes = poll.answers.cast<PollAnswerInfo?>().firstWhere(
          (a) => (a?.votes ?? 0) > 0,
          orElse: () => poll.answers.isNotEmpty ? poll.answers.first : null,
        );
    if (firstWithVotes == null) {
      return;
    }
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _PollResultsDialog(
        store: widget.store,
        message: widget.message,
        poll: poll,
        initialOptionHex: firstWithVotes.optionHex,
        fontFamily: widget.fontFamily,
      ),
    );
  }
}

class _PollResultsDialog extends StatefulWidget {
  const _PollResultsDialog({
    required this.store,
    required this.message,
    required this.poll,
    required this.initialOptionHex,
    this.fontFamily,
  });

  final ChatStore store;
  final ChatMessage message;
  final PollInfo poll;
  final String initialOptionHex;
  final String? fontFamily;

  @override
  State<_PollResultsDialog> createState() => _PollResultsDialogState();
}

class _PollResultsDialogState extends State<_PollResultsDialog> {
  late String _activeHex;
  final Set<String> _loadedOptions = <String>{};
  Timer? _timeoutTimer;

  @override
  void initState() {
    super.initState();
    _activeHex = widget.initialOptionHex;
    widget.store.messagesTick.addListener(_onMessagesTick);
    _requestOption(_activeHex);
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    widget.store.messagesTick.removeListener(_onMessagesTick);
    super.dispose();
  }

  void _requestOption(String hex) {
    _activeHex = hex;
    widget.store.loadPollVoters(widget.message.peerId, widget.message.msgId, hex);
    final existing = widget.store.pollVotersFor(
      widget.message.msgId,
      hex,
      peerId: widget.message.peerId,
    );
    if (!identical(existing, const <PollVoterItem>[])) {
      _loadedOptions.add(hex);
      return;
    }
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(const Duration(seconds: 2), () {
      if (mounted && !_loadedOptions.contains(hex)) {
        setState(() => _loadedOptions.add(hex));
      }
    });
  }

  void _onMessagesTick() {
    if (!mounted) {
      return;
    }
    final existing = widget.store.pollVotersFor(
      widget.message.msgId,
      _activeHex,
      peerId: widget.message.peerId,
    );
    if (!identical(existing, const <PollVoterItem>[]) &&
        _loadedOptions.add(_activeHex)) {
      _timeoutTimer?.cancel();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final msg = widget.message;
    final poll = widget.poll;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        store.messagesTick,
        store.shellTick,
      ]),
      builder: (context, _) {
        final p = store.palette;
        final cfg = store.config;
        final fontFamily =
            widget.fontFamily ?? ExteraTypography.fontFamily(cfg.fontMode);
        final voters = store.pollVotersFor(
          msg.msgId,
          _activeHex,
          peerId: msg.peerId,
        );
        final isLoaded = _loadedOptions.contains(_activeHex) ||
            !identical(voters, const <PollVoterItem>[]);

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Poll Results',
          width: 420,
          maxHeight: 520,
          fontFamily: fontFamily,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (poll.answers.length > 1)
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 5,
                    ),
                    itemCount: poll.answers.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (context, i) {
                      final opt = poll.answers[i];
                      final active = opt.optionHex == _activeHex;
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _requestOption(opt.optionHex);
                            if (mounted) {
                              setState(() {});
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: active ? p.accent : p.settingsCard,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text.rich(
                              TextSpan(
                                children: <InlineSpan>[
                                  ...buildAppleEmojiSpans(
                                    opt.text,
                                    style: TextStyle(
                                      color:
                                          active ? p.onAccent : p.textPrimary,
                                      fontSize: 12.0,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                  TextSpan(
                                    text: ' (${opt.votes})',
                                    style: TextStyle(
                                      color: active
                                          ? p.onAccent.withValues(alpha: 0.85)
                                          : p.textSecondary,
                                      fontSize: 11.4,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ],
                              ),
                              maxLines: 1,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              Flexible(
                child: voters.isEmpty && !isLoaded
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 36),
                        child: Center(
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 28,
                            enabled: cfg.newLoadingStyle,
                          ),
                        ),
                      )
                    : voters.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 36),
                            child: Center(
                              child: Text(
                                'No public voters found',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13.0,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
                            itemCount: voters.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 4),
                            itemBuilder: (context, idx) {
                              final v = voters[idx];
                              final displayName = cfg.ayuStreamerMode
                                  ? store.redactForStreamer(
                                      v.name,
                                      fallback: 'Voter ${idx + 1}',
                                    )
                                  : v.name;
                              final handle = v.username.isNotEmpty
                                  ? (cfg.ayuStreamerMode
                                      ? store.redactForStreamer('@${v.username}')
                                      : '@${v.username}')
                                  : '';
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: v.peerId != 0
                                    ? () {
                                        Navigator.of(context).pop();
                                        store.openChat(v.peerId);
                                      }
                                    : null,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.searchBg.withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: <Widget>[
                                      PeerAvatar(
                                        size: 36,
                                        colorIndex: v.colorIndex,
                                        initials: v.initials,
                                        store: store,
                                        peerId: v.peerId,
                                        hasAvatar: v.hasAvatar,
                                        avatarCorners: cfg.avatarCorners,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: <Widget>[
                                            Text.rich(
                                              TextSpan(
                                                children: buildAppleEmojiSpans(
                                                  displayName,
                                                  style: TextStyle(
                                                    color: p.textPrimary,
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w600,
                                                    fontFamily: fontFamily,
                                                    fontFamilyFallback:
                                                        ExteraTypography
                                                            .fallbackChain,
                                                  ),
                                                ),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (handle.isNotEmpty)
                                              Text(
                                                handle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textSecondary,
                                                  fontSize: 12,
                                                  fontFamily: fontFamily,
                                                  fontFamilyFallback:
                                                      ExteraTypography
                                                          .fallbackChain,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PollOptionRow extends StatefulWidget {
  const _PollOptionRow({
    required this.option,
    required this.poll,
    required this.showResults,
    required this.totalVotes,
    required this.selected,
    required this.palette,
    required this.isOut,
    required this.primaryText,
    required this.secondaryText,
    required this.accentColor,
    required this.animDuration,
    required this.animCurve,
    required this.store,
    this.voters = const <PollVoterItem>[],
    this.fontFamily,
    this.onTap,
  });

  final PollAnswerInfo option;
  final PollInfo poll;
  final bool showResults;
  final int totalVotes;
  final bool selected;
  final ExteraPalette palette;
  final bool isOut;
  final Color primaryText;
  final Color secondaryText;
  final Color accentColor;
  final Duration animDuration;
  final Curve animCurve;
  final ChatStore store;
  final List<PollVoterItem> voters;
  final String? fontFamily;
  final VoidCallback? onTap;

  @override
  State<_PollOptionRow> createState() => _PollOptionRowState();
}

class _PollOptionRowState extends State<_PollOptionRow> {
  static const Color _kCorrectGreen = Color(0xFF34C759);
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final opt = widget.option;
    final poll = widget.poll;
    final p = widget.palette;
    final isOut = widget.isOut;

    if (!widget.showResults) {
      final hoverBg = isOut
          ? p.outText.withValues(alpha: _hovered ? 0.13 : 0.06)
          : (p.isDark
              ? Colors.white.withValues(alpha: _hovered ? 0.08 : 0.035)
              : Colors.black.withValues(alpha: _hovered ? 0.06 : 0.025));

      final indicatorFill = widget.selected
          ? (isOut ? p.outText : p.accent)
          : Colors.transparent;
      final indicatorIconColor = widget.selected
          ? (isOut ? p.outBubble : p.onAccent)
          : Colors.transparent;
      final borderColor = widget.selected
          ? (isOut ? p.outText : p.accent)
          : widget.secondaryText.withValues(alpha: _hovered ? 0.95 : 0.65);

      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: hoverBg,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 19,
                  height: 19,
                  decoration: BoxDecoration(
                    color: indicatorFill,
                    shape: BoxShape.circle,
                    border: Border.all(color: borderColor, width: 1.7),
                  ),
                  child: widget.selected
                      ? Center(
                          child: SolarIcon(
                            'check',
                            size: 12,
                            color: indicatorIconColor,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: buildAppleEmojiSpans(
                        opt.text,
                        style: TextStyle(
                          color: widget.primaryText,
                          fontSize: 13.8,
                          height: 1.28,
                          fontFamily: widget.fontFamily,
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

    final total = widget.totalVotes;
    final fraction = total > 0 ? (opt.votes / total).clamp(0.0, 1.0) : 0.0;
    final percent =
        total > 0 ? ((opt.votes * 100) / total).round().clamp(0, 100) : 0;

    final isQuizCorrect = poll.quiz && opt.correct;
    final isQuizWrong = poll.quiz && opt.chosen && !opt.correct;

    final Color barColor;
    final Color badgeBg;
    final Color badgeFg;
    final String? badgeIcon;
    Color rowTint = Colors.transparent;
    final Color correctDisplay =
        isOut ? const Color(0xFF72EE92) : _kCorrectGreen;
    final Color wrongDisplay =
        isOut ? const Color(0xFFFF8F96) : p.danger;

    if (isQuizCorrect) {
      barColor = correctDisplay;
      badgeBg = _kCorrectGreen;
      badgeFg = Colors.white;
      badgeIcon = 'check';
      rowTint = _kCorrectGreen.withValues(alpha: isOut ? 0.16 : 0.10);
    } else if (isQuizWrong) {
      barColor = wrongDisplay;
      badgeBg = p.danger;
      badgeFg = Colors.white;
      badgeIcon = 'close';
      rowTint = p.danger.withValues(alpha: isOut ? 0.16 : 0.10);
    } else if (opt.chosen) {
      barColor = widget.accentColor;
      badgeBg = isOut ? p.outText : p.accent;
      badgeFg = isOut ? p.outBubble : p.onAccent;
      badgeIcon = 'check';
    } else {
      barColor = widget.accentColor.withValues(alpha: isOut ? 0.48 : 0.42);
      badgeBg = Colors.transparent;
      badgeFg = Colors.transparent;
      badgeIcon = null;
    }

    final trackColor = isOut
        ? p.outText.withValues(alpha: 0.14)
        : (p.isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.07));

    final voteLabel = opt.votes == 1 ? '1 vote' : '${opt.votes} votes';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: rowTint,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 36,
                child: Text(
                  '$percent%',
                  style: TextStyle(
                    color: isQuizCorrect
                        ? correctDisplay
                        : (isQuizWrong ? wrongDisplay : widget.primaryText),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              if (badgeIcon != null) ...<Widget>[
                Container(
                  width: 17,
                  height: 17,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: SolarIcon(badgeIcon, size: 11, color: badgeFg),
                  ),
                ),
                const SizedBox(width: 7),
              ],
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: buildAppleEmojiSpans(
                      opt.text,
                      style: TextStyle(
                        color: widget.primaryText,
                        fontSize: 13.6,
                        fontWeight: (opt.chosen || isQuizCorrect)
                            ? FontWeight.w500
                            : FontWeight.w400,
                        height: 1.26,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.voters.isNotEmpty) ...<Widget>[
                const SizedBox(width: 6),
                SizedBox(
                  height: 18,
                  width: 18.0 +
                      ((widget.voters.length.clamp(1, 3) - 1) * 11.0),
                  child: Stack(
                    children: <Widget>[
                      for (var vi = 0;
                          vi < widget.voters.length.clamp(0, 3);
                          vi++)
                        Positioned(
                          left: vi * 11.0,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isOut ? p.outBubble : p.inBubble,
                                width: 1.2,
                              ),
                            ),
                            child: PeerAvatar(
                              size: 16,
                              colorIndex: widget.voters[vi].colorIndex,
                              initials: widget.voters[vi].initials,
                              store: widget.store,
                              peerId: widget.voters[vi].peerId,
                              hasAvatar: widget.voters[vi].hasAvatar,
                              avatarCorners: 16,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Text(
                voteLabel,
                style: TextStyle(
                  color: widget.secondaryText,
                  fontSize: 11.5,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Container(
              height: 5.5,
              color: trackColor,
              alignment: Alignment.centerLeft,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.0, end: fraction),
                duration: widget.animDuration,
                curve: widget.animCurve,
                builder: (context, value, _) {
                  final visibleWidth = value > 0 ? value.clamp(0.025, 1.0) : 0.0;
                  return FractionallySizedBox(
                    widthFactor: visibleWidth,
                    heightFactor: 1.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuizExplanationBlock extends StatelessWidget {
  const _QuizExplanationBlock({
    required this.solution,
    required this.primaryText,
    required this.secondaryText,
    required this.accentColor,
    required this.isOut,
    this.fontFamily,
  });

  final String solution;
  final Color primaryText;
  final Color secondaryText;
  final Color accentColor;
  final bool isOut;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isOut
            ? primaryText.withValues(alpha: 0.10)
            : accentColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(color: accentColor, width: 2.5),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: SolarIcon('info', size: 15, color: accentColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Explanation',
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: buildAppleEmojiSpans(
                      solution,
                      style: TextStyle(
                        color: primaryText.withValues(alpha: 0.92),
                        fontSize: 12.8,
                        height: 1.32,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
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

class _OutBubbleVoteButton extends StatefulWidget {
  const _OutBubbleVoteButton({
    required this.label,
    required this.enabled,
    required this.textColor,
    this.fontFamily,
    this.onTap,
  });

  final String label;
  final bool enabled;
  final Color textColor;
  final String? fontFamily;
  final VoidCallback? onTap;

  @override
  State<_OutBubbleVoteButton> createState() => _OutBubbleVoteButtonState();
}

class _OutBubbleVoteButtonState extends State<_OutBubbleVoteButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final alpha = !widget.enabled
        ? 0.10
        : (_hovered ? 0.28 : 0.20);
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 36,
          decoration: BoxDecoration(
            color: widget.textColor.withValues(alpha: alpha),
            borderRadius: BorderRadius.circular(11),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.textColor
                  .withValues(alpha: widget.enabled ? 1.0 : 0.55),
              fontSize: 13.6,
              fontWeight: FontWeight.w500,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}

class _PollFooterAction extends StatefulWidget {
  const _PollFooterAction({
    required this.label,
    required this.color,
    required this.onTap,
    this.fontFamily,
    this.centered = false,
    this.tintedBg,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;
  final String? fontFamily;
  final bool centered;
  final Color? tintedBg;

  @override
  State<_PollFooterAction> createState() => _PollFooterActionState();
}

class _PollFooterActionState extends State<_PollFooterAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered
        ? widget.color.withValues(alpha: 0.18)
        : (widget.tintedBg ?? Colors.transparent);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          padding: EdgeInsets.symmetric(
            horizontal: widget.centered ? 10 : 7,
            vertical: widget.centered ? 6 : 3,
          ),
          alignment: widget.centered ? Alignment.center : null,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(widget.centered ? 10 : 7),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.color,
              fontSize: 12.2,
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
