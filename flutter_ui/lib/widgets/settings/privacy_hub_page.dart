import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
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
  static const List<String> _extraRuleKeys = <String>[
    'invites',
    'calls_p2p',
    'added_by_phone',
  ];

  @override
  void initState() {
    super.initState();
    widget.store.loadPrivacy();
    widget.store.loadPrivacyRules();
    widget.store.loadCloudPassword();
    widget.store.loadPasscodeState();
    widget.store.loadWebsites();
    widget.store.passkeysAction(const <String, dynamic>{'action': 'load'});
    widget.store.sensitiveContentAction(0);
    widget.store.globalPrivacyAction(const <String, dynamic>{'action': 'load'});
  }

  static const List<({String key, String label})> _giftTypes =
      <({String key, String label})>[
    (key: 'limited', label: 'Limited Gifts'),
    (key: 'unlimited', label: 'Unlimited Gifts'),
    (key: 'unique', label: 'Unique Gifts'),
    (key: 'premium', label: 'Telegram Premium'),
    (key: 'channels', label: 'Channel Gifts'),
  ];

  String _disallowedGiftsSummary(Map<String, bool> map) {
    final blocked = <String>[];
    for (final entry in _giftTypes) {
      if (map[entry.key] == true) {
        blocked.add(entry.label.replaceAll(' Gifts', ''));
      }
    }
    if (blocked.isEmpty) {
      return 'Everybody';
    }
    if (blocked.length == _giftTypes.length) {
      return 'Nobody';
    }
    return '${blocked.length} Blocked';
  }

  String _messagesSummary(GlobalPrivacyState gp) {
    if (gp.chargeStars > 0) {
      return '${gp.chargeStars} Stars';
    }
    if (gp.requirePremium) {
      return 'Contacts & Premium';
    }
    return 'Everybody';
  }

  Future<void> _openMessagesPrivacyDialog() async {
    final p = widget.palette;
    final cfg = widget.config;
    final gp = widget.store.globalPrivacyState;
    var requirePremium = gp.requirePremium;
    var chargeStars = gp.chargeStars;

    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Messages',
          fontFamily: widget.fontFamily,
          width: 400,
          maxHeight: 400,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cfg.sectionRadius,
                  dividerIndent: 16,
                  children: <Widget>[
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      title: 'Contacts and Premium Only',
                      subtitle:
                          'Only contacts and Premium users can message you first',
                      switchValue: requirePremium,
                      md3Controls: cfg.md3Controls,
                      transitionMode: cfg.transitionMode,
                      onSwitchChanged: (v) {
                        setModalState(() => requirePremium = v);
                        widget.store.globalPrivacyAction(<String, dynamic>{
                          'action': 'set',
                          'requirePremium': v,
                        });
                      },
                    ),
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      title: 'Charge Stars for Messages',
                      subtitle:
                          'Require Telegram Stars per message from non-contacts',
                      trailingText:
                          chargeStars > 0 ? '$chargeStars Stars' : 'Off',
                      onTap: () async {
                        final res = await showExteraTextInputDialog(
                          ctx,
                          palette: p,
                          config: cfg,
                          fontFamily: widget.fontFamily,
                          title: 'Messages Fee (Stars)',
                          message:
                              'Charge Telegram Stars per message from non-contacts (0 to disable).',
                          initialValue: chargeStars > 0 ? '$chargeStars' : '',
                          hintText: '0',
                          confirmLabel: 'Save',
                        );
                        if (res == null || !mounted || !ctx.mounted) {
                          return;
                        }
                        final parsed = int.tryParse(res.trim());
                        if (parsed == null || parsed < 0) {
                          widget.store.showToast('Enter a valid Stars amount');
                          return;
                        }
                        setModalState(() => chargeStars = parsed);
                        widget.store.globalPrivacyAction(<String, dynamic>{
                          'action': 'set',
                          'chargeStars': parsed,
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Done',
                  onTap: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openDisallowedGiftsDialog() async {
    final p = widget.palette;
    final cfg = widget.config;
    var current = Map<String, bool>.of(
      widget.store.globalPrivacyState.disallowedGifts,
    );
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Disallowed Gift Types',
          fontFamily: widget.fontFamily,
          width: 400,
          maxHeight: 460,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cfg.sectionRadius,
                  dividerIndent: 16,
                  children: <Widget>[
                    for (final item in _giftTypes)
                      ExteraSettingsRow(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        title: 'Disallow ${item.label}',
                        switchValue: current[item.key] ?? false,
                        md3Controls: cfg.md3Controls,
                        transitionMode: cfg.transitionMode,
                        onSwitchChanged: (v) {
                          setModalState(() => current[item.key] = v);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        label: 'Cancel',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        label: 'Save',
                        onTap: () {
                          var mask = 0;
                          if (current['limited'] == true) mask |= 0x01;
                          if (current['unlimited'] == true) mask |= 0x02;
                          if (current['unique'] == true) mask |= 0x04;
                          if (current['channels'] == true) mask |= 0x08;
                          if (current['premium'] == true) mask |= 0x10;
                          widget.store.globalPrivacyAction(<String, dynamic>{
                            'action': 'set',
                            'disallowedGiftsMask': mask,
                          });
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _ttlLabel(int sec) {
    if (sec <= 0) {
      return 'Off';
    }
    if (sec <= 86400) {
      return '1d';
    }
    if (sec <= 604800) {
      return '1w';
    }
    if (sec <= 2678400) {
      return '1m';
    }
    return '1y';
  }

  Widget _securityIcon(String name, ExteraPalette p) {
    return SizedBox(
      width: 34,
      height: 32,
      child: Center(
        child: SolarIcon(name, size: 22, color: p.iconSecondary),
      ),
    );
  }

  Widget _ruleRow({
    required String keyId,
    required ExteraPalette p,
  }) {
    return ExteraSettingsRow(
      palette: p,
      fontFamily: widget.fontFamily,
      title: privacyRuleTitle(keyId),
      trailingText: widget.store.privacyRuleFor(keyId).summaryLabel,
      onTap: () => widget.onOpenPrivacyRule?.call(keyId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final sessionsCount = widget.store.sessions.length;
    final blockedCount = widget.store.blockedTotal;
    final websitesCount = widget.store.connectedWebsites.length;
    final passkeysCount = widget.store.passkeysState.items.length;
    final sensitive = widget.store.sensitiveContentState;
    final gp = widget.store.globalPrivacyState;
    final ttlSec = widget.store.privacyTtl.historyTtlSec;
    final cloudPwd = widget.store.cloudPassword;
    final hasTwoStep = cloudPwd.hasPassword;
    final hasPasscode = widget.store.passcodeState.hasPasscode;
    final rawLoginEmail = cloudPwd.loginEmailPattern.trim();
    final hasLoginEmail = rawLoginEmail.isNotEmpty &&
        !rawLoginEmail.contains(' ') &&
        rawLoginEmail.contains('@');

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Security',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 64,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('two_step', p),
              title: 'Two-Step Verification',
              trailingText: hasTwoStep ? 'On' : 'Off',
              onTap: () =>
                  widget.onNavigate(SettingsPageId.twoStepVerification),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('autodelete', p),
              title: 'Auto-Delete Messages',
              trailingText: _ttlLabel(ttlSec),
              onTap: () => widget.onNavigate(SettingsPageId.autoDeleteTtl),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('privacy', p),
              title: 'Passcode Lock',
              trailingText: hasPasscode ? 'On' : 'Off',
              onTap: () => widget.onNavigate(SettingsPageId.passcodeLock),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('settings_privacy', p),
              title: 'Passkeys',
              trailingText: '$passkeysCount',
              onTap: () => widget.onNavigate(SettingsPageId.passkeys),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('settings_account', p),
              title: 'Login Email',
              trailing: hasLoginEmail
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        rawLoginEmail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 14.0,
                          fontWeight: FontWeight.w500,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    )
                  : Container(
                      width: 18,
                      height: 7,
                      decoration: BoxDecoration(
                        color: p.textSecondary.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
              onTap: () =>
                  widget.onNavigate(SettingsPageId.twoStepVerification),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('stop_hand', p),
              title: 'Blocked Users',
              trailingText: '$blockedCount',
              onTap: () => widget.onNavigate(SettingsPageId.blockedUsers),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('devices', p),
              title: 'Devices',
              trailingText: '$sessionsCount',
              onTap: () => widget.onNavigate(SettingsPageId.sessions),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('link', p),
              title: 'Connected Websites',
              trailingText: '$websitesCount',
              onTap: () => widget.onNavigate(SettingsPageId.websites),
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
            _ruleRow(keyId: 'phone_number', p: p),
            _ruleRow(keyId: 'last_seen', p: p),
            _ruleRow(keyId: 'profile_photo', p: p),
            _ruleRow(keyId: 'forwards', p: p),
            _ruleRow(keyId: 'calls', p: p),
            _ruleRow(keyId: 'voices', p: p),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Messages',
              trailingText: _messagesSummary(gp),
              onTap: _openMessagesPrivacyDialog,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Gifts',
              trailingText: _disallowedGiftsSummary(gp.disallowedGifts),
              onTap: _openDisallowedGiftsDialog,
            ),
            _ruleRow(keyId: 'about', p: p),
            _ruleRow(keyId: 'birthday', p: p),
            for (final key in _extraRuleKeys) _ruleRow(keyId: key, p: p),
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
          dividerIndent: 64,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('archive', p),
              title: 'Archive and Mute New Non-Contacts',
              switchValue: widget.store.archiveAndMute,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: widget.store.setArchiveAndMute,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('unmute', p),
              title: 'Unarchive on New Message',
              subtitle: 'Move unmuted archived chats back to the main list',
              switchValue: gp.unarchiveOnNew != 0,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) => widget.store.globalPrivacyAction(
                <String, dynamic>{
                  'action': 'set',
                  'unarchiveOnNew': v ? 2 : 0,
                },
              ),
            ),
          ],
        ),
        ExteraSectionCaption(
          text:
              'Automatically archive and mute incoming chats from people not in your contacts.',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionHeader(
          title: 'Global Privacy',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 64,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('eye_off', p),
              title: 'Hide Read Time',
              subtitle: 'Hide when you read messages from other users',
              switchValue: gp.hideReadTime,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) => widget.store.globalPrivacyAction(
                <String, dynamic>{'action': 'set', 'hideReadTime': v},
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: _securityIcon('calls', p),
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
        ExteraSectionHeader(
          title: 'Sensitive Content',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 64,
          children: <Widget>[
            AnimatedOpacity(
              opacity: sensitive.canChange ? 1.0 : 0.52,
              duration: const Duration(milliseconds: 140),
              child: ExteraSettingsRow(
                palette: p,
                fontFamily: widget.fontFamily,
                leading: _securityIcon('eye', p),
                title: 'Disable Filtering',
                subtitle: sensitive.canChange
                    ? 'Display sensitive media in public channels on all devices'
                    : 'Not available for your account or region',
                switchValue: sensitive.enabled,
                md3Controls: cfg.md3Controls,
                transitionMode: cfg.transitionMode,
                onSwitchChanged: sensitive.canChange
                    ? (v) => widget.store.sensitiveContentAction(1, enabled: v)
                    : null,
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
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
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
                        SolarIcon(
                          'stop_hand',
                          size: 22,
                          color: p.iconSecondary,
                        ),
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
                      height: 30,
                      radius: 999,
                      expanded: false,
                      onTap: b.peerId != 0
                          ? () {
                              widget.store.setPeerBlocked(b.peerId, false);
                              widget.store.showToast('Unblocked ${b.title}');
                            }
                          : null,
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
  int _lastBackendAccountTtlDays = -1;

  @override
  void initState() {
    super.initState();
    _lastBackendAccountTtlDays = widget.store.privacyTtl.accountTtlDays;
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
    final historySec = widget.store.privacyTtl.historyTtlSec;
    final backendAccountDays = widget.store.privacyTtl.accountTtlDays;
    if (backendAccountDays != _lastBackendAccountTtlDays) {
      _lastBackendAccountTtlDays = backendAccountDays;
      _localAccountTtlDays = null;
    }
    final accountDays =
        _localAccountTtlDays ?? _normalizeAccountDays(backendAccountDays);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Auto-Delete Messages in New Chats',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: widget.config.sectionRadius,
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
          radius: widget.config.sectionRadius,
          dividerIndent: 16,
          children: _accountOptions.map((opt) {
            final selected = accountDays == opt.value;
            return ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: opt.label,
              trailing: selected
                  ? SolarIcon('check', size: 18, color: p.accent)
                  : null,
              onTap: () {
                setState(() => _localAccountTtlDays = opt.value);
                widget.store.setGlobalTtl(-1, accountTtlDays: opt.value);
                widget.store.showToast(
                  'Account self-destruct set to ${opt.label}',
                );
              },
            );
          }).toList(growable: false),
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
