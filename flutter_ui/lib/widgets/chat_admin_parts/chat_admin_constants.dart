part of '../chat_admin_modal.dart';

class _PermissionBitDef {
  const _PermissionBitDef(
    this.bit,
    this.label, {
    this.channelOnly = false,
    this.groupOnly = false,
  });

  final int bit;
  final String label;
  final bool channelOnly;
  final bool groupOnly;
}

const List<_PermissionBitDef> _kDefaultRightDefs = <_PermissionBitDef>[
  _PermissionBitDef(0, 'Send Messages'),
  _PermissionBitDef(1, 'Send Photos'),
  _PermissionBitDef(2, 'Send Videos'),
  _PermissionBitDef(3, 'Send Stickers'),
  _PermissionBitDef(4, 'Send GIFs'),
  _PermissionBitDef(5, 'Send Voice'),
  _PermissionBitDef(6, 'Send Video Notes'),
  _PermissionBitDef(7, 'Send Files'),
  _PermissionBitDef(8, 'Send Music'),
  _PermissionBitDef(9, 'Send Polls'),
  _PermissionBitDef(10, 'Embed Links'),
  _PermissionBitDef(11, 'Add Members'),
  _PermissionBitDef(12, 'Pin Messages'),
  _PermissionBitDef(13, 'Change Group Info'),
  _PermissionBitDef(14, 'Manage Topics'),
];

/// Full per-member restriction bits matching C++ `DecodeDefaultRestrictions`
/// (0–14) plus bits 15–18 in `restrict_member` (`SendGames`, `SendInline`,
/// `SendReactions`, `ViewMessages`).
const List<_PermissionBitDef> _kMemberRestrictionDefs = <_PermissionBitDef>[
  ..._kDefaultRightDefs,
  _PermissionBitDef(15, 'Send Games'),
  _PermissionBitDef(16, 'Use Inline Bots'),
  _PermissionBitDef(17, 'Send Reactions'),
  _PermissionBitDef(18, 'View Messages'),
];

/// 20 granular Telegram admin permissions matching C++ `EncodeAdminRights` / `DecodeAdminRights`.
const List<_PermissionBitDef> _kAdminRightDefs = <_PermissionBitDef>[
  _PermissionBitDef(0, 'Change Chat Info'),
  _PermissionBitDef(1, 'Post Messages', channelOnly: true),
  _PermissionBitDef(2, 'Edit Messages', channelOnly: true),
  _PermissionBitDef(3, 'Delete Messages'),
  _PermissionBitDef(4, 'Ban & Restrict Users'),
  _PermissionBitDef(5, 'Invite Users via Link'),
  _PermissionBitDef(6, 'Pin Messages'),
  _PermissionBitDef(7, 'Add New Admins'),
  _PermissionBitDef(8, 'Remain Anonymous'),
  _PermissionBitDef(9, 'Manage Voice Chats'),
  _PermissionBitDef(10, 'Manage Topics', groupOnly: true),
  _PermissionBitDef(11, 'Post Stories'),
  _PermissionBitDef(12, 'Edit Stories'),
  _PermissionBitDef(13, 'Delete Stories'),
  _PermissionBitDef(14, 'Manage Custom Titles'),
  _PermissionBitDef(15, 'Process Join Requests'),
  _PermissionBitDef(16, 'Manage Direct Messages'),
  _PermissionBitDef(17, 'Manage Linked Chats'),
  _PermissionBitDef(18, 'Other Admin Rights'),
  _PermissionBitDef(19, 'Manage Welcome Messages'),
];

const int _kDefaultGroupAdminRightsMask =
    (1 << 0) | (1 << 3) | (1 << 4) | (1 << 5) | (1 << 6) | (1 << 9) | (1 << 10);

const int _kDefaultChannelAdminRightsMask =
    (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 5) | (1 << 9);

const List<({int value, String label})> _kSlowModeOptions =
    <({int value, String label})>[
  (value: 0, label: 'Off'),
  (value: 10, label: '10s'),
  (value: 30, label: '30s'),
  (value: 60, label: '1m'),
  (value: 300, label: '5m'),
  (value: 900, label: '15m'),
  (value: 3600, label: '1h'),
];

const List<({int value, String label})> _kHistoryTtlOptions =
    <({int value, String label})>[
  (value: 0, label: 'Off'),
  (value: 86400, label: '1d'),
  (value: 604800, label: '1w'),
  (value: 2592000, label: '1m'),
];

const List<({String value, String label})> _kReactionsModeOptions =
    <({String value, String label})>[
  (value: 'all', label: 'All'),
  (value: 'some', label: 'Some'),
  (value: 'none', label: 'None'),
];

const List<String> _kCommonReactionEmojis = <String>[
  '👍',
  '❤️',
  '🔥',
  '🎉',
  '🤩',
  '😱',
  '🤔',
  '👎',
  '👏',
  '💯',
];

const List<({int mask, String label})> _kAdminLogFilters =
    <({int mask, String label})>[
  (mask: 0, label: 'All'),
  (
    mask: (1 << 0) |
        (1 << 1) |
        (1 << 2) |
        (1 << 3) |
        (1 << 4) |
        (1 << 5) |
        (1 << 6),
    label: 'Members',
  ),
  (mask: (1 << 7) | (1 << 8) | (1 << 19), label: 'Admins'),
  (mask: (1 << 11) | (1 << 12) | (1 << 13) | (1 << 16), label: 'Messages'),
  (mask: (1 << 9) | (1 << 10), label: 'Info'),
  (mask: (1 << 15) | (1 << 18), label: 'Invites'),
  (mask: 1 << 17, label: 'Topics'),
  (mask: 1 << 14, label: 'Calls'),
];

const List<({int value, String label})> _kAdminTabs =
    <({int value, String label})>[
  (value: 0, label: 'Info'),
  (value: 1, label: 'Permissions'),
  (value: 2, label: 'Members'),
  (value: 3, label: 'Admins'),
  (value: 4, label: 'Banned'),
  (value: 5, label: 'Invites'),
  (value: 6, label: 'Requests'),
  (value: 7, label: 'Log'),
];
