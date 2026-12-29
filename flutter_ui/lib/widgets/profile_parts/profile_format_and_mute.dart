part of '../profile_modal.dart';

String formatTonCompact(int nano) => _PeerProfileModalState._formatTon(nano);

String formatChannelPostDate(int unixSec) {
  if (unixSec <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
  final now = DateTime.now();
  if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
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
  final m = months[(dt.month - 1).clamp(0, 11)];
  if (dt.year == now.year) {
    return '$m ${dt.day}';
  }
  return '$m ${dt.day}, ${dt.year}';
}

String formatPeerBirthday(PeerInfo? info, {String fallback = ''}) {
  if (info != null && info.birthdayDay != 0 && info.birthdayMonth != 0) {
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
    final monthName = (info.birthdayMonth >= 1 && info.birthdayMonth <= 12)
        ? months[info.birthdayMonth - 1]
        : '${info.birthdayMonth}';
    if (info.birthdayYear > 0) {
      final now = DateTime.now();
      var age = now.year - info.birthdayYear;
      if (now.month < info.birthdayMonth ||
          (now.month == info.birthdayMonth && now.day < info.birthdayDay)) {
        age--;
      }
      final base = '$monthName ${info.birthdayDay}, ${info.birthdayYear}';
      if (age > 0 && age < 150) {
        return '$base ($age ${age == 1 ? 'year' : 'years'} old)';
      }
      return base;
    }
    return '$monthName ${info.birthdayDay}';
  }
  final existing = info?.birthday.trim() ?? '';
  if (existing.isNotEmpty) {
    return existing;
  }
  return fallback.trim();
}

String formatPeerMuteStatus({
  required bool isMuted,
  int muteUntil = 0,
  bool silentPosts = false,
}) {
  final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final remaining = muteUntil - nowSec;
  final muted = isMuted || remaining > 0;
  if (!muted) {
    return silentPosts ? 'Enabled · Silent posts' : 'Enabled';
  }
  if (muteUntil >= 2147483000 || remaining > 365 * 86400) {
    return silentPosts ? 'Muted forever · No sound' : 'Muted forever';
  }
  if (remaining > 0) {
    final days = remaining ~/ 86400;
    final hours = (remaining % 86400) ~/ 3600;
    final mins = math.max(1, (remaining % 3600) ~/ 60);
    final String left;
    if (days > 0) {
      left = hours > 0 ? '${days}d ${hours}h left' : '${days}d left';
    } else if (hours > 0) {
      left = mins > 0 ? '${hours}h ${mins}m left' : '${hours}h left';
    } else {
      left = '${mins}m left';
    }
    return silentPosts ? 'Muted · $left · No sound' : 'Muted · $left';
  }
  return silentPosts ? 'Muted · No sound' : 'Muted';
}

String formatPeerMutePillLabel({
  required bool isMuted,
  int muteUntil = 0,
}) {
  final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final remaining = muteUntil - nowSec;
  final muted = isMuted || remaining > 0;
  if (!muted) {
    return 'Mute';
  }
  if (remaining > 0 && remaining <= 365 * 86400) {
    final days = remaining ~/ 86400;
    final hours = (remaining % 86400) ~/ 3600;
    final mins = math.max(1, (remaining % 3600) ~/ 60);
    final compact = days > 0 ? '${days}d' : (hours > 0 ? '${hours}h' : '${mins}m');
    return 'Muted $compact';
  }
  return 'Unmute';
}

Color resolvePeerBackdropTint(
  ChatStore store,
  PeerInfo? info,
  int fallbackColorIndex,
  ExteraPalette palette,
) {
  int? pickEntryRgb(List<PeerColorEntry> entries, int idx) {
    if (idx < 0) {
      return null;
    }
    for (final e in entries) {
      if (e.index == idx) {
        final list = palette.isDark && e.darkColors.isNotEmpty
            ? e.darkColors
            : (e.colors.isNotEmpty
                ? e.colors
                : (e.bgColors.isNotEmpty ? e.bgColors : e.palette));
        if (list.isNotEmpty) {
          return list.first;
        }
      }
    }
    return null;
  }

  final pal = store.peerColorsPalette;
  if (info != null && info.profileColorIndex >= 0) {
    final rgb = pickEntryRgb(pal.profileColors, info.profileColorIndex);
    if (rgb != null && rgb != 0) {
      return rgb <= 0xFFFFFF ? Color(0xFF000000 | rgb) : Color(rgb);
    }
    return ExteraTokens.peerColor(info.profileColorIndex);
  }
  if (info != null && info.accentColorIndex >= 0) {
    final rgb = pickEntryRgb(pal.colors, info.accentColorIndex);
    if (rgb != null && rgb != 0) {
      return rgb <= 0xFFFFFF ? Color(0xFF000000 | rgb) : Color(rgb);
    }
    return ExteraTokens.peerColor(info.accentColorIndex);
  }
  return ExteraTokens.peerColor(fallbackColorIndex);
}

Future<void> showPeerMuteDurationDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String peerTitle,
  required bool isMuted,
  int muteUntil = 0,
  bool silentPosts = false,
  int soundId = 0,
}) {
  if (peerId == 0) {
    return Future<void>.value();
  }
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => _PeerMuteDurationDialog(
      store: store,
      peerId: peerId,
      peerTitle: peerTitle,
      isMuted: isMuted,
      muteUntil: muteUntil,
      silentPosts: silentPosts,
      soundId: soundId,
    ),
  );
}

class _PeerMuteDurationDialog extends StatelessWidget {
  const _PeerMuteDurationDialog({
    required this.store,
    required this.peerId,
    required this.peerTitle,
    required this.isMuted,
    required this.muteUntil,
    required this.silentPosts,
    required this.soundId,
  });

  final ChatStore store;
  final int peerId;
  final String peerTitle;
  final bool isMuted;
  final int muteUntil;
  final bool silentPosts;
  final int soundId;

  void _sendMute(
    BuildContext context, {
    required String mode,
    int seconds = 0,
    bool? silent,
    required String toast,
  }) {
    store.bridge.peerNotifyAction(<String, dynamic>{
      'action': 'set_mute',
      'peerId': formatUint64Id(peerId),
      'mode': mode,
      if (seconds > 0) 'seconds': seconds,
      if (silent != null) 'silent': silent,
    });
    Navigator.of(context).pop();
    store.showToast(toast);
  }

  @override
  Widget build(BuildContext context) {
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final effectivelyMuted = isMuted || muteUntil > nowSec;
    final statusLabel = formatPeerMuteStatus(
      isMuted: isMuted,
      muteUntil: muteUntil,
      silentPosts: silentPosts,
    );

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Notifications',
      width: 390,
      fontFamily: ff,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
              child: Text(
                peerTitle.trim().isNotEmpty
                    ? '${peerTitle.trim()} · $statusLabel'
                    : statusLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.6,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            if (effectivelyMuted) ...<Widget>[
              ExteraSectionCard(
                palette: p,
                margin: const EdgeInsets.only(bottom: 10),
                radius: cfg.sectionRadius,
                children: <Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'unmute',
                    iconColor: p.accent,
                    title: 'Unmute',
                    titleColor: p.accent,
                    subtitle: 'Restore sound & notification alerts',
                    onTap: () => _sendMute(
                      context,
                      mode: 'unmute',
                      silent: false,
                      toast: 'Notifications enabled',
                    ),
                  ),
                ],
              ),
            ],
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: cfg.sectionRadius,
              dividerIndent: 54,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'history',
                  title: 'Mute for 1 hour',
                  onTap: () => _sendMute(
                    context,
                    mode: 'duration',
                    seconds: 3600,
                    toast: 'Muted for 1 hour',
                  ),
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'history',
                  title: 'Mute for 8 hours',
                  onTap: () => _sendMute(
                    context,
                    mode: 'duration',
                    seconds: 28800,
                    toast: 'Muted for 8 hours',
                  ),
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'history',
                  title: 'Mute for 2 days',
                  onTap: () => _sendMute(
                    context,
                    mode: 'duration',
                    seconds: 172800,
                    toast: 'Muted for 2 days',
                  ),
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'mute',
                  title: 'Mute forever',
                  onTap: () => _sendMute(
                    context,
                    mode: 'forever',
                    toast: 'Muted forever',
                  ),
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'settings_sounds',
                  title: 'Mute without sound',
                  subtitle: 'Deliver messages silently without alert tones',
                  trailing: (silentPosts && effectivelyMuted)
                      ? SolarIcon('check', size: 17, color: p.accent)
                      : null,
                  onTap: () => _sendMute(
                    context,
                    mode: 'forever',
                    silent: true,
                    toast: 'Muted without sound',
                  ),
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'notifications',
                  title: 'Custom Sound...',
                  subtitle: soundId != 0
                      ? 'Custom ringtone active'
                      : 'Default notification tone',
                  showChevron: true,
                  onTap: () async {
                    Navigator.of(context).pop();
                    await showExteraDialog<void>(
                      context: context,
                      barrierColor: Colors.black54,
                      builder: (_) => _PeerCustomSoundDialog(
                        store: store,
                        peerId: peerId,
                        currentSoundId: soundId,
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PeerCustomSoundDialog extends StatefulWidget {
  const _PeerCustomSoundDialog({
    required this.store,
    required this.peerId,
    required this.currentSoundId,
  });

  final ChatStore store;
  final int peerId;
  final int currentSoundId;

  @override
  State<_PeerCustomSoundDialog> createState() => _PeerCustomSoundDialogState();
}

class _PeerCustomSoundDialogState extends State<_PeerCustomSoundDialog> {
  @override
  void initState() {
    super.initState();
    widget.store.loadSavedRingtones();
  }

  String _formatRingtoneMeta(SavedRingtoneItem item) {
    final parts = <String>[];
    if (item.durationMs > 0) {
      final secs = math.max(1, (item.durationMs / 1000).round());
      parts.add('${secs}s');
    }
    if (item.size > 0) {
      final kb = (item.size / 1024).toStringAsFixed(1);
      parts.add('$kb KB');
    }
    return parts.join(' · ');
  }

  void _selectSound({
    required String soundType,
    int ringtoneId = 0,
    required String toast,
  }) {
    widget.store.bridge.peerNotifyAction(<String, dynamic>{
      'action': 'set_sound',
      'peerId': formatUint64Id(widget.peerId),
      'soundType': soundType,
      if (soundType == 'ringtone' && ringtoneId != 0)
        'ringtoneId': formatUint64Id(ringtoneId),
    });
    Navigator.of(context).pop();
    widget.store.showToast(toast);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final ff = ExteraTypography.fontFamily(cfg.fontMode);
        final ringtones = widget.store.savedRingtones;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Notification Sound',
          width: 390,
          fontFamily: ff,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cfg.sectionRadius,
                  dividerIndent: 54,
                  children: <Widget>[
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: ff,
                      icon: 'notifications',
                      title: 'Default',
                      subtitle: 'Use global notification sound',
                      trailing: widget.currentSoundId == 0
                          ? SolarIcon('check', size: 17, color: p.accent)
                          : null,
                      onTap: () => _selectSound(
                        soundType: 'default',
                        toast: 'Default notification sound set',
                      ),
                    ),
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: ff,
                      icon: 'mute',
                      title: 'None',
                      subtitle: 'No notification sound for this chat',
                      onTap: () => _selectSound(
                        soundType: 'none',
                        toast: 'Notification sound disabled',
                      ),
                    ),
                  ],
                ),
                if (ringtones.isNotEmpty) ...<Widget>[
                  ExteraSectionHeader(
                    title: 'Saved Sounds',
                    palette: p,
                    fontFamily: ff,
                  ),
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: cfg.sectionRadius,
                    dividerIndent: 54,
                    children: ringtones.map((item) {
                      final title = item.title.trim().isNotEmpty
                          ? item.title.trim()
                          : 'Sound #${item.docId}';
                      final meta = _formatRingtoneMeta(item);
                      final selected = item.docId == widget.currentSoundId;
                      return ExteraSettingsRow(
                        palette: p,
                        fontFamily: ff,
                        icon: 'settings_sounds',
                        title: title,
                        subtitle: meta.isNotEmpty ? meta : null,
                        trailing: selected
                            ? SolarIcon('check', size: 17, color: p.accent)
                            : null,
                        onTap: () => _selectSound(
                          soundType: 'ringtone',
                          ringtoneId: item.docId,
                          toast: 'Sound set to $title',
                        ),
                      );
                    }).toList(growable: false),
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

String formatPhoneNumber(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return '';
  }
  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) {
    return trimmed;
  }
  if (digits.length == 11 && digits.startsWith('7')) {
    return '+7 (${digits.substring(1, 4)}) ${digits.substring(4, 7)}-${digits.substring(7, 9)}-${digits.substring(9, 11)}';
  }
  if (digits.length == 11 && digits.startsWith('1')) {
    return '+1 (${digits.substring(1, 4)}) ${digits.substring(4, 7)}-${digits.substring(7, 11)}';
  }
  if (digits.length == 12 && digits.startsWith('380')) {
    return '+380 ${digits.substring(3, 5)} ${digits.substring(5, 8)}-${digits.substring(8, 10)}-${digits.substring(10, 12)}';
  }
  if (digits.length == 12 && digits.startsWith('44')) {
    return '+44 ${digits.substring(2, 6)} ${digits.substring(6, 12)}';
  }
  if (digits.length >= 10 && digits.length <= 15) {
    final ccLen = digits.length >= 12 ? 2 : (digits.length == 10 ? 0 : 1);
    if (ccLen > 0) {
      final cc = digits.substring(0, ccLen);
      final rest = digits.substring(ccLen);
      if (rest.length == 10) {
        return '+$cc (${rest.substring(0, 3)}) ${rest.substring(3, 6)}-${rest.substring(6)}';
      }
      if (rest.length >= 7) {
        return '+$cc ${rest.substring(0, 3)} ${rest.substring(3, 6)}-${rest.substring(6)}';
      }
    }
  }
  return trimmed.startsWith('+') ? trimmed : '+$digits';
}
