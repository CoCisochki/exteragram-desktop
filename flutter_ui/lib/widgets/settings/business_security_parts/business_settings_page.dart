part of '../business_security_extra_pages.dart';

class BusinessSettingsPage extends StatefulWidget {
  const BusinessSettingsPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<BusinessSettingsPage> createState() => _BusinessSettingsPageState();
}

class _BusinessSettingsPageState extends State<BusinessSettingsPage> {
  int _lastBusinessSeq = 0;
  Map<String, dynamic>? _lastBusinessRes;

  @override
  void initState() {
    super.initState();
    _lastBusinessRes = widget.store.businessActionNotifier.value;
    _lastBusinessSeq = (_lastBusinessRes?['seq'] as num?)?.toInt() ?? 0;
    widget.store.businessActionNotifier.addListener(_onBusinessAction);
    widget.store.businessAction(const <String, dynamic>{'action': 'load'});
  }

  @override
  void didUpdateWidget(covariant BusinessSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.businessActionNotifier.removeListener(_onBusinessAction);
      _lastBusinessRes = widget.store.businessActionNotifier.value;
      _lastBusinessSeq = (_lastBusinessRes?['seq'] as num?)?.toInt() ?? 0;
      widget.store.businessActionNotifier.addListener(_onBusinessAction);
    }
  }

  @override
  void dispose() {
    widget.store.businessActionNotifier.removeListener(_onBusinessAction);
    super.dispose();
  }

  void _onBusinessAction() {
    final res = widget.store.businessActionNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq > 0) {
      if (seq <= _lastBusinessSeq) {
        return;
      }
      _lastBusinessSeq = seq;
    } else if (identical(res, _lastBusinessRes)) {
      return;
    }
    _lastBusinessRes = res;
    if (res['ok'] as bool? ?? false) {
      widget.store.showToast('Business settings updated');
      widget.store.businessAction(const <String, dynamic>{'action': 'load'});
    } else {
      final err = (res['error'] as String? ?? '').trim();
      widget.store.showToast(
        err.isNotEmpty ? err : 'Failed to update business settings',
      );
    }
  }

  static const List<String> _kWeekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static String _fmtMin(int minutes) {
    final clamped = minutes.clamp(0, 1440);
    final h = clamped ~/ 60;
    final m = clamped % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  Future<int?> _pickMinuteOfDay({
    required String title,
    required int currentMin,
    required bool allow24hEnd,
  }) {
    final options = <int>[
      for (var m = 0; m < 1440; m += 30) m,
      if (allow24hEnd) 1440,
    ];
    return showExteraDialog<int>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: widget.palette,
        config: widget.config,
        title: title,
        fontFamily: widget.fontFamily,
        width: 340,
        maxHeight: 420,
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.0,
          ),
          itemCount: options.length,
          itemBuilder: (context, index) {
            final min = options[index];
            final active = min == currentMin;
            final p = widget.palette;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(ctx).pop(min),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active
                        ? p.accent
                        : (p.isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.05)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    min == 1440 ? '24:00' : _fmtMin(min),
                    style: TextStyle(
                      color: active ? p.onAccent : p.textPrimary,
                      fontSize: 12.2,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      fontFamily: widget.fontFamily,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _editHours(BusinessStateData b) async {
    await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _BusinessHoursDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        data: b,
        pickMinuteOfDay: ({
          required String title,
          required int currentMin,
          required bool allow24hEnd,
        }) =>
            _pickMinuteOfDay(
          title: title,
          currentMin: currentMin,
          allow24hEnd: allow24hEnd,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final b = widget.store.businessState;

    final locationSub = b.locationAddress.isNotEmpty
        ? b.locationAddress
        : 'Display the location of your business on your account.';
    final hoursSub = _formatOpeningHoursSummary(b);
    final quickSub = b.quickReplies.isNotEmpty
        ? '${b.quickReplies.length} shortcut(s) configured.'
        : 'Set up shortcuts with rich text and media to respond to messages faster.';
    final greetingSub = b.greetingEnabled
        ? '${_shortcutLabelById(b, b.greetingShortcutId)} · ${b.greetingNoActivityDays}d'
        : 'Create greetings that will be automatically sent to new customers.';
    final awaySub = b.awayEnabled
        ? '${_shortcutLabelById(b, b.awayShortcutId)} · ${b.awayScheduleMode}'
        : 'Define messages that are automatically sent when you are off.';
    final linksSub = b.chatLinks.isNotEmpty
        ? '${b.chatLinks.length} active link(s).'
        : 'Create links that start a chat with you, suggesting the first message.';
    final botsSub = b.bots.isNotEmpty
        ? '${b.bots.length} connected bot(s).'
        : 'Connect bots to automate replies and handle customer chats.';
    final introSub = b.introTitle.isNotEmpty
        ? b.introTitle
        : (b.introDescription.isNotEmpty
            ? b.introDescription
            : 'Customize the message people see before they start a chat with you.');

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
      children: <Widget>[
        _BusinessHeroSection(
          palette: p,
          fontFamily: widget.fontFamily,
          animate: widget.store.coreSettings
              .isAnimationEnabled(PowerSavingBits.animations),
          isPremium: b.isPremium,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 64,
          children: <Widget>[
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFFF5821F),
              icon: 'settings_business',
              title: 'Location',
              subtitle: locationSub,
              onTap: () => _editLocation(b),
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFFF06A38),
              icon: 'autodelete',
              title: 'Opening Hours',
              subtitle: hoursSub,
              onTap: () => _editHours(b),
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFFEE5456),
              icon: 'reply',
              title: 'Quick Replies',
              subtitle: quickSub,
              onTap: _openQuickRepliesDialog,
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFFE6447D),
              icon: 'chat_bubble',
              title: 'Greeting Messages',
              subtitle: greetingSub,
              onTap: () => _editGreeting(b),
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFFC242C9),
              icon: 'moon',
              title: 'Away Messages',
              subtitle: awaySub,
              onTap: () => _editAway(b),
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFF9B51E0),
              icon: 'link',
              title: 'Links to Chat',
              subtitle: linksSub,
              onTap: _openChatLinksDialog,
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFF6C63FF),
              icon: 'info',
              title: 'Start Page',
              subtitle: introSub,
              onTap: () => _editIntro(b),
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFF4E7DF9),
              icon: 'bot',
              title: 'Chatbots',
              subtitle: botsSub,
              onTap: _openChatbotsDialog,
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFF389FF6),
              icon: 'folder',
              title: 'Tags for Chats',
              subtitle:
                  'Label your chats using colored tags based on their chat folders.',
              trailing: ExteraM3Switch(
                palette: p,
                value: b.folderTags,
                md3: cfg.md3Controls,
                transitionMode: cfg.transitionMode,
                onChanged: (val) => widget.store.toggleBusinessFolderTags(val),
              ),
              onTap: () => widget.store.toggleBusinessFolderTags(!b.folderTags),
            ),
          ],
        ),
        if (!b.isPremium)
          ExteraSectionCaption(
            text:
                'Telegram Business features require an active Telegram Premium subscription.',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
      ],
    );
  }
}

class _BusinessHoursDialog extends StatefulWidget {
  const _BusinessHoursDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.data,
    required this.pickMinuteOfDay,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final BusinessStateData data;
  final Future<int?> Function({
    required String title,
    required int currentMin,
    required bool allow24hEnd,
  }) pickMinuteOfDay;

  @override
  State<_BusinessHoursDialog> createState() => _BusinessHoursDialogState();
}

class _BusinessHoursDialogState extends State<_BusinessHoursDialog> {
  static const int _daySec = 86400;
  static const int _weekSec = 7 * _daySec;
  late final TextEditingController _tzCtrl;
  final List<bool> _dayEnabled = List<bool>.filled(7, false);
  final List<List<({int open, int close})>> _shifts =
      List<List<({int open, int close})>>.generate(
    7,
    (_) => <({int open, int close})>[],
  );

  @override
  void initState() {
    super.initState();
    final b = widget.data;
    _tzCtrl = TextEditingController(
      text: b.hoursTimezoneId.isNotEmpty ? b.hoursTimezoneId : 'UTC',
    );
    for (final iv in b.hoursWeekly) {
      final start = (iv['start'] as num?)?.toInt() ?? 0;
      final end = (iv['end'] as num?)?.toInt() ?? 0;
      if (end <= start) continue;
      void addOverlap(int ivS, int ivE) {
        for (var d = 0; d < 7; d++) {
          final ds = d * _daySec;
          final de = (d + 1) * _daySec;
          final ovS = math.max(ivS, ds);
          final ovE = math.min(ivE, de);
          if (ovE > ovS) {
            _dayEnabled[d] = true;
            _shifts[d].add((
              open: (ovS - ds) ~/ 60,
              close: ((ovE - ds) ~/ 60).clamp(30, 1440),
            ));
          }
        }
      }

      addOverlap(start, math.min(end, _weekSec));
      if (end > _weekSec) {
        addOverlap(0, math.min(end - _weekSec, _weekSec));
      }
    }
    for (var d = 0; d < 7; d++) {
      _shifts[d].sort((a, b) => a.open.compareTo(b.open));
    }
  }

  @override
  void dispose() {
    _tzCtrl.dispose();
    super.dispose();
  }

  Widget _timeChip({
    required String label,
    required VoidCallback onTap,
  }) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: p.accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: p.accent,
              fontSize: 12.2,
              fontWeight: FontWeight.w600,
              fontFamily: widget.fontFamily,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Opening Hours',
      fontFamily: widget.fontFamily,
      width: 440,
      maxHeight: 620,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ExteraTextField(
                    controller: _tzCtrl,
                    palette: p,
                    fontFamily: widget.fontFamily,
                    labelText: 'Timezone ID',
                    hintText: 'e.g. America/New_York or UTC',
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      _timeChip(
                        label: 'Mon–Fri 09:00–18:00',
                        onTap: () => setState(() {
                          for (var d = 0; d < 7; d++) {
                            _dayEnabled[d] = d < 5;
                            _shifts[d]
                              ..clear()
                              ..add((open: 9 * 60, close: 18 * 60));
                          }
                        }),
                      ),
                      _timeChip(
                        label: 'Open 24/7',
                        onTap: () => setState(() {
                          for (var d = 0; d < 7; d++) {
                            _dayEnabled[d] = true;
                            _shifts[d]
                              ..clear()
                              ..add((open: 0, close: 1440));
                          }
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ExteraSectionCard(
                    palette: p,
                    radius: 18,
                    margin: EdgeInsets.zero,
                    dividerIndent: 14,
                    children: <Widget>[
                      for (var d = 0; d < 7; d++)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      _BusinessSettingsPageState._kWeekdays[d],
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 13.8,
                                        fontWeight: FontWeight.w500,
                                        fontFamily: widget.fontFamily,
                                      ),
                                    ),
                                  ),
                                  if (!_dayEnabled[d])
                                    Padding(
                                      padding: const EdgeInsets.only(right: 10),
                                      child: Text(
                                        'Closed',
                                        style: TextStyle(
                                          color: p.textMuted,
                                          fontSize: 12.2,
                                          fontFamily: widget.fontFamily,
                                        ),
                                      ),
                                    ),
                                  ExteraM3Switch(
                                    palette: p,
                                    value: _dayEnabled[d],
                                    md3: cfg.md3Controls,
                                    transitionMode: cfg.transitionMode,
                                    onChanged: (v) => setState(() {
                                      _dayEnabled[d] = v;
                                      if (v && _shifts[d].isEmpty) {
                                        _shifts[d].add(
                                          (open: 9 * 60, close: 18 * 60),
                                        );
                                      }
                                    }),
                                  ),
                                ],
                              ),
                              if (_dayEnabled[d]) ...<Widget>[
                                for (var si = 0; si < _shifts[d].length; si++)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Row(
                                      children: <Widget>[
                                        _timeChip(
                                          label: _BusinessSettingsPageState
                                              ._fmtMin(_shifts[d][si].open),
                                          onTap: () async {
                                            final cur = _shifts[d][si];
                                            final picked =
                                                await widget.pickMinuteOfDay(
                                              title:
                                                  '${_BusinessSettingsPageState._kWeekdays[d]} Open',
                                              currentMin: cur.open,
                                              allow24hEnd: false,
                                            );
                                            if (picked != null && mounted) {
                                              setState(() {
                                                final nextClose =
                                                    cur.close <= picked
                                                        ? math.min(
                                                            1440,
                                                            picked + 60,
                                                          )
                                                        : cur.close;
                                                _shifts[d][si] = (
                                                  open: picked,
                                                  close: nextClose,
                                                );
                                              });
                                            }
                                          },
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: Text(
                                            'to',
                                            style: TextStyle(
                                              color: p.textSecondary,
                                              fontSize: 12.2,
                                              fontFamily: widget.fontFamily,
                                            ),
                                          ),
                                        ),
                                        _timeChip(
                                          label: _shifts[d][si].close == 1440
                                              ? '24:00'
                                              : _BusinessSettingsPageState
                                                  ._fmtMin(
                                                  _shifts[d][si].close,
                                                ),
                                          onTap: () async {
                                            final cur = _shifts[d][si];
                                            final picked =
                                                await widget.pickMinuteOfDay(
                                              title:
                                                  '${_BusinessSettingsPageState._kWeekdays[d]} Close',
                                              currentMin: cur.close,
                                              allow24hEnd: true,
                                            );
                                            if (picked != null && mounted) {
                                              setState(() {
                                                _shifts[d][si] = (
                                                  open: cur.open,
                                                  close: picked,
                                                );
                                              });
                                            }
                                          },
                                        ),
                                        const Spacer(),
                                        if (_shifts[d].length > 1)
                                          MouseRegion(
                                            cursor: SystemMouseCursors.click,
                                            child: GestureDetector(
                                              onTap: () => setState(
                                                () => _shifts[d].removeAt(si),
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(4),
                                                child: SolarIcon(
                                                  'close',
                                                  size: 14,
                                                  color: p.danger,
                                                ),
                                              ),
                                            ),
                                          )
                                        else
                                          _timeChip(
                                            label: '24h',
                                            onTap: () => setState(() {
                                              _shifts[d][0] = (
                                                open: 0,
                                                close: 1440,
                                              );
                                            }),
                                          ),
                                      ],
                                    ),
                                  ),
                                const SizedBox(height: 6),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: _timeChip(
                                    label: 'Add shift',
                                    onTap: () => setState(() {
                                      _shifts[d].add(
                                        (open: 14 * 60, close: 18 * 60),
                                      );
                                    }),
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
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: ExteraDangerButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Clear',
                    onTap: () {
                      widget.store.businessAction(const <String, dynamic>{
                        'action': 'save_hours',
                        'timezoneId': '',
                        'intervals': <Map<String, dynamic>>[],
                      });
                      Navigator.of(context).pop(false);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Save',
                    onTap: () {
                      final tz = _tzCtrl.text.trim();
                      final intervals = <Map<String, dynamic>>[];
                      for (var d = 0; d < 7; d++) {
                        if (!_dayEnabled[d]) continue;
                        for (final shift in _shifts[d]) {
                          final s = d * _daySec + shift.open * 60;
                          var e = d * _daySec + shift.close * 60;
                          if (e <= s) {
                            e += _daySec;
                          }
                          if (e > _weekSec) {
                            intervals.add(
                              <String, dynamic>{'start': s, 'end': _weekSec},
                            );
                            final wrappedEnd = e % _weekSec;
                            if (wrappedEnd > 0) {
                              intervals.add(<String, dynamic>{
                                'start': 0,
                                'end': wrappedEnd,
                              });
                            }
                          } else {
                            intervals.add(
                              <String, dynamic>{'start': s, 'end': e},
                            );
                          }
                        }
                      }
                      widget.store.businessAction(<String, dynamic>{
                        'action': 'save_hours',
                        'timezoneId': tz.isEmpty ? 'UTC' : tz,
                        'intervals': intervals,
                      });
                      Navigator.of(context).pop(true);
                    },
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
