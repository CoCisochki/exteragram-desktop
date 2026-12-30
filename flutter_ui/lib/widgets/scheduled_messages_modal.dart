import 'dart:async';
import 'dart:convert';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

const int _kScheduleWhenOnlineSentinel = 0x7FFFFFFE;
const int _kScheduleWhenOnlineThreshold = 0x7FFFFFF0;

const List<String> _kMonths = <String>[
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

String _twoDigits(int n) => n < 10 ? '0$n' : '$n';

String _formatScheduleDateTime(int unixSeconds) {
  if (unixSeconds >= _kScheduleWhenOnlineThreshold) {
    return 'When online';
  }
  if (unixSeconds <= 0) {
    return 'Scheduled';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final targetDay = DateTime(dt.year, dt.month, dt.day);
  final dayDiff = targetDay.difference(today).inDays;
  final timeStr = '${_twoDigits(dt.hour)}:${_twoDigits(dt.minute)}';

  if (dayDiff == 0) {
    return 'Today, $timeStr';
  }
  if (dayDiff == 1) {
    return 'Tomorrow, $timeStr';
  }
  final month = _kMonths[dt.month - 1];
  if (dt.year == now.year) {
    return '$month ${dt.day}, $timeStr';
  }
  return '$month ${dt.day}, ${dt.year}, $timeStr';
}

Future<void> showScheduledMessagesModal(
  BuildContext context,
  ChatStore store,
  int peerId,
) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ScheduledMessagesDialog(store: store, peerId: peerId),
  );
}

class _ScheduledMessagesDialog extends StatefulWidget {
  const _ScheduledMessagesDialog({
    required this.store,
    required this.peerId,
  });

  final ChatStore store;
  final int peerId;

  @override
  State<_ScheduledMessagesDialog> createState() =>
      _ScheduledMessagesDialogState();
}

class _ScheduledMessagesDialogState extends State<_ScheduledMessagesDialog> {
  bool _loaded = false;
  Timer? _timeoutTimer;

  @override
  void initState() {
    super.initState();
    widget.store.messagesTick.addListener(_onMessagesTick);
    widget.store.loadScheduled(widget.peerId);
    _checkLoaded();
    if (!_loaded) {
      _timeoutTimer = Timer(const Duration(seconds: 2), () {
        if (mounted && !_loaded) {
          setState(() => _loaded = true);
        }
      });
    }
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    widget.store.messagesTick.removeListener(_onMessagesTick);
    super.dispose();
  }

  void _checkLoaded() {
    final items = widget.store.scheduledFor(widget.peerId);
    if (!identical(items, const <ScheduledMessageItem>[])) {
      _loaded = true;
      _timeoutTimer?.cancel();
    }
  }

  void _onMessagesTick() {
    if (!mounted) {
      return;
    }
    final wasLoaded = _loaded;
    _checkLoaded();
    if (!wasLoaded && _loaded) {
      setState(() {});
    }
  }

  Future<void> _confirmDelete(
    ScheduledMessageItem item,
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
  ) async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      fontFamily: fontFamily,
      title: 'Delete Scheduled Message',
      message: 'Remove this message from the schedule queue?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed && mounted) {
      widget.store.deleteScheduled(widget.peerId, item.remoteMsgId);
    }
  }

  Future<void> _reschedule(
    ScheduledMessageItem item,
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
  ) async {
    final isUser = widget.store.dialogs
        .any((d) => d.peerId == widget.peerId && d.peerKind == 'user');
    final nextDate = await showScheduleDatePicker(
      context,
      p,
      cfg,
      fontFamily: fontFamily,
      allowWhenOnline: isUser,
    );
    if (nextDate == null || !mounted) {
      return;
    }
    widget.store.sendScheduledText(
      widget.peerId,
      jsonEncode(<String, dynamic>{
        '__scheduledOp': 'reschedule',
        'localMsgId': item.localMsgId.toString(),
        'remoteMsgId': item.remoteMsgId.toString(),
        'scheduleDate': nextDate,
      }),
      nextDate,
      replyToMsgId: -1,
    );
  }

  Future<void> _editScheduled(
    ScheduledMessageItem item,
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
  ) async {
    final nextText = await showExteraTextInputDialog(
      context,
      palette: p,
      config: cfg,
      fontFamily: fontFamily,
      title: item.hasMedia ? 'Edit Caption' : 'Edit Scheduled Message',
      initialValue: item.text,
      hintText: item.hasMedia ? 'Caption' : 'Message text',
      confirmLabel: 'Save',
      maxLines: 4,
    );
    if (nextText == null || !mounted) {
      return;
    }
    final trimmed = nextText.trim();
    if (!item.hasMedia && trimmed.isEmpty) {
      return;
    }
    widget.store.sendScheduledText(
      widget.peerId,
      jsonEncode(<String, dynamic>{
        '__scheduledOp': 'edit',
        'localMsgId': item.localMsgId.toString(),
        'remoteMsgId': item.remoteMsgId.toString(),
        'text': trimmed,
      }),
      item.date,
      replyToMsgId: -1,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final items = widget.store.scheduledFor(widget.peerId);
        final isLoaded =
            _loaded || !identical(items, const <ScheduledMessageItem>[]);
        final dividerColor = p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72);
        final cardRadius = cfg.sectionRadius.clamp(14.0, 22.0);

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Scheduled Messages',
          fontFamily: fontFamily,
          width: 460,
          maxHeight: 580,
          child: items.isEmpty && !isLoaded
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: ExteraM3Loader(
                      color: p.accent,
                      size: 28,
                      enabled: cfg.newLoadingStyle,
                    ),
                  ),
                )
              : items.isEmpty
                  ? Padding(
                  padding: const EdgeInsets.fromLTRB(28, 34, 28, 42),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.13),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SolarIcon(
                            'history',
                            size: 28,
                            color: p.accent,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'No Scheduled Messages',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 15.0,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Messages scheduled for later delivery in this chat will appear here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.0,
                          height: 1.35,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: p.settingsCard,
                      borderRadius: BorderRadius.circular(cardRadius),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListView.separated(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, __) => Padding(
                        padding: const EdgeInsets.only(left: 16),
                        child: ColoredBox(
                          color: dividerColor,
                          child: const SizedBox(
                            width: double.infinity,
                            height: 0.75,
                          ),
                        ),
                      ),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return _ScheduledMessageRow(
                          item: item,
                          palette: p,
                          fontFamily: fontFamily,
                          onSendNow: () => widget.store.sendScheduledNow(
                            widget.peerId,
                            item.remoteMsgId,
                          ),
                          onReschedule: () =>
                              _reschedule(item, p, cfg, fontFamily),
                          onEdit: () =>
                              _editScheduled(item, p, cfg, fontFamily),
                          onDelete: () =>
                              _confirmDelete(item, p, cfg, fontFamily),
                        );
                      },
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _ScheduledMessageRow extends StatefulWidget {
  const _ScheduledMessageRow({
    required this.item,
    required this.palette,
    required this.onSendNow,
    required this.onReschedule,
    required this.onEdit,
    required this.onDelete,
    this.fontFamily,
  });

  final ScheduledMessageItem item;
  final ExteraPalette palette;
  final VoidCallback onSendNow;
  final VoidCallback onReschedule;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final String? fontFamily;

  @override
  State<_ScheduledMessageRow> createState() => _ScheduledMessageRowState();
}

class _ScheduledMessageRowState extends State<_ScheduledMessageRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final trimmed = item.text.trim();
    final preview = trimmed.isNotEmpty
        ? trimmed
        : (item.hasMedia ? 'Media attachment' : 'Message');
    final dateLabel = _formatScheduleDateTime(item.date);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        color: _hovered ? p.hoverRow : Colors.transparent,
        padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                SolarIcon('history', size: 14, color: p.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    dateLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 12.4,
                      fontWeight: FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                if (item.hasMedia && trimmed.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Media',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 11.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              preview,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 14.0,
                height: 1.3,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: <Widget>[
                ExteraTonalButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Send Now',
                  icon: 'send',
                  height: 30,
                  radius: 10,
                  expanded: false,
                  onTap: item.remoteMsgId > 0 ? widget.onSendNow : null,
                ),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Reschedule',
                  icon: 'history',
                  height: 30,
                  radius: 10,
                  expanded: false,
                  onTap: item.remoteMsgId > 0 ? widget.onReschedule : null,
                ),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Edit',
                  icon: 'edit',
                  height: 30,
                  radius: 10,
                  expanded: false,
                  onTap: item.remoteMsgId > 0 ? widget.onEdit : null,
                ),
                ExteraDangerButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Delete',
                  icon: 'delete',
                  height: 30,
                  radius: 10,
                  expanded: false,
                  onTap: item.remoteMsgId > 0 ? widget.onDelete : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<int?> showScheduleDatePicker(
  BuildContext context,
  ExteraPalette palette,
  ExteraConfig config, {
  bool allowWhenOnline = false,
  String? fontFamily,
}) {
  return showExteraDialog<int>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ScheduleDatePickerDialog(
      palette: palette,
      config: config,
      allowWhenOnline: allowWhenOnline,
      fontFamily: fontFamily ?? ExteraTypography.fontFamily(config.fontMode),
    ),
  );
}

class _ScheduleDatePickerDialog extends StatefulWidget {
  const _ScheduleDatePickerDialog({
    required this.palette,
    required this.config,
    required this.allowWhenOnline,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final bool allowWhenOnline;
  final String? fontFamily;

  @override
  State<_ScheduleDatePickerDialog> createState() =>
      _ScheduleDatePickerDialogState();
}

class _ScheduleDatePickerDialogState extends State<_ScheduleDatePickerDialog> {
  static const List<String> _kWeekdays = <String>[
    'Mo',
    'Tu',
    'We',
    'Th',
    'Fr',
    'Sa',
    'Su',
  ];

  late DateTime _visibleMonth;
  late DateTime _selectedDate;
  late int _hour;
  late int _minute;

  @override
  void initState() {
    super.initState();
    final initial = DateTime.now().add(const Duration(hours: 1));
    _selectedDate = DateTime(initial.year, initial.month, initial.day);
    _visibleMonth = DateTime(initial.year, initial.month, 1);
    _hour = initial.hour;
    _minute = initial.minute;
  }

  DateTime _inOneHour() => DateTime.now().add(const Duration(hours: 1));

  DateTime _tonight21() {
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, 21, 0);
    if (!target.isAfter(now.add(const Duration(minutes: 1)))) {
      target = target.add(const Duration(days: 1));
    }
    return target;
  }

  DateTime _tomorrowMorning09() {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    return DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9, 0);
  }

  DateTime get _candidateDateTime => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _hour,
        _minute,
      );

  String? get _validationError {
    final now = DateTime.now();
    final candidate = _candidateDateTime;
    if (!candidate.isAfter(now.add(const Duration(seconds: 10)))) {
      return 'Choose a future date and time.';
    }
    if (candidate.isAfter(now.add(const Duration(days: 365)))) {
      return 'Schedule date must be within 1 year.';
    }
    return null;
  }

  void _stepMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta, 1);
    });
  }

  void _stepHour(int delta) {
    setState(() {
      _hour = (_hour + delta + 24) % 24;
    });
  }

  void _stepMinute(int delta) {
    setState(() {
      _minute = (_minute + delta + 60) % 60;
    });
  }

  void _selectDateTime(DateTime dt) {
    Navigator.of(context).pop(dt.millisecondsSinceEpoch ~/ 1000);
  }

  void _submitCustom() {
    if (_validationError != null) return;
    _selectDateTime(_candidateDateTime);
  }

  Widget _buildCalendarGrid(ExteraPalette p, String? fontFamily) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final maxDay = today.add(const Duration(days: 365));
    final firstOfMonth = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    final leadingEmpty = firstOfMonth.weekday - 1; // Mon=1 -> 0
    final daysInMonth =
        DateTime(_visibleMonth.year, _visibleMonth.month + 1, 0).day;
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;

    final canPrev = _visibleMonth.year > today.year ||
        (_visibleMonth.year == today.year && _visibleMonth.month > today.month);
    final canNext = _visibleMonth.year < maxDay.year ||
        (_visibleMonth.year == maxDay.year &&
            _visibleMonth.month < maxDay.month);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              _SmallIconTap(
                icon: 'back',
                enabled: canPrev,
                palette: p,
                onTap: () => _stepMonth(-1),
              ),
              Expanded(
                child: Text(
                  '${_kMonths[_visibleMonth.month - 1]} ${_visibleMonth.year}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.8,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              _SmallIconTap(
                icon: 'chevron_right',
                enabled: canNext,
                palette: p,
                onTap: () => _stepMonth(1),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              for (final w in _kWeekdays)
                Expanded(
                  child: Text(
                    w,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 11.0,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 2,
              crossAxisSpacing: 2,
              childAspectRatio: 1.18,
            ),
            itemCount: totalCells,
            itemBuilder: (context, idx) {
              final dayNum = idx - leadingEmpty + 1;
              if (dayNum < 1 || dayNum > daysInMonth) {
                return const SizedBox.shrink();
              }
              final date = DateTime(
                _visibleMonth.year,
                _visibleMonth.month,
                dayNum,
              );
              final disabled = date.isBefore(today) || date.isAfter(maxDay);
              final isSelected = date.year == _selectedDate.year &&
                  date.month == _selectedDate.month &&
                  date.day == _selectedDate.day;
              final isToday = date.year == today.year &&
                  date.month == today.month &&
                  date.day == today.day;

              return MouseRegion(
                cursor: disabled
                    ? MouseCursor.defer
                    : SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: disabled
                      ? null
                      : () => setState(() => _selectedDate = date),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 110),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected ? p.accent : Colors.transparent,
                      shape: BoxShape.circle,
                      border: (!isSelected && isToday)
                          ? Border.all(
                              color: p.accent.withValues(alpha: 0.7),
                              width: 1.2,
                            )
                          : null,
                    ),
                    child: Text(
                      '$dayNum',
                      style: TextStyle(
                        color: isSelected
                            ? p.onAccent
                            : (disabled ? p.textMuted.withValues(alpha: 0.45) : p.textPrimary),
                        fontSize: 12.2,
                        fontWeight: isSelected || isToday
                            ? FontWeight.w600
                            : FontWeight.w400,
                        fontFamily: fontFamily,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Container(
            height: 0.75,
            color: p.divider.withValues(alpha: p.isDark ? 0.4 : 0.75),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              _TimeStepperBox(
                label: _twoDigits(_hour),
                palette: p,
                fontFamily: fontFamily,
                onInc: () => _stepHour(1),
                onDec: () => _stepHour(-1),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  ':',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              _TimeStepperBox(
                label: _twoDigits(_minute),
                palette: p,
                fontFamily: fontFamily,
                onInc: () => _stepMinute(5),
                onDec: () => _stepMinute(-5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: <Widget>[
              for (final m in const <int>[0, 15, 30, 45])
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _minute = m),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _minute == m ? p.accentSoft : p.hoverRow,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        ':${_twoDigits(m)}',
                        style: TextStyle(
                          color: _minute == m ? p.accent : p.textSecondary,
                          fontSize: 11.4,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final fontFamily = widget.fontFamily;
    final cardRadius = cfg.sectionRadius.clamp(14.0, 22.0);
    final validationError = _validationError;

    final in1h = _inOneHour();
    final tonight = _tonight21();
    final tomorrow9 = _tomorrowMorning09();

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Schedule Message',
      fontFamily: fontFamily,
      width: 420,
      maxHeight: 680,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraSectionHeader(
              title: 'Quick Presets',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 6),
            ),
            ExteraSectionCard(
              palette: p,
              radius: cardRadius,
              dividerIndent: 54.0,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'history',
                  iconColor: p.accent,
                  title: 'Send in 1 hour',
                  subtitle: _formatScheduleDateTime(
                    in1h.millisecondsSinceEpoch ~/ 1000,
                  ),
                  trailing: SolarIcon(
                    'chevron_right',
                    size: 16,
                    color: p.textSecondary,
                  ),
                  onTap: () => _selectDateTime(in1h),
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'history',
                  iconColor: p.accent,
                  title: 'Send tonight (21:00)',
                  subtitle: _formatScheduleDateTime(
                    tonight.millisecondsSinceEpoch ~/ 1000,
                  ),
                  trailing: SolarIcon(
                    'chevron_right',
                    size: 16,
                    color: p.textSecondary,
                  ),
                  onTap: () => _selectDateTime(tonight),
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'history',
                  iconColor: p.accent,
                  title: 'Tomorrow morning (09:00)',
                  subtitle: _formatScheduleDateTime(
                    tomorrow9.millisecondsSinceEpoch ~/ 1000,
                  ),
                  trailing: SolarIcon(
                    'chevron_right',
                    size: 16,
                    color: p.textSecondary,
                  ),
                  onTap: () => _selectDateTime(tomorrow9),
                ),
                if (widget.allowWhenOnline)
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'send',
                    iconColor: p.accent,
                    title: 'Send when online',
                    subtitle: 'Deliver as soon as the recipient is online',
                    trailing: SolarIcon(
                      'chevron_right',
                      size: 16,
                      color: p.textSecondary,
                    ),
                    onTap: () =>
                        Navigator.of(context).pop(_kScheduleWhenOnlineSentinel),
                  ),
              ],
            ),
            ExteraSectionHeader(
              title: 'Pick Date & Time',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 6),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: _buildCalendarGrid(p, fontFamily),
            ),
            if (validationError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 7, 22, 0),
                child: Text(
                  validationError,
                  style: TextStyle(
                    color: p.danger,
                    fontSize: 12.2,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: fontFamily,
                      label: 'Cancel',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: fontFamily,
                      label: 'Schedule',
                      onTap: validationError == null ? _submitCustom : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallIconTap extends StatelessWidget {
  const _SmallIconTap({
    required this.icon,
    required this.enabled,
    required this.palette,
    required this.onTap,
  });

  final String icon;
  final bool enabled;
  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: enabled ? palette.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: SolarIcon(
            icon,
            size: 15,
            color: enabled
                ? palette.textPrimary
                : palette.textMuted.withValues(alpha: 0.35),
          ),
        ),
      ),
    );
  }
}

class _TimeStepperBox extends StatelessWidget {
  const _TimeStepperBox({
    required this.label,
    required this.palette,
    required this.onInc,
    required this.onDec,
    this.fontFamily,
  });

  final String label;
  final ExteraPalette palette;
  final VoidCallback onInc;
  final VoidCallback onDec;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: p.hoverRow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDec,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: SolarIcon('arrow_down', size: 13, color: p.textSecondary),
            ),
          ),
          SizedBox(
            width: 30,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                fontFamily: fontFamily,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onInc,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Transform.rotate(
                angle: 3.14159265,
                child: SolarIcon('arrow_down', size: 13, color: p.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
