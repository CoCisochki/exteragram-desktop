import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../peer_avatar.dart';
import '../solar_icon.dart';
import 'privacy_rules_page.dart';
import 'settings_routes.dart';

class PrivacyPage extends StatefulWidget {
  const PrivacyPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onNavigate,
    this.onOpenPrivacyRule,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ValueChanged<SettingsPageId> onNavigate;
  final ValueChanged<String>? onOpenPrivacyRule;

  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> {
  static const List<String> _privacyRuleKeys = <String>[
    'phone_number',
    'last_seen',
    'profile_photo',
    'forwards',
    'calls',
    'calls_p2p',
    'invites',
    'voices',
    'about',
    'birthday',
    'added_by_phone',
  ];

  @override
  void initState() {
    super.initState();
    widget.store.loadPrivacy();
    widget.store.loadPrivacyRules();
    widget.store.loadCloudPassword();
    widget.store.loadPasscodeState();
  }

  String _ttlLabel(int sec) {
    if (sec <= 0) {
      return 'Off';
    }
    if (sec <= 86400) {
      return '1 Day';
    }
    if (sec <= 604800) {
      return '1 Week';
    }
    if (sec <= 2678400) {
      return '1 Month';
    }
    return '1 Year';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final sessionsCount = widget.store.sessions.length;
    final blockedCount = widget.store.blockedTotal;
    final ttlSec = widget.store.privacyTtl.historyTtlSec;
    final hasTwoStep = widget.store.cloudPassword.hasPassword;
    final hasPasscode = widget.store.passcodeState.hasPasscode;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Security',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'two_step',
              title: 'Two-Step Verification',
              trailingText: hasTwoStep ? 'On' : 'Off',
              onTap: () =>
                  widget.onNavigate(SettingsPageId.twoStepVerification),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'autodelete',
              title: 'Auto-Delete Messages',
              trailingText: _ttlLabel(ttlSec),
              onTap: () => widget.onNavigate(SettingsPageId.autoDeleteTtl),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'privacy',
              title: 'Passcode Lock',
              trailingText: hasPasscode ? 'On' : 'Off',
              onTap: () => widget.onNavigate(SettingsPageId.passcodeLock),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'block',
              title: 'Blocked Users',
              trailingText: blockedCount > 0 ? '$blockedCount' : 'None',
              onTap: () => widget.onNavigate(SettingsPageId.blockedUsers),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'settings_devices',
              title: 'Devices',
              trailingText: sessionsCount > 0 ? '$sessionsCount' : null,
              trailing: sessionsCount > 0
                  ? null
                  : SolarIcon('chevron_right',
                      size: 17, color: p.textSecondary),
              onTap: () => widget.onNavigate(SettingsPageId.sessions),
            ),
          ],
        ),
        ExteraSectionCaption(
          text:
              'Review the list of devices where you are logged in to your Telegram account.',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionHeader(
          title: 'Privacy',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: <Widget>[
            for (final key in _privacyRuleKeys)
              ExteraSettingsRow(
                palette: p,
                fontFamily: widget.fontFamily,
                title: privacyRuleTitle(key),
                trailingText: widget.store.privacyRuleFor(key).summaryLabel,
                onTap: () => widget.onOpenPrivacyRule?.call(key),
              ),
          ],
        ),
        ExteraSectionHeader(
          title: 'New Chats from Unknown Users',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'archive',
              title: 'Archive and Mute New Non-Contacts',
              switchValue: widget.store.archiveAndMute,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: widget.store.setArchiveAndMute,
            ),
          ],
        ),
        ExteraSectionCaption(
          text:
              'Automatically archive and mute incoming chats from people not in your contacts.',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        const SizedBox(height: 8),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'eye_off',
              title: 'Hide Phone Number',
              subtitle: 'Mask your number in settings and navigation drawer',
              switchValue: cfg.hidePhoneNumber,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(hidePhoneNumber: v),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class BlockedUsersPage extends StatefulWidget {
  const BlockedUsersPage({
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
  State<BlockedUsersPage> createState() => _BlockedUsersPageState();
}

class _BlockedUsersPageState extends State<BlockedUsersPage> {
  @override
  void initState() {
    super.initState();
    widget.store.loadPrivacy();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final peers = widget.store.blockedPeers;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: widget.store.blockedTotal == 0
              ? 'Blocked Users'
              : 'Blocked Users (${widget.store.blockedTotal})',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 68,
          children: peers.isEmpty
              ? <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Row(
                      children: <Widget>[
                        SolarIcon('block', size: 20, color: p.textSecondary),
                        const SizedBox(width: 12),
                        Text(
                          'No blocked users.',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.8,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ]
              : peers.map((b) {
                  return ExteraSettingsRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    leading: PeerAvatar(
                      size: 38,
                      colorIndex: b.colorIndex,
                      initials: b.initials,
                      store: widget.store,
                      peerId: b.peerId,
                      hasAvatar: b.hasAvatar,
                      avatarCorners: cfg.avatarCorners,
                    ),
                    title: b.title.isNotEmpty ? b.title : 'User ${b.peerId}',
                    subtitle: b.username.isNotEmpty ? '@${b.username}' : null,
                    trailing: ExteraTonalButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: 'Unblock',
                      height: 32,
                      radius: 10,
                      expanded: false,
                      onTap: () {
                        widget.store.setPeerBlocked(b.peerId, false);
                        widget.store.showToast('Unblocked ${b.title}');
                      },
                    ),
                  );
                }).toList(growable: false),
        ),
        ExteraSectionCaption(
          text:
              'Blocked users cannot send you messages or add you to groups and channels.',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
      ],
    );
  }
}

class AutoDeleteTtlPage extends StatefulWidget {
  const AutoDeleteTtlPage({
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
  State<AutoDeleteTtlPage> createState() => _AutoDeleteTtlPageState();
}

class _AutoDeleteTtlPageState extends State<AutoDeleteTtlPage> {
  static const List<({int sec, String label})> _historyOptions =
      <({int sec, String label})>[
    (sec: 0, label: 'Off'),
    (sec: 86400, label: '1 Day'),
    (sec: 604800, label: '1 Week'),
    (sec: 2678400, label: '1 Month'),
    (sec: 31536000, label: '1 Year'),
  ];

  static const List<({int value, String label})> _accountOptions =
      <({int value, String label})>[
    (value: 30, label: '1 Month'),
    (value: 90, label: '3 Months'),
    (value: 180, label: '6 Months'),
    (value: 365, label: '1 Year'),
  ];

  int? _localAccountTtlDays;

  @override
  void initState() {
    super.initState();
    widget.store.loadPrivacy();
  }

  int _normalizeAccountDays(int raw) {
    if (raw <= 30) {
      return 30;
    }
    if (raw <= 90) {
      return 90;
    }
    if (raw <= 180) {
      return 180;
    }
    return 365;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final historySec = widget.store.privacyTtl.historyTtlSec;
    final accountDays = _localAccountTtlDays ??
        _normalizeAccountDays(widget.store.privacyTtl.accountTtlDays);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Auto-Delete Messages in New Chats',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: _historyOptions.map((opt) {
            final selected = historySec == opt.sec;
            return ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: opt.label,
              trailing: selected
                  ? SolarIcon('check', size: 18, color: p.accent)
                  : null,
              onTap: () {
                widget.store.setGlobalTtl(opt.sec);
                widget.store.showToast(
                  opt.sec == 0
                      ? 'Auto-delete disabled for new chats'
                      : 'Auto-delete set to ${opt.label}',
                );
              },
            );
          }).toList(growable: false),
        ),
        ExteraSectionCaption(
          text:
              'Automatically delete messages for everyone in all new chats after the selected period.',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionHeader(
          title: 'Account Self-Destruct (If Away For)',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          showDividers: false,
          padding: const EdgeInsets.all(12),
          children: <Widget>[
            ExteraPillSelector<int>(
              palette: p,
              fontFamily: widget.fontFamily,
              value: accountDays,
              options: _accountOptions,
              onChanged: (days) {
                setState(() => _localAccountTtlDays = days);
                widget.store.setGlobalTtl(-1, accountTtlDays: days);
                final label = _accountOptions
                    .firstWhere((o) => o.value == days)
                    .label;
                widget.store.showToast('Account self-destruct set to $label');
              },
            ),
          ],
        ),
        ExteraSectionCaption(
          text:
              'If you do not come online at least once within this period, your account will be deleted along with all messages and contacts.',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
      ],
    );
  }
}
