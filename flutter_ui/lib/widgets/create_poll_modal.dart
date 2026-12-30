import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'solar_icon.dart';

Future<void> showCreatePollModal(
  BuildContext context,
  ChatStore store,
  int peerId, {
  int topicRootId = 0,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _CreatePollDialog(
      store: store,
      peerId: peerId,
      topicRootId: topicRootId,
    ),
  );
}

class _CreatePollDialog extends StatefulWidget {
  const _CreatePollDialog({
    required this.store,
    required this.peerId,
    required this.topicRootId,
  });

  final ChatStore store;
  final int peerId;
  final int topicRootId;

  @override
  State<_CreatePollDialog> createState() => _CreatePollDialogState();
}

class _CreatePollDialogState extends State<_CreatePollDialog> {
  static const int _kMinOptions = 2;
  static const int _kMaxOptions = 10;
  static const int _kMaxQuestionLen = 255;
  static const int _kMaxOptionLen = 100;
  static const int _kMaxExplanationLen = 200;
  static const List<({int seconds, String label})> _kCloseTimerOptions =
      <({int seconds, String label})>[
    (seconds: 0, label: 'Off'),
    (seconds: 30, label: '30s'),
    (seconds: 60, label: '1m'),
    (seconds: 120, label: '2m'),
    (seconds: 300, label: '5m'),
    (seconds: 600, label: '10m'),
  ];

  late final TextEditingController _questionCtrl;
  late final TextEditingController _explanationCtrl;
  late final List<TextEditingController> _optionCtrls;

  bool _isBroadcastChannel = false;
  bool _anonymousVoting = true;
  bool _multipleAnswers = false;
  bool _quizMode = false;
  bool _shuffleAnswers = false;
  int _closePeriodSec = 0;
  int? _correctIndex;

  @override
  void initState() {
    super.initState();
    final info = widget.store.peerInfo;
    if (info != null && info.peerId == widget.peerId) {
      _isBroadcastChannel = info.peerKind == 'channel';
    } else {
      _isBroadcastChannel = widget.store.dialogs.any(
        (d) => d.peerId == widget.peerId && d.peerKind == 'channel',
      );
    }
    _questionCtrl = TextEditingController()..addListener(_onFormChanged);
    _explanationCtrl = TextEditingController()..addListener(_onFormChanged);
    _optionCtrls = List<TextEditingController>.generate(
      _kMinOptions,
      (_) => TextEditingController()..addListener(_onFormChanged),
    );
  }

  @override
  void dispose() {
    _questionCtrl.dispose();
    _explanationCtrl.dispose();
    for (final ctrl in _optionCtrls) {
      ctrl.dispose();
    }
    super.dispose();
  }

  void _onFormChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _addOption() {
    if (_optionCtrls.length >= _kMaxOptions) return;
    setState(() {
      _optionCtrls.add(TextEditingController()..addListener(_onFormChanged));
    });
  }

  void _removeOption(int index) {
    if (_optionCtrls.length <= _kMinOptions) return;
    setState(() {
      final removed = _optionCtrls.removeAt(index);
      removed.dispose();
      if (_correctIndex != null) {
        if (_correctIndex == index) {
          _correctIndex = null;
        } else if (_correctIndex! > index) {
          _correctIndex = _correctIndex! - 1;
        }
      }
    });
  }

  void _moveOption(int from, int to) {
    if (to < 0 || to >= _optionCtrls.length || from == to) return;
    setState(() {
      final ctrl = _optionCtrls.removeAt(from);
      _optionCtrls.insert(to, ctrl);
      if (_correctIndex != null) {
        if (_correctIndex == from) {
          _correctIndex = to;
        } else if (from < _correctIndex! && _correctIndex! <= to) {
          _correctIndex = _correctIndex! - 1;
        } else if (to <= _correctIndex! && _correctIndex! < from) {
          _correctIndex = _correctIndex! + 1;
        }
      }
    });
  }

  bool get _canCreate {
    final qLen = _questionCtrl.text.trim().length;
    if (qLen == 0 || qLen > _kMaxQuestionLen) return false;
    var nonEmptyCount = 0;
    for (final ctrl in _optionCtrls) {
      final len = ctrl.text.trim().length;
      if (len > _kMaxOptionLen) return false;
      if (len > 0) {
        nonEmptyCount++;
      }
    }
    if (nonEmptyCount < _kMinOptions) return false;
    if (_quizMode) {
      if (_explanationCtrl.text.trim().length > _kMaxExplanationLen) {
        return false;
      }
      if (_correctIndex == null ||
          _correctIndex! < 0 ||
          _correctIndex! >= _optionCtrls.length) {
        return false;
      }
      if (_optionCtrls[_correctIndex!].text.trim().isEmpty) {
        return false;
      }
    }
    return true;
  }

  void _submit() {
    if (!_canCreate) return;
    final answers = <({String text, bool correct})>[];
    for (var i = 0; i < _optionCtrls.length; i++) {
      final text = _optionCtrls[i].text.trim();
      if (text.isEmpty) continue;
      answers.add((
        text: text,
        correct: _quizMode && _correctIndex == i,
      ));
    }
    if (answers.length < _kMinOptions) return;

    widget.store.createPoll(
      peerId: widget.peerId,
      topicRootId: widget.topicRootId,
      question: _questionCtrl.text.trim(),
      answers: answers,
      quiz: _quizMode,
      multipleChoice: !_quizMode && _multipleAnswers,
      publicVotes: _isBroadcastChannel ? false : !_anonymousVoting,
      shuffle: _shuffleAnswers,
      solution: _quizMode ? _explanationCtrl.text.trim() : '',
      closePeriod: _closePeriodSec,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final remaining = _kMaxOptions - _optionCtrls.length;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Create Poll',
          fontFamily: fontFamily,
          width: 440,
          maxHeight: 740,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Flexible(
                child: Scrollbar(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 6, 22, 6),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  'QUESTION',
                                  style: TextStyle(
                                    color: p.accent,
                                    fontSize: 11.8,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.4,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                              _CharCounter(
                                count: _questionCtrl.text.trim().length,
                                max: _kMaxQuestionLen,
                                palette: p,
                                fontFamily: fontFamily,
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: ExteraTextField(
                            controller: _questionCtrl,
                            palette: p,
                            fontFamily: fontFamily,
                            hintText: 'Ask a question',
                            maxLines: 2,
                            autofocus: true,
                          ),
                        ),
                        ExteraSectionHeader(
                          title: 'Answer Options',
                          palette: p,
                          fontFamily: fontFamily,
                          padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
                        ),
                      ExteraSectionCard(
                        palette: p,
                        radius: cfg.sectionRadius.clamp(14.0, 22.0),
                        dividerIndent: _quizMode ? 48.0 : 16.0,
                        children: List<Widget>.generate(
                          _optionCtrls.length,
                          (i) => _PollOptionInputRow(
                            controller: _optionCtrls[i],
                            index: i,
                            maxChars: _kMaxOptionLen,
                            quizMode: _quizMode,
                            isCorrect: _correctIndex == i,
                            canMoveUp: i > 0,
                            canMoveDown: i < _optionCtrls.length - 1,
                            canRemove: _optionCtrls.length > _kMinOptions,
                            palette: p,
                            fontFamily: fontFamily,
                            onSelectCorrect: () {
                              setState(() => _correctIndex = i);
                            },
                            onMoveUp: () => _moveOption(i, i - 1),
                            onMoveDown: () => _moveOption(i, i + 1),
                            onRemove: () => _removeOption(i),
                          ),
                        ),
                      ),
                      if (_optionCtrls.length < _kMaxOptions)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
                          child: ExteraTonalButton(
                            palette: p,
                            fontFamily: fontFamily,
                            label: 'Add Option',
                            icon: 'add',
                            height: 38,
                            radius: 12,
                            onTap: _addOption,
                          ),
                        ),
                      ExteraSectionCaption(
                        text: _quizMode
                            ? 'Select the circle next to the correct answer. '
                                '$remaining option${remaining == 1 ? '' : 's'} remaining.'
                            : 'You can add up to $_kMaxOptions options '
                                '($remaining remaining).',
                        palette: p,
                        fontFamily: fontFamily,
                        padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
                      ),
                      ExteraSectionHeader(
                        title: 'Settings',
                        palette: p,
                        fontFamily: fontFamily,
                        padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
                      ),
                      ExteraSectionCard(
                        palette: p,
                        radius: cfg.sectionRadius.clamp(14.0, 22.0),
                        dividerIndent: 16.0,
                        children: <Widget>[
                          ExteraSettingsRow(
                            palette: p,
                            fontFamily: fontFamily,
                            title: 'Anonymous Voting',
                            subtitle: _isBroadcastChannel
                                ? 'Required in broadcast channels'
                                : null,
                            switchValue:
                                _isBroadcastChannel ? true : _anonymousVoting,
                            md3Controls: cfg.md3Controls,
                            transitionMode: cfg.transitionMode,
                            onSwitchChanged: _isBroadcastChannel
                                ? null
                                : (v) => setState(() => _anonymousVoting = v),
                          ),
                          ExteraSettingsRow(
                            palette: p,
                            fontFamily: fontFamily,
                            title: 'Multiple Answers',
                            titleColor: _quizMode ? p.textMuted : null,
                            subtitle: _quizMode
                                ? 'Disabled in Quiz Mode'
                                : null,
                            switchValue: _quizMode ? false : _multipleAnswers,
                            md3Controls: cfg.md3Controls,
                            transitionMode: cfg.transitionMode,
                            onSwitchChanged: _quizMode
                                ? null
                                : (v) => setState(() => _multipleAnswers = v),
                          ),
                          ExteraSettingsRow(
                            palette: p,
                            fontFamily: fontFamily,
                            title: 'Quiz Mode',
                            subtitle: 'Single correct answer, votes cannot be retracted',
                            switchValue: _quizMode,
                            md3Controls: cfg.md3Controls,
                            transitionMode: cfg.transitionMode,
                            onSwitchChanged: (v) {
                              setState(() {
                                _quizMode = v;
                                if (v) {
                                  _multipleAnswers = false;
                                }
                              });
                            },
                          ),
                          ExteraSettingsRow(
                            palette: p,
                            fontFamily: fontFamily,
                            title: 'Shuffle Answers',
                            switchValue: _shuffleAnswers,
                            md3Controls: cfg.md3Controls,
                            transitionMode: cfg.transitionMode,
                            onSwitchChanged: (v) {
                              setState(() => _shuffleAnswers = v);
                            },
                          ),
                        ],
                      ),
                      ExteraSectionHeader(
                        title: 'Close Timer',
                        palette: p,
                        fontFamily: fontFamily,
                        padding: const EdgeInsets.fromLTRB(22, 12, 22, 6),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final opt in _kCloseTimerOptions)
                              _PollTimerPill(
                                label: opt.label,
                                selected: _closePeriodSec == opt.seconds,
                                palette: p,
                                fontFamily: fontFamily,
                                onTap: () => setState(
                                  () => _closePeriodSec = opt.seconds,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_quizMode) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 12, 22, 6),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  'EXPLANATION',
                                  style: TextStyle(
                                    color: p.accent,
                                    fontSize: 11.8,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.4,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                              _CharCounter(
                                count: _explanationCtrl.text.trim().length,
                                max: _kMaxExplanationLen,
                                palette: p,
                                fontFamily: fontFamily,
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: ExteraTextField(
                            controller: _explanationCtrl,
                            palette: p,
                            fontFamily: fontFamily,
                            hintText: 'Add an optional explanation',
                            maxLines: 3,
                          ),
                        ),
                        ExteraSectionCaption(
                          text: 'Participants see this after submitting an answer.',
                          palette: p,
                          fontFamily: fontFamily,
                          padding: const EdgeInsets.fromLTRB(22, 6, 22, 2),
                        ),
                      ],
                    ],
                  ),
                ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72),
                      width: 0.75,
                    ),
                  ),
                ),
                child: ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Create Poll',
                  onTap: _canCreate ? _submit : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CharCounter extends StatelessWidget {
  const _CharCounter({
    required this.count,
    required this.max,
    required this.palette,
    this.fontFamily,
  });

  final int count;
  final int max;
  final ExteraPalette palette;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final over = count > max;
    return Text(
      '$count/$max',
      style: TextStyle(
        color: over ? palette.danger : palette.textMuted,
        fontSize: 11.2,
        fontWeight: over ? FontWeight.w600 : FontWeight.w500,
        fontFamily: fontFamily,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      ),
    );
  }
}

class _PollTimerPill extends StatefulWidget {
  const _PollTimerPill({
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
    this.fontFamily,
  });

  final String label;
  final bool selected;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final String? fontFamily;

  @override
  State<_PollTimerPill> createState() => _PollTimerPillState();
}

class _PollTimerPillState extends State<_PollTimerPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accent
                : (_hovered ? p.hoverRow : p.settingsCard),
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.selected ? p.onAccent : p.textPrimary,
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

class _PollOptionInputRow extends StatefulWidget {
  const _PollOptionInputRow({
    required this.controller,
    required this.index,
    required this.maxChars,
    required this.quizMode,
    required this.isCorrect,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.canRemove,
    required this.palette,
    required this.onSelectCorrect,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
    this.fontFamily,
  });

  final TextEditingController controller;
  final int index;
  final int maxChars;
  final bool quizMode;
  final bool isCorrect;
  final bool canMoveUp;
  final bool canMoveDown;
  final bool canRemove;
  final ExteraPalette palette;
  final VoidCallback onSelectCorrect;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onRemove;
  final String? fontFamily;

  @override
  State<_PollOptionInputRow> createState() => _PollOptionInputRowState();
}

class _PollOptionInputRowState extends State<_PollOptionInputRow> {
  static const Color _kCorrectGreen = Color(0xFF34C759);
  bool _removeHovered = false;

  Widget _reorderBtn({
    required String tooltip,
    required bool enabled,
    required bool flipUp,
    required VoidCallback onTap,
    required ExteraPalette p,
  }) {
    final icon = SolarIcon(
      'arrow_down',
      size: 13,
      color: enabled ? p.textSecondary : p.textMuted.withValues(alpha: 0.35),
    );
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 22,
            height: 24,
            child: Center(
              child: flipUp
                  ? Transform.rotate(angle: 3.14159265, child: icon)
                  : icon,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final charCount = widget.controller.text.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (widget.quizMode) ...<Widget>[
            Tooltip(
              message: 'Correct answer',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onSelectCorrect,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12, top: 6, bottom: 6),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 21,
                      height: 21,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.isCorrect
                            ? _kCorrectGreen
                            : Colors.transparent,
                        border: Border.all(
                          color: widget.isCorrect
                              ? _kCorrectGreen
                              : p.textSecondary.withValues(alpha: 0.6),
                          width: 1.8,
                        ),
                      ),
                      child: widget.isCorrect
                          ? const Center(
                              child: SolarIcon(
                                'check',
                                size: 12,
                                color: Colors.white,
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ],
          Expanded(
            child: ExteraTextField(
              controller: widget.controller,
              palette: p,
              fontFamily: widget.fontFamily,
              hintText: 'Option ${widget.index + 1}',
              borderless: true,
            ),
          ),
          if (charCount > widget.maxChars * 0.7 || charCount > widget.maxChars)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _CharCounter(
                count: charCount,
                max: widget.maxChars,
                palette: p,
                fontFamily: widget.fontFamily,
              ),
            ),
          _reorderBtn(
            tooltip: 'Move up',
            enabled: widget.canMoveUp,
            flipUp: true,
            onTap: widget.onMoveUp,
            p: p,
          ),
          _reorderBtn(
            tooltip: 'Move down',
            enabled: widget.canMoveDown,
            flipUp: false,
            onTap: widget.onMoveDown,
            p: p,
          ),
          if (widget.canRemove)
            Tooltip(
              message: 'Remove option',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _removeHovered = true),
                onExit: (_) => setState(() => _removeHovered = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onRemove,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: _removeHovered
                          ? p.danger.withValues(alpha: 0.14)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: SolarIcon(
                        'close',
                        size: 15,
                        color: _removeHovered ? p.danger : p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
