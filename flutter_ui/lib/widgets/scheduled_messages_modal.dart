import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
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
  @override
  void initState() {
    super.initState();
    widget.store.loadScheduled(widget.peerId);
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final items = widget.store.scheduledFor(widget.peerId);
        final dividerColor = p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72);
        final cardRadius = cfg.sectionRadius.clamp(14.0, 22.0);

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Scheduled Messages',
          fontFamily: fontFamily,
          width: 460,
          maxHeight: 580,
          child: items.isEmpty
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
    required this.onDelete,
    this.fontFamily,
  });

  final ScheduledMessageItem item;
  final ExteraPalette palette;
  final VoidCallback onSendNow;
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
            Row(
              children: <Widget>[
                ExteraTonalButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Send Now',
                  icon: 'send',
                  height: 32,
                  radius: 10,
                  expanded: false,
                  onTap: item.remoteMsgId > 0 ? widget.onSendNow : null,
                ),
                const SizedBox(width: 8),
                ExteraDangerButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Delete',
                  icon: 'delete',
                  height: 32,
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
  late final TextEditingController _dateCtrl;
  late final TextEditingController _timeCtrl;

  DateTime? _parsedDateTime;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final initial = DateTime.now().add(const Duration(hours: 1));
    _dateCtrl = TextEditingController(
      text: '${initial.year}-${_twoDigits(initial.month)}-${_twoDigits(initial.day)}',
    )..addListener(_validate);
    _timeCtrl = TextEditingController(
      text: '${_twoDigits(initial.hour)}:${_twoDigits(initial.minute)}',
    )..addListener(_validate);
    _validate(notify: false);
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    _timeCtrl.dispose();
    super.dispose();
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

  void _validate({bool notify = true}) {
    final dateStr = _dateCtrl.text.trim();
    final timeStr = _timeCtrl.text.trim();

    final dateMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(dateStr);
    final timeMatch = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(timeStr);

    DateTime? parsed;
    String? error;

    if (dateMatch == null || timeMatch == null) {
      error = 'Use YYYY-MM-DD and HH:MM format.';
    } else {
      final year = int.parse(dateMatch.group(1)!);
      final month = int.parse(dateMatch.group(2)!);
      final day = int.parse(dateMatch.group(3)!);
      final hour = int.parse(timeMatch.group(1)!);
      final minute = int.parse(timeMatch.group(2)!);

      if (month < 1 || month > 12 || day < 1 || day > 31) {
        error = 'Invalid calendar date.';
      } else if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
        error = 'Invalid time (00:00 - 23:59).';
      } else {
        final candidate = DateTime(year, month, day, hour, minute);
        if (candidate.year != year ||
            candidate.month != month ||
            candidate.day != day) {
          error = 'Invalid calendar date.';
        } else {
          final now = DateTime.now();
          if (!candidate.isAfter(now.add(const Duration(seconds: 10)))) {
            error = 'Choose a future date and time.';
          } else if (candidate.isAfter(now.add(const Duration(days: 365)))) {
            error = 'Schedule date must be within 1 year.';
          } else {
            parsed = candidate;
          }
        }
      }
    }

    if (notify && mounted) {
      setState(() {
        _parsedDateTime = parsed;
        _validationError = error;
      });
    } else {
      _parsedDateTime = parsed;
      _validationError = error;
    }
  }

  void _selectDateTime(DateTime dt) {
    Navigator.of(context).pop(dt.millisecondsSinceEpoch ~/ 1000);
  }

  void _submitCustom() {
    _validate();
    final dt = _parsedDateTime;
    if (dt == null) return;
    _selectDateTime(dt);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final fontFamily = widget.fontFamily;
    final cardRadius = cfg.sectionRadius.clamp(14.0, 22.0);

    final in1h = _inOneHour();
    final tonight = _tonight21();
    final tomorrow9 = _tomorrowMorning09();

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Schedule Message',
      fontFamily: fontFamily,
      width: 410,
      maxHeight: 580,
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
              title: 'Custom Date & Time',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 6),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    flex: 6,
                    child: ExteraTextField(
                      controller: _dateCtrl,
                      palette: p,
                      fontFamily: fontFamily,
                      labelText: 'Date',
                      hintText: 'YYYY-MM-DD',
                      keyboardType: TextInputType.datetime,
                      onSubmitted: (_) => _submitCustom(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: ExteraTextField(
                      controller: _timeCtrl,
                      palette: p,
                      fontFamily: fontFamily,
                      labelText: 'Time',
                      hintText: 'HH:MM',
                      keyboardType: TextInputType.datetime,
                      onSubmitted: (_) => _submitCustom(),
                    ),
                  ),
                ],
              ),
            ),
            if (_validationError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 7, 22, 0),
                child: Text(
                  _validationError!,
                  style: TextStyle(
                    color: p.danger,
                    fontSize: 12.2,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            const SizedBox(height: 16),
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
                      onTap: _parsedDateTime != null ? _submitCustom : null,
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
