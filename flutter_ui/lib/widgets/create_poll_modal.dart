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

  late final TextEditingController _questionCtrl;
  late final TextEditingController _explanationCtrl;
  late final List<TextEditingController> _optionCtrls;

  bool _anonymousVoting = true;
  bool _multipleAnswers = false;
  bool _quizMode = false;
  bool _shuffleAnswers = false;
  int? _correctIndex;

  @override
  void initState() {
    super.initState();
    _questionCtrl = TextEditingController()..addListener(_onFormChanged);
    _explanationCtrl = TextEditingController();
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

  bool get _canCreate {
    if (_questionCtrl.text.trim().isEmpty) return false;
    var nonEmptyCount = 0;
    for (final ctrl in _optionCtrls) {
      if (ctrl.text.trim().isNotEmpty) {
        nonEmptyCount++;
      }
    }
    if (nonEmptyCount < _kMinOptions) return false;
    if (_quizMode) {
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
      publicVotes: !_anonymousVoting,
      shuffle: _shuffleAnswers,
      solution: _quizMode ? _explanationCtrl.text.trim() : '',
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
                        ExteraSectionHeader(
                          title: 'Question',
                          palette: p,
                          fontFamily: fontFamily,
                          padding: const EdgeInsets.fromLTRB(22, 6, 22, 6),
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
                            quizMode: _quizMode,
                            isCorrect: _correctIndex == i,
                            canRemove: _optionCtrls.length > _kMinOptions,
                            palette: p,
                            fontFamily: fontFamily,
                            onSelectCorrect: () {
                              setState(() => _correctIndex = i);
                            },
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
                            switchValue: _anonymousVoting,
                            md3Controls: cfg.md3Controls,
                            transitionMode: cfg.transitionMode,
                            onSwitchChanged: (v) {
                              setState(() => _anonymousVoting = v);
                            },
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
                      if (_quizMode) ...<Widget>[
                        ExteraSectionHeader(
                          title: 'Explanation',
                          palette: p,
                          fontFamily: fontFamily,
                          padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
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

class _PollOptionInputRow extends StatefulWidget {
  const _PollOptionInputRow({
    required this.controller,
    required this.index,
    required this.quizMode,
    required this.isCorrect,
    required this.canRemove,
    required this.palette,
    required this.onSelectCorrect,
    required this.onRemove,
    this.fontFamily,
  });

  final TextEditingController controller;
  final int index;
  final bool quizMode;
  final bool isCorrect;
  final bool canRemove;
  final ExteraPalette palette;
  final VoidCallback onSelectCorrect;
  final VoidCallback onRemove;
  final String? fontFamily;

  @override
  State<_PollOptionInputRow> createState() => _PollOptionInputRowState();
}

class _PollOptionInputRowState extends State<_PollOptionInputRow> {
  static const Color _kCorrectGreen = Color(0xFF34C759);
  bool _removeHovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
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
