import 'dart:async';

import 'package:flutter/material.dart';

import '../../bridge/native_bridge.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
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
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  static int _ringtonePickSeq = 920000;
  StreamSubscription<BridgeJsonEvent>? _ringtonePickSub;

  @override
  void initState() {
    super.initState();
    widget.store.loadNotifications();
    widget.store.loadSavedRingtones();
  }

  @override
  void dispose() {
    _ringtonePickSub?.cancel();
    super.dispose();
  }

  void _pickAndUploadRingtone() {
    _ringtonePickSub?.cancel();
    final reqId = ++_ringtonePickSeq;
    _ringtonePickSub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'file_picked') {
        return;
      }
      final payloadReqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
      if (payloadReqId != reqId) {
        return;
      }
      _ringtonePickSub?.cancel();
      _ringtonePickSub = null;
      final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
      final paths = rawPaths.whereType<String>().toList(growable: false);
      if (paths.isNotEmpty) {
        widget.store.uploadRingtone(paths.first);
      }
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: false);
  }

  String _formatRingtoneMeta(SavedRingtoneItem item) {
    final parts = <String>[];
    if (item.durationMs > 0) {
      final secs = (item.durationMs / 1000.0).toStringAsFixed(1);
      parts.add('${secs}s');
    }
    if (item.size > 0) {
      final kb = (item.size / 1024).round();
      parts.add(kb >= 1024 ? '${(kb / 1024).toStringAsFixed(1)} MB' : '$kb KB');
    }
    if (item.mimeType.isNotEmpty) {
      parts.add(item.mimeType);
    }
    return parts.isNotEmpty ? parts.join(' • ') : 'Audio ringtone';
  }

  String _scopeSubtitle(NotifyScopeState s) {
    final prefix = s.enabled ? 'On' : 'Off';
    if (s.exceptionsCount > 0) {
      final noun = s.exceptionsCount == 1 ? 'exception' : 'exceptions';
      return '$prefix, ${s.exceptionsCount} $noun';
    }
    return '$prefix, Tap to view exceptions';
  }

  Widget _scopeRow({
    required BuildContext context,
    required String icon,
    required String title,
    required String scope,
    required NotifyScopeState state,
  }) {
    return ExteraSettingsRow(
      palette: widget.palette,
      fontFamily: widget.fontFamily,
      icon: icon,
      title: title,
      subtitle: _scopeSubtitle(state),
      splitSwitch: true,
      switchValue: state.enabled,
      md3Controls: widget.config.md3Controls,
      transitionMode: widget.config.transitionMode,
      onTap: () => _showExceptionsDialog(context, scope: scope, title: title),
      onSwitchChanged: (v) => widget.store.setDefaultNotifyEnabled(scope, v),
    );
  }

  Widget _coreSwitchRow({
    required String title,
    required String settingKey,
    required bool value,
  }) {
    return ExteraSettingsRow(
      palette: widget.palette,
      fontFamily: widget.fontFamily,
      title: title,
      switchValue: value,
      md3Controls: widget.config.md3Controls,
      transitionMode: widget.config.transitionMode,
      onSwitchChanged: (v) => widget.store.setCoreBool(settingKey, v),
    );
  }

  Future<void> _showExceptionsDialog(
    BuildContext context, {
    required String scope,
    required String title,
  }) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;

    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogCtx) => ExteraDialogShell(
        palette: p,
        config: cfg,
        fontFamily: ff,
        title: '$title Exceptions',
        width: 440,
        maxHeight: 540,
        child: AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            final scopeState = widget.store.notificationsState.scopeFor(scope);
            final exceptions = scopeState.exceptions;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Flexible(
                  child: exceptions.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 34,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: p.accent.withValues(alpha: 0.13),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Center(
                                  child: SolarIcon(
                                    'notifications',
                                    size: 26,
                                    color: p.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No exceptions',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Chats with custom mute overrides appear here.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.8,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          children: <Widget>[
                            ExteraSectionCard(
                              palette: p,
                              radius: cfg.sectionRadius,
                              dividerIndent: 16.0,
                              children: exceptions.map((ex) {
                                final pillColor =
                                    ex.muted ? p.danger : p.accent;
                                return ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: ff,
                                  title: ex.title.isEmpty
                                      ? 'Peer ${ex.peerId}'
                                      : ex.title,
                                  minHeight: 46.0,
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: pillColor.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      ex.muted ? 'Muted' : 'Unmuted',
                                      style: TextStyle(
                                        color: pillColor,
                                        fontSize: 11.8,
                                        fontWeight: FontWeight.w500,
                                        fontFamily: ff,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(growable: false),
                            ),
                          ],
                        ),
                ),
                if (scopeState.exceptionsCount > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                    child: ExteraDangerButton(
                      palette: p,
                      fontFamily: ff,
                      icon: 'delete',
                      label: 'Clear All Exceptions',
                      onTap: () {
                        widget.store.clearNotifyExceptions(scope);
                        widget.store.showToast('Cleared $title exceptions');
                        Navigator.of(dialogCtx).pop();
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmResetAll(BuildContext context) async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Reset All Notifications',
      message:
          'Restore default notification settings for all private chats, groups, channels, and clear all custom exceptions?',
      confirmLabel: 'Reset',
      destructive: true,
    );
    if (!confirmed) {
      return;
    }
    widget.store.resetAllNotifications();
    widget.store.showToast('Notification settings reset');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final notify = widget.store.notificationsState;
    final core = widget.store.coreSettings;
    final radius = cfg.sectionRadius;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.notifications),
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Notifications for chats',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58.0,
          children: <Widget>[
            _scopeRow(
              context: context,
              icon: 'profile',
              title: 'Private Chats',
              scope: 'user',
              state: notify.user,
            ),
            _scopeRow(
              context: context,
              icon: 'group',
              title: 'Groups',
              scope: 'group',
              state: notify.group,
            ),
            _scopeRow(
              context: context,
              icon: 'channel',
              title: 'Channels',
              scope: 'broadcast',
              state: notify.broadcast,
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Badge Counter',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16.0,
          children: <Widget>[
            _coreSwitchRow(
              title: 'Include Muted Chats',
              settingKey: 'includeMutedCounter',
              value: core.includeMutedCounter,
            ),
            _coreSwitchRow(
              title: 'Include Muted in Folders',
              settingKey: 'includeMutedCounterFolders',
              value: core.includeMutedCounterFolders,
            ),
            _coreSwitchRow(
              title: 'Count Unread Messages',
              settingKey: 'countUnreadMessages',
              value: core.countUnreadMessages,
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Desktop and Sound',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16.0,
          children: <Widget>[
            _coreSwitchRow(
              title: 'Desktop Notifications',
              settingKey: 'desktopNotify',
              value: core.desktopNotify,
            ),
            _coreSwitchRow(
              title: 'Notify from all accounts',
              settingKey: 'notifyFromAll',
              value: core.notifyFromAll,
            ),
            _coreSwitchRow(
              title: 'Play Sound',
              settingKey: 'soundNotify',
              value: core.soundNotify,
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: ff,
              title: 'Notification Volume',
              valueLabel: '${core.notificationsVolume}%',
              value: core.notificationsVolume.clamp(0, 100).toDouble(),
              min: 0,
              max: 100,
              divisions: 20,
              md3Controls: cfg.newSliderStyle,
              onChanged: (v) =>
                  widget.store.setCoreInt('notificationsVolume', v.round()),
            ),
            _coreSwitchRow(
              title: 'Flash Window',
              settingKey: 'flashBounceNotify',
              value: core.flashBounceNotify,
            ),
            _coreSwitchRow(
              title: 'Native OS Notifications',
              settingKey: 'nativeNotifications',
              value: core.nativeNotifications,
            ),
            _coreSwitchRow(
              title: 'Pinned Messages',
              settingKey: 'notifyAboutPinned',
              value: core.notifyAboutPinned,
            ),
            ExteraSettingsPickerRow<int>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Notification Preview',
              value: core.notifyView.clamp(0, 2),
              options: const <ExteraPickerOption<int>>[
                ExteraPickerOption<int>(value: 0, label: 'Name & Text'),
                ExteraPickerOption<int>(value: 1, label: 'Name Only'),
                ExteraPickerOption<int>(value: 2, label: 'Hidden'),
              ],
              onChanged: (v) => widget.store.setCoreInt('notifyView', v),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Saved Ringtones',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58.0,
          children: <Widget>[
            if (widget.store.savedRingtones.isEmpty)
              ExteraSettingsRow(
                palette: p,
                fontFamily: ff,
                icon: 'settings_sounds',
                title: 'No saved ringtones',
                subtitle: 'Upload an audio file to use across notifications',
              )
            else
              for (final item in widget.store.savedRingtones)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'settings_sounds',
                  iconColor: p.accent,
                  title: item.title.isNotEmpty
                      ? item.title
                      : 'Ringtone #${item.docId}',
                  subtitle: _formatRingtoneMeta(item),
                  trailing: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.store.removeSavedRingtone(item.docId),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: SolarIcon(
                          'delete',
                          size: 18,
                          color: p.danger,
                        ),
                      ),
                    ),
                  ),
                ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'add',
              iconColor: p.accent,
              title: 'Upload Ringtone',
              titleColor: p.accent,
              subtitle: 'Choose an audio file (MP3, OGG, M4A)',
              onTap: _pickAndUploadRingtone,
            ),
          ],
        ),
        const SizedBox(height: 6),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58.0,
          children: <Widget>[
            ExteraDestructiveRow(
              palette: p,
              fontFamily: ff,
              icon: 'delete',
              title: 'Reset All Notifications',
              onTap: () => _confirmResetAll(context),
            ),
          ],
        ),
      ],
    );
  }
}
