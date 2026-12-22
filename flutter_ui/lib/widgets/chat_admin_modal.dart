import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/native_bridge.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'apple_emoji_atlas.dart';
import 'channel_stats_modal.dart';
import 'extera_m3_controls.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart' show showPeerProfileModal;
import 'qr_code_modal.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

/// Opens the native glass group/channel administration modal for [peerId].
Future<void> showChatAdminModal(
  BuildContext context,
  ChatStore store,
  int peerId, {
  int initialTab = 0,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ChatAdminDialog(
      store: store,
      peerId: peerId,
      initialTab: initialTab,
    ),
  );
}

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

class _ChatAdminDialog extends StatefulWidget {
  const _ChatAdminDialog({
    required this.store,
    required this.peerId,
    this.initialTab = 0,
  });

  final ChatStore store;
  final int peerId;
  final int initialTab;

  @override
  State<_ChatAdminDialog> createState() => _ChatAdminDialogState();
}

class _ChatAdminDialogState extends State<_ChatAdminDialog> {
  late int _tab;

  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _aboutCtrl = TextEditingController();
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _reactionLimitCtrl = TextEditingController();

  bool _initializedFromAdmin = false;
  String _lastServerTitle = '';
  String _lastServerAbout = '';
  String _lastServerUsername = '';
  int _lastServerMask = 0;
  int _lastServerSlowMode = 0;
  int _lastServerTtl = 0;
  String _lastServerReactionsMode = 'all';
  int _lastServerReactionsLimit = 11;
  bool _lastServerPaidReactions = false;
  List<String> _lastServerReactionEmojis = const <String>[];

  int _rightsMask = 0;
  int _slowMode = 0;
  int _historyTtl = 0;
  String _reactionsMode = 'all';
  int _reactionsLimit = 11;
  bool _paidReactionsEnabled = false;
  bool _allowCustomReactions = true;
  List<String> _selectedReactionEmojis = <String>[];
  bool _chatHistoryHidden = false;
  bool _noforwards = false;
  bool _lastServerHistoryHidden = false;
  bool _lastServerNoforwards = false;
  String _memberFilter = 'recent';

  int _logFilterMask = 0;
  bool _adminLogHasMore = false;
  bool _adminLogLoading = false;
  StreamSubscription<BridgeJsonEvent>? _adminLogSub;
  StreamSubscription<BridgeJsonEvent>? _actionResultSub;
  static int _photoPickSeq = 910000;
  StreamSubscription<BridgeJsonEvent>? _photoPickSub;
  int? _pendingDiscussionPeerId;
  int _pendingInfoSaveCount = 0;

  Timer? _searchDebounce;
  Timer? _reloadTimer;
  Timer? _infoSaveTimer;

  bool _hasAnyAdminAccess(ChatAdminState admin) {
    return admin.canManageAdmins ||
        admin.canBanUsers ||
        admin.canGetStatistics ||
        (admin.isChannel && admin.canEditInfo) ||
        (admin.isMegagroup &&
            ((admin.canEditInfo && (admin.defaultRightsMask & (1 << 13)) != 0) ||
                (admin.canManageTopics &&
                    (admin.defaultRightsMask & (1 << 14)) != 0)));
  }

  bool _canViewRestricted(ChatAdminState admin) =>
      admin.isMegagroup && (admin.canBanUsers || admin.canManageAdmins);

  List<({int value, String label})> _visibleTabsFor(ChatAdminState? admin) {
    if (admin == null) {
      return _kAdminTabs;
    }
    return _kAdminTabs.where((tab) {
      if (admin.isChannel && tab.value == 1) {
        return false;
      }
      if (admin.isBasicGroup && (tab.value == 4 || tab.value == 7)) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  String _resolvedMemberFilter(ChatAdminState? admin) {
    if (admin == null) {
      return _memberFilter;
    }
    if (_memberFilter == 'restricted' && !_canViewRestricted(admin)) {
      return 'recent';
    }
    return _memberFilter;
  }

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, _kAdminTabs.length - 1);
    widget.store.addListener(_onStoreChanged);
    _adminLogSub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'admin_log') {
        return;
      }
      final evPeerId = parseUint64Id(event.payload['peerId']);
      if (evPeerId != 0 && evPeerId != widget.peerId) {
        return;
      }
      final raw = event.payload['events'] as List<dynamic>? ??
          event.payload['items'] as List<dynamic>? ??
          const [];
      final explicitHasMore = event.payload['hasMore'];
      if (mounted) {
        setState(() {
          _adminLogLoading = false;
          _adminLogHasMore = explicitHasMore is bool
              ? explicitHasMore
              : raw.length >= 50;
        });
      }
    });
    _actionResultSub = widget.store.bridge.jsonStream.listen(_onActionResult);
    widget.store.loadChatAdmin(widget.peerId);
    final current = widget.store.chatAdmin;
    if (current != null && current.peerId == widget.peerId) {
      _syncFromAdmin(current, force: true);
    }
    _loadDataForTab(_tab);
  }

  void _onActionResult(BridgeJsonEvent event) {
    if (event.kind != 'wave4_action_result' || !mounted) {
      return;
    }
    final ok = event.payload['ok'] as bool? ?? false;
    final action = event.payload['action'] as String? ?? '';
    if (!ok) {
      _pendingDiscussionPeerId = null;
      _infoSaveTimer?.cancel();
      final current = widget.store.chatAdmin;
      setState(() {
        _pendingInfoSaveCount = 0;
        if (current != null && current.peerId == widget.peerId) {
          _syncFromAdmin(current, force: true);
        }
      });
      return;
    }

    switch (action) {
      case 'edit_title':
      case 'edit_about':
      case 'update_username':
        if (_pendingInfoSaveCount > 0) {
          setState(() {
            _pendingInfoSaveCount--;
            if (_pendingInfoSaveCount == 0) {
              _infoSaveTimer?.cancel();
            }
          });
          if (_pendingInfoSaveCount == 0) {
            widget.store.showToast('Changes saved');
          }
        }
        break;
      case 'clear_photo':
        widget.store.showToast('Photo removed');
        break;
      case 'set_slow_mode':
        widget.store.showToast(
          _slowMode == 0 ? 'Slow mode disabled' : 'Slow mode updated',
        );
        break;
      case 'set_history_ttl':
        widget.store.showToast(
          _historyTtl == 0 ? 'Auto-delete disabled' : 'Auto-delete updated',
        );
        break;
      case 'set_available_reactions':
        widget.store.showToast('Reactions updated');
        break;
      case 'set_discussion_group':
        final linked = _pendingDiscussionPeerId;
        _pendingDiscussionPeerId = null;
        if (linked != null) {
          widget.store.showToast(
            linked == 0
                ? 'Discussion group unlinked'
                : 'Discussion group updated',
          );
        } else {
          widget.store.showToast('Discussion group updated');
        }
        break;
      case 'toggle_history_hidden':
        widget.store.showToast(
          _chatHistoryHidden
              ? 'Chat history hidden for new members'
              : 'Chat history visible for new members',
        );
        break;
      case 'toggle_noforwards':
        widget.store.showToast(
          _noforwards
              ? 'Saving content restricted'
              : 'Saving content allowed',
        );
        break;
      case 'set_default_rights':
        widget.store.showToast('Permissions updated');
        break;
      case 'set_admin':
        widget.store.showToast('Admin rights updated');
        _scheduleParticipantsReload();
        break;
      case 'restrict_member':
        widget.store.showToast('Member restrictions updated');
        _scheduleParticipantsReload();
        break;
      case 'kick_member':
        widget.store.showToast('Removed from chat');
        _scheduleParticipantsReload();
        break;
      case 'ban_member':
        widget.store.showToast('User banned');
        _scheduleParticipantsReload();
        break;
      case 'unban_member':
        widget.store.showToast('User unbanned');
        _scheduleParticipantsReload();
        break;
      case 'add_members':
      case 'add_members_by_ids':
        widget.store.showToast('Members added');
        widget.store.loadChatAdmin(widget.peerId);
        _scheduleParticipantsReload();
        break;
      case 'create_invite':
        widget.store.showToast('Invite link created');
        break;
      case 'edit_invite':
        widget.store.showToast('Invite link updated');
        break;
      case 'destroy_revoked_invites':
        widget.store.showToast('Revoked links deleted');
        break;
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _adminLogSub?.cancel();
    _actionResultSub?.cancel();
    _photoPickSub?.cancel();
    _searchDebounce?.cancel();
    _reloadTimer?.cancel();
    _infoSaveTimer?.cancel();
    _titleCtrl.dispose();
    _aboutCtrl.dispose();
    _usernameCtrl.dispose();
    _searchCtrl.dispose();
    _reactionLimitCtrl.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    final current = widget.store.chatAdmin;
    if (current != null && current.peerId == widget.peerId) {
      _syncFromAdmin(current);
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _syncFromAdmin(ChatAdminState admin, {bool force = false}) {
    final normMode =
        admin.reactionsMode.isNotEmpty ? admin.reactionsMode : 'all';
    final normLimit = admin.reactionsLimit > 0 ? admin.reactionsLimit : 11;
    final profile = widget.store.profileFor(widget.peerId);
    final serverHistoryHidden = force || !_initializedFromAdmin
        ? (admin.chatHistoryHidden || (profile?.chatHistoryHidden ?? false))
        : admin.chatHistoryHidden;
    final serverNoforwards = force || !_initializedFromAdmin
        ? (admin.noforwards || (profile?.noforwards ?? false))
        : admin.noforwards;

    final visibleTabs = _visibleTabsFor(admin);
    if (!visibleTabs.any((t) => t.value == _tab)) {
      _tab = 0;
    }
    _memberFilter = _resolvedMemberFilter(admin);

    if (force || !_initializedFromAdmin) {
      _initializedFromAdmin = true;
      _titleCtrl.text = admin.title;
      _aboutCtrl.text = admin.about;
      _usernameCtrl.text = admin.username;
      _rightsMask = admin.defaultRightsMask;
      _slowMode = admin.slowMode;
      _historyTtl = admin.historyTtl;
      _reactionsMode = normMode;
      if (normMode == 'all') {
        _allowCustomReactions = true;
      } else if (normMode == 'default') {
        _allowCustomReactions = false;
      }
      _reactionsLimit = normLimit;
      _reactionLimitCtrl.text = '$normLimit';
      _paidReactionsEnabled = admin.paidReactionsEnabled;
      _selectedReactionEmojis = List<String>.from(admin.allowedReactionEmojis);
      _chatHistoryHidden = serverHistoryHidden;
      _noforwards = serverNoforwards;

      _lastServerTitle = admin.title;
      _lastServerAbout = admin.about;
      _lastServerUsername = admin.username;
      _lastServerMask = admin.defaultRightsMask;
      _lastServerSlowMode = admin.slowMode;
      _lastServerTtl = admin.historyTtl;
      _lastServerReactionsMode = normMode;
      _lastServerReactionsLimit = normLimit;
      _lastServerPaidReactions = admin.paidReactionsEnabled;
      _lastServerReactionEmojis =
          List<String>.from(admin.allowedReactionEmojis);
      _lastServerHistoryHidden = serverHistoryHidden;
      _lastServerNoforwards = serverNoforwards;
      return;
    }

    if (admin.title != _lastServerTitle) {
      if (_titleCtrl.text == _lastServerTitle) {
        _titleCtrl.text = admin.title;
      }
      _lastServerTitle = admin.title;
    }
    if (admin.about != _lastServerAbout) {
      if (_aboutCtrl.text == _lastServerAbout) {
        _aboutCtrl.text = admin.about;
      }
      _lastServerAbout = admin.about;
    }
    if (admin.username != _lastServerUsername) {
      if (_usernameCtrl.text == _lastServerUsername) {
        _usernameCtrl.text = admin.username;
      }
      _lastServerUsername = admin.username;
    }
    if (admin.defaultRightsMask != _lastServerMask) {
      if (_rightsMask == _lastServerMask) {
        _rightsMask = admin.defaultRightsMask;
      }
      _lastServerMask = admin.defaultRightsMask;
    }
    if (admin.slowMode != _lastServerSlowMode) {
      _slowMode = admin.slowMode;
      _lastServerSlowMode = admin.slowMode;
    }
    if (admin.historyTtl != _lastServerTtl) {
      _historyTtl = admin.historyTtl;
      _lastServerTtl = admin.historyTtl;
    }
    if (normMode != _lastServerReactionsMode) {
      _reactionsMode = normMode;
      if (normMode == 'all') {
        _allowCustomReactions = true;
      } else if (normMode == 'default') {
        _allowCustomReactions = false;
      }
      _lastServerReactionsMode = normMode;
    }
    if (normLimit != _lastServerReactionsLimit) {
      _reactionsLimit = normLimit;
      _reactionLimitCtrl.text = '$normLimit';
      _lastServerReactionsLimit = normLimit;
    }
    if (admin.paidReactionsEnabled != _lastServerPaidReactions) {
      _paidReactionsEnabled = admin.paidReactionsEnabled;
      _lastServerPaidReactions = admin.paidReactionsEnabled;
    }
    if (!_listEquals(_lastServerReactionEmojis, admin.allowedReactionEmojis)) {
      _selectedReactionEmojis = List<String>.from(admin.allowedReactionEmojis);
      _lastServerReactionEmojis =
          List<String>.from(admin.allowedReactionEmojis);
    }
    if (admin.chatHistoryHidden != _lastServerHistoryHidden) {
      _chatHistoryHidden = admin.chatHistoryHidden;
      _lastServerHistoryHidden = admin.chatHistoryHidden;
    }
    if (admin.noforwards != _lastServerNoforwards) {
      _noforwards = admin.noforwards;
      _lastServerNoforwards = admin.noforwards;
    }
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  String? _filterForTab(int tab) {
    switch (tab) {
      case 2:
        final current = widget.store.chatAdmin;
        return _resolvedMemberFilter(
          current != null && current.peerId == widget.peerId ? current : null,
        );
      case 3:
        return 'admins';
      case 4:
        return 'banned';
      default:
        return null;
    }
  }

  void _loadDataForTab(int tab) {
    final filter = _filterForTab(tab);
    if (filter != null) {
      widget.store.loadChatParticipants(widget.peerId, filter, query: '');
    } else if (tab == 5) {
      widget.store.loadChatAdmin(widget.peerId);
    } else if (tab == 6) {
      widget.store.loadJoinRequests(widget.peerId, query: '');
    } else if (tab == 7) {
      if (mounted) {
        setState(() {
          _adminLogLoading = true;
          _adminLogHasMore = false;
        });
      }
      widget.store.loadAdminLog(
        widget.peerId,
        query: '',
        filterMask: _logFilterMask,
      );
    }
  }

  void _selectTab(int nextTab) {
    if (_tab == nextTab) {
      return;
    }
    _searchDebounce?.cancel();
    setState(() {
      _tab = nextTab;
      _searchCtrl.clear();
    });
    _loadDataForTab(nextTab);
  }

  void _onSearchChanged(String query) {
    setState(() {});
    _searchDebounce?.cancel();
    final filter = _filterForTab(_tab);
    if (filter == null && _tab != 6 && _tab != 7) {
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 260), () {
      if (!mounted) {
        return;
      }
      final trimmed = query.trim();
      if (filter != null) {
        widget.store.loadChatParticipants(
          widget.peerId,
          filter,
          query: trimmed,
        );
      } else if (_tab == 6) {
        widget.store.loadJoinRequests(widget.peerId, query: trimmed);
      } else if (_tab == 7) {
        widget.store.loadAdminLog(
          widget.peerId,
          query: trimmed,
          filterMask: _logFilterMask,
        );
      }
    });
  }

  void _scheduleParticipantsReload() {
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) {
        return;
      }
      final filter = _filterForTab(_tab);
      if (filter != null) {
        widget.store.loadChatParticipants(
          widget.peerId,
          filter,
          query: _searchCtrl.text.trim(),
        );
      }
    });
  }

  String _normalizeUsername(String raw) {
    final trimmed = raw.trim();
    return trimmed.startsWith('@') ? trimmed.substring(1).trim() : trimmed;
  }

  void _saveInfo(ChatAdminState admin) {
    if (!admin.canEditInfo || _pendingInfoSaveCount > 0) {
      return;
    }
    final nextTitle = _titleCtrl.text.trim();
    final nextAbout = _aboutCtrl.text;
    final nextUsername = _normalizeUsername(_usernameCtrl.text);
    if (nextTitle.isEmpty) {
      widget.store.showToast('Title cannot be empty');
      return;
    }
    var count = 0;
    if (nextTitle != admin.title) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'edit_title',
        extra: <String, dynamic>{'title': nextTitle},
      );
      count++;
    }
    if (nextAbout != admin.about) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'edit_about',
        extra: <String, dynamic>{'about': nextAbout},
      );
      count++;
    }
    if (!admin.isBasicGroup && nextUsername != admin.username) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'update_username',
        extra: <String, dynamic>{'username': nextUsername},
      );
      count++;
    }
    if (count > 0) {
      _infoSaveTimer?.cancel();
      setState(() => _pendingInfoSaveCount = count);
      _infoSaveTimer = Timer(const Duration(seconds: 8), () {
        if (mounted && _pendingInfoSaveCount > 0) {
          setState(() => _pendingInfoSaveCount = 0);
        }
      });
    }
  }

  void _pickChatPhoto() {
    _photoPickSub?.cancel();
    final reqId = ++_photoPickSeq;
    _photoPickSub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'file_picked') {
        return;
      }
      final payloadReqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
      if (payloadReqId != reqId) {
        return;
      }
      _photoPickSub?.cancel();
      _photoPickSub = null;
      final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
      final paths = rawPaths.whereType<String>().toList(growable: false);
      if (paths.isNotEmpty) {
        widget.store.updateChatAdmin(
          widget.peerId,
          'upload_photo',
          extra: <String, dynamic>{'path': paths.first},
        );
        widget.store.showToast('Updating chat photo…');
      }
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: true);
  }

  Future<void> _clearChatPhoto() async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Remove Photo',
      message: 'Remove the current group or channel photo?',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(widget.peerId, 'clear_photo');
  }

  void _setSlowMode(int seconds) {
    if (_slowMode == seconds) {
      return;
    }
    setState(() => _slowMode = seconds);
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_slow_mode',
      extra: <String, dynamic>{'seconds': seconds},
    );
  }

  void _setHistoryTtl(int ttlSeconds) {
    if (_historyTtl == ttlSeconds) {
      return;
    }
    setState(() => _historyTtl = ttlSeconds);
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_history_ttl',
      extra: <String, dynamic>{'period': ttlSeconds},
    );
  }

  void _saveReactions({
    String? modeOverride,
    bool? paidOverride,
  }) {
    final mode = modeOverride ?? _reactionsMode;
    final paid = paidOverride ?? _paidReactionsEnabled;
    final parsedLimit = int.tryParse(_reactionLimitCtrl.text.trim());
    final limit = (parsedLimit != null && parsedLimit > 0)
        ? parsedLimit.clamp(1, 11)
        : _reactionsLimit;
    setState(() {
      _reactionsMode = mode;
      if (mode == 'all') {
        _allowCustomReactions = true;
      } else if (mode == 'default') {
        _allowCustomReactions = false;
      }
      _paidReactionsEnabled = paid;
      _reactionsLimit = limit;
    });
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_available_reactions',
      extra: <String, dynamic>{
        'mode': mode,
        'emojis': _selectedReactionEmojis,
        'limit': limit,
        'paidEnabled': paid,
      },
    );
  }

  Future<void> _pickDiscussionGroup(ChatAdminState admin) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final selected = await showExteraDialog<int>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _DiscussionGroupPickerDialog(
        store: widget.store,
        palette: p,
        config: config,
        fontFamily: fontFamily,
        channelPeerId: widget.peerId,
        currentDiscussionPeerId: admin.discussionPeerId,
      ),
    );
    if (selected == null || !mounted) {
      return;
    }
    _pendingDiscussionPeerId = selected;
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_discussion_group',
      extra: <String, dynamic>{'groupPeerId': '$selected'},
    );
  }

  void _toggleRightBit(int bit, bool allowed) {
    setState(() {
      // Bit set in C++ mask means restricted; switch ON means allowed (bit 0).
      if (allowed) {
        _rightsMask &= ~(1 << bit);
      } else {
        _rightsMask |= (1 << bit);
      }
    });
  }

  void _saveDefaultRights() {
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_default_rights',
      extra: <String, dynamic>{'defaultRightsMask': _rightsMask},
    );
  }

  Future<void> _promoteOrEditAdmin(
    ChatParticipantItem item,
    ChatAdminState admin, {
    required bool isAlreadyAdmin,
  }) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final initialMask = isAlreadyAdmin
        ? item.adminRightsMask
        : (admin.isChannel
            ? _kDefaultChannelAdminRightsMask
            : _kDefaultGroupAdminRightsMask);

    final res = await showExteraDialog<({int rightsMask, String rank, bool demote})>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _AdminRightsDialog(
        palette: p,
        config: config,
        fontFamily: fontFamily,
        item: item,
        admin: admin,
        isAlreadyAdmin: isAlreadyAdmin,
        initialRightsMask: initialMask,
      ),
    );
    if (res == null || !mounted) {
      return;
    }
    if (res.demote) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'set_admin',
        extra: <String, dynamic>{
          'userPeerId': '${item.peerId}',
          'isAdmin': false,
        },
      );
    } else {
      widget.store.updateChatAdmin(
        widget.peerId,
        'set_admin',
        extra: <String, dynamic>{
          'userPeerId': '${item.peerId}',
          'isAdmin': true,
          'rightsMask': res.rightsMask,
          'rank': res.rank.trim(),
        },
      );
    }
    _scheduleParticipantsReload();
  }

  Future<void> _restrictMember(
    ChatParticipantItem item,
    ChatAdminState admin,
  ) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final res = await showExteraDialog<({int rightsMask, int untilDate})>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _MemberRestrictionsDialog(
        palette: p,
        config: config,
        fontFamily: fontFamily,
        item: item,
        initialRightsMask: item.restrictedRightsMask,
      ),
    );
    if (res == null || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'restrict_member',
      extra: <String, dynamic>{
        'userPeerId': '${item.peerId}',
        'rightsMask': res.rightsMask,
        'untilDate': res.untilDate,
      },
    );
    _scheduleParticipantsReload();
  }

  Future<void> _demoteAdmin(ChatParticipantItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Dismiss Admin',
      message: 'Remove administrator rights from ${item.name}?',
      confirmLabel: 'Demote',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_admin',
      extra: <String, dynamic>{
        'userPeerId': '${item.peerId}',
        'isAdmin': false,
      },
    );
    _scheduleParticipantsReload();
  }

  Future<void> _kickMember(ChatParticipantItem item, ChatAdminState admin) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: admin.isChannel ? 'Remove Subscriber' : 'Remove from Group',
      message: admin.isChannel
          ? 'Remove ${item.name} from this channel? They can rejoin via an invite link.'
          : 'Remove ${item.name} from this group? They can rejoin via an invite link or be re-added.',
      confirmLabel: admin.isChannel ? 'Remove' : 'Remove from Group',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'kick_member',
      extra: <String, dynamic>{
        'userPeerId': '${item.peerId}',
        'userId': '${item.peerId}',
      },
    );
    _scheduleParticipantsReload();
  }

  Future<void> _banMember(ChatParticipantItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Ban User',
      message:
          'Permanently ban ${item.name} from this chat? They will be added to the banned list and cannot rejoin unless unbanned.',
      confirmLabel: 'Ban User',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'ban_member',
      extra: <String, dynamic>{
        'userPeerId': '${item.peerId}',
        'userId': '${item.peerId}',
      },
    );
    _scheduleParticipantsReload();
  }

  Future<void> _unbanMember(ChatParticipantItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Unban Member',
      message: 'Remove ${item.name} from the banned list?',
      confirmLabel: 'Unban',
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'unban_member',
      extra: <String, dynamic>{'userPeerId': '${item.peerId}'},
    );
    _scheduleParticipantsReload();
  }

  Future<void> _createOrEditInviteLink({InviteLinkItem? existing}) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final res = await showExteraDialog<
        ({
          String label,
          int expireDate,
          int usageLimit,
          bool requestApproval,
        })>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _InviteLinkEditorDialog(
        palette: p,
        config: config,
        fontFamily: fontFamily,
        existing: existing,
      ),
    );
    if (res == null || !mounted) {
      return;
    }
    if (existing == null) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'create_invite',
        extra: <String, dynamic>{
          'label': res.label,
          'expireDate': res.expireDate,
          'usageLimit': res.usageLimit,
          'requestApproval': res.requestApproval,
        },
      );
    } else {
      widget.store.updateChatAdmin(
        widget.peerId,
        'edit_invite',
        extra: <String, dynamic>{
          'link': existing.link,
          'label': res.label,
          'expireDate': res.expireDate,
          'usageLimit': res.usageLimit,
          'requestApproval': res.requestApproval,
        },
      );
    }
  }

  Future<void> _revokeInviteLink(InviteLinkItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Revoke Invite Link',
      message:
          'Revoke "${item.label.isNotEmpty ? item.label : item.link}"? Nobody will be able to join using it.',
      confirmLabel: 'Revoke',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'revoke_invite',
      extra: <String, dynamic>{'link': item.link},
    );
  }

  Future<void> _deleteInviteLink(InviteLinkItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Delete Invite Link',
      message:
          'Permanently delete "${item.label.isNotEmpty ? item.label : item.link}"?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'delete_invite',
      extra: <String, dynamic>{'link': item.link},
    );
  }

  Future<void> _destroyRevokedInvites() async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Delete All Revoked',
      message: 'Permanently delete all revoked invite links?',
      confirmLabel: 'Delete All',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(widget.peerId, 'destroy_revoked_invites');
  }

  void _copyInviteLink(String link) {
    Clipboard.setData(ClipboardData(text: link));
    widget.store.showToast('Invite link copied');
  }

  Future<void> _processAllJoinRequests({required bool approve}) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: approve ? 'Approve All Requests' : 'Decline All Requests',
      message: approve
          ? 'Approve all pending join requests?'
          : 'Decline all pending join requests?',
      confirmLabel: approve ? 'Approve All' : 'Decline All',
      destructive: !approve,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.processJoinRequest(
      widget.peerId,
      0,
      approve: approve,
      all: true,
    );
    widget.store.showToast(
      approve ? 'Approved all requests' : 'Declined all requests',
    );
  }

  String _chatTypeLabel(ChatAdminState admin) {
    if (admin.isChannel) {
      return 'Channel';
    }
    if (admin.isMegagroup) {
      return 'Supergroup';
    }
    if (admin.isBasicGroup) {
      return 'Basic Group';
    }
    return 'Group';
  }

  String _initialsFromTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }

  bool _resolvedHasAvatar() {
    final info = widget.store.peerInfo;
    if (info != null && info.peerId == widget.peerId) {
      return info.hasAvatar;
    }
    for (final d in widget.store.dialogs) {
      if (d.peerId == widget.peerId) {
        return d.hasAvatar;
      }
    }
    return false;
  }

  Future<void> _confirmDeleteChat(ChatAdminState admin) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final name = admin.title.isNotEmpty ? admin.title : 'this chat';
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Delete Chat',
      message: 'Delete or leave "$name"? This action cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok && mounted) {
      Navigator.of(context).pop();
      widget.store.deleteOrLeaveChat(widget.peerId, revoke: true);
    }
  }

  Future<void> _openParticipantActionPicker(
    ChatAdminState admin,
    String filter,
  ) async {
    widget.store.loadContacts();
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    if (filter == 'recent' || filter == 'restricted' || filter == 'bots') {
      final existingIds = widget.store
          .chatParticipantsFor(widget.peerId, 'recent')
          .map((m) => m.peerId)
          .toSet();
      final selectedIds = await showExteraDialog<List<int>>(
        context: context,
        barrierColor: Colors.black54,
        builder: (_) => _AddMembersDialog(
          store: widget.store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          existingMemberIds: existingIds,
          isChannel: admin.isChannel,
        ),
      );
      if (selectedIds == null || selectedIds.isEmpty || !mounted) {
        return;
      }
      widget.store.addChatMembersByIds(widget.peerId, selectedIds);
      _scheduleParticipantsReload();
      return;
    }

    final picked = await showExteraDialog<ContactPeerItem>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogCtx) => _ContactPickDialog(
        store: widget.store,
        palette: p,
        config: config,
        fontFamily: fontFamily,
        title: filter == 'admins' ? 'Select Admin' : 'Select User to Ban',
      ),
    );
    if (picked == null || !mounted) {
      return;
    }
    final participant = ChatParticipantItem(
      peerId: picked.peerId,
      name: picked.name,
      username: picked.username,
      initials: picked.initials,
      colorIndex: picked.colorIndex,
      hasAvatar: picked.hasAvatar,
    );
    if (filter == 'admins') {
      await _promoteOrEditAdmin(participant, admin, isAlreadyAdmin: false);
    } else if (filter == 'banned') {
      await _banMember(participant);
    }
  }

  Widget _buildInfoTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    final config = widget.store.config;
    final canEdit = admin.canEditInfo;
    final hasAvatar = _resolvedHasAvatar();
    final isSavingInfo = _pendingInfoSaveCount > 0;
    final nextUsername = _normalizeUsername(_usernameCtrl.text);
    final hasDirty = _titleCtrl.text.trim() != admin.title ||
        _aboutCtrl.text != admin.about ||
        (!admin.isBasicGroup && nextUsername != admin.username);

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionCard(
            palette: p,
            padding: const EdgeInsets.all(14),
            showDividers: false,
            children: <Widget>[
              Row(
                children: <Widget>[
                  PeerAvatar(
                    size: 56,
                    colorIndex: (widget.peerId.abs()) % 7,
                    initials: _initialsFromTitle(admin.title),
                    avatarCorners: config.avatarCorners,
                    store: widget.store,
                    peerId: widget.peerId,
                    hasAvatar: hasAvatar,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          admin.title.isNotEmpty ? admin.title : 'Chat',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 15.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_chatTypeLabel(admin)} · ${formatGroupedInt(admin.membersCount)} '
                          '${admin.isChannel ? 'subscribers' : 'members'}',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.2,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (canEdit) ...<Widget>[
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        height: 36,
                        label: 'Upload Photo',
                        icon: 'camera',
                        onTap: _pickChatPhoto,
                      ),
                    ),
                    if (hasAvatar) ...<Widget>[
                      const SizedBox(width: 8),
                      Expanded(
                        child: ExteraDangerButton(
                          palette: p,
                          fontFamily: fontFamily,
                          height: 36,
                          label: 'Remove Photo',
                          icon: 'delete',
                          onTap: _clearChatPhoto,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
          ExteraSectionHeader(
            title: 'Details',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
          ),
          ExteraSectionCard(
            palette: p,
            padding: const EdgeInsets.all(14),
            showDividers: false,
            children: <Widget>[
              Opacity(
                opacity: canEdit ? 1.0 : 0.65,
                child: ExteraTextField(
                  controller: _titleCtrl,
                  palette: p,
                  fontFamily: fontFamily,
                  labelText: 'Title',
                  hintText: 'Chat title',
                  readOnly: !canEdit,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 10),
              Opacity(
                opacity: canEdit ? 1.0 : 0.65,
                child: ExteraTextField(
                  controller: _aboutCtrl,
                  palette: p,
                  fontFamily: fontFamily,
                  labelText: 'About / Description',
                  hintText: 'Description',
                  maxLines: 3,
                  readOnly: !canEdit,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (!admin.isBasicGroup) ...<Widget>[
                const SizedBox(height: 10),
                Opacity(
                  opacity: canEdit ? 1.0 : 0.65,
                  child: ExteraTextField(
                    controller: _usernameCtrl,
                    palette: p,
                    fontFamily: fontFamily,
                    labelText: 'Public Username',
                    hintText: 'username (empty for private)',
                    prefixIcon: 'link',
                    readOnly: !canEdit,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (isSavingInfo)
                Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.48),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      ExteraM3Loader(
                        color: p.onAccent,
                        size: 16,
                        enabled: config.newLoadingStyle,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Saving…',
                        style: TextStyle(
                          color: p.onAccent,
                          fontSize: 14.0,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Save',
                  icon: 'check',
                  onTap: canEdit && hasDirty && _titleCtrl.text.trim().isNotEmpty
                      ? () => _saveInfo(admin)
                      : null,
                ),
            ],
          ),
          if (!canEdit)
            ExteraSectionCaption(
              text: 'You do not have permission to edit chat info.',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
            ),
          if (admin.isMegagroup &&
              (canEdit || admin.canManageAdmins)) ...<Widget>[
            ExteraSectionHeader(
              title: 'Topics & Forum',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
            ),
            ExteraSectionCard(
              palette: p,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'folder',
                  title: 'Topics (Forum)',
                  subtitle: 'Organize discussions into separate topics',
                  switchValue: admin.isForum,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (enabled) => widget.store.updateChatAdmin(
                    widget.peerId,
                    'toggle_forum',
                    extra: <String, dynamic>{
                      'enabled': enabled,
                      'tabs': admin.forumTabs,
                    },
                  ),
                ),
                if (admin.isForum)
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'sidebar',
                    title: 'Display Topics as Tabs',
                    subtitle: 'Show topic strip inside chat view',
                    switchValue: admin.forumTabs,
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    onSwitchChanged: (tabs) => widget.store.updateChatAdmin(
                      widget.peerId,
                      'toggle_forum',
                      extra: <String, dynamic>{
                        'enabled': true,
                        'tabs': tabs,
                      },
                    ),
                  ),
              ],
            ),
          ],
          ExteraSectionHeader(
            title: 'Auto-Delete Messages',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: IgnorePointer(
              ignoring: !canEdit,
              child: Opacity(
                opacity: canEdit ? 1.0 : 0.55,
                child: ExteraPillSelector<int>(
                  palette: p,
                  fontFamily: fontFamily,
                  options: _kHistoryTtlOptions,
                  value: _kHistoryTtlOptions.any((o) => o.value == _historyTtl)
                      ? _historyTtl
                      : 0,
                  onChanged: _setHistoryTtl,
                ),
              ),
            ),
          ),
          if (!admin.isBasicGroup) ...<Widget>[
            ExteraSectionHeader(
              title: admin.isChannel ? 'Channel Settings' : 'Group Settings',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            ),
            ExteraSectionCard(
              palette: p,
              padding: const EdgeInsets.all(14),
              showDividers: false,
              children: <Widget>[
                Text(
                  'Available Reactions',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.6,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                  ),
                ),
                const SizedBox(height: 8),
                IgnorePointer(
                  ignoring: !canEdit,
                  child: Opacity(
                    opacity: canEdit ? 1.0 : 0.55,
                    child: ExteraPillSelector<String>(
                      palette: p,
                      fontFamily: fontFamily,
                      options: _kReactionsModeOptions,
                      value: _reactionsMode == 'default'
                          ? 'all'
                          : (_kReactionsModeOptions
                                  .any((o) => o.value == _reactionsMode)
                              ? _reactionsMode
                              : 'all'),
                      onChanged: (mode) => _saveReactions(
                        modeOverride: mode == 'all'
                            ? (_allowCustomReactions ? 'all' : 'default')
                            : mode,
                      ),
                    ),
                  ),
                ),
                if (_reactionsMode == 'all' ||
                    _reactionsMode == 'default') ...<Widget>[
                  const SizedBox(height: 10),
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'emoji_custom',
                    title: 'Custom Emoji Reactions',
                    subtitle: 'Allow Telegram Premium custom emoji reactions',
                    switchValue: _reactionsMode == 'all',
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    padding: EdgeInsets.zero,
                    minHeight: 42,
                    onSwitchChanged: canEdit
                        ? (allowCustom) => _saveReactions(
                              modeOverride: allowCustom ? 'all' : 'default',
                            )
                        : null,
                  ),
                ],
                if (_reactionsMode == 'some') ...<Widget>[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _kCommonReactionEmojis.map((emoji) {
                      final selected = _selectedReactionEmojis.contains(emoji);
                      return MouseRegion(
                        cursor: canEdit
                            ? SystemMouseCursors.click
                            : SystemMouseCursors.basic,
                        child: GestureDetector(
                          onTap: canEdit
                              ? () {
                                  setState(() {
                                    if (selected) {
                                      _selectedReactionEmojis.remove(emoji);
                                    } else {
                                      _selectedReactionEmojis.add(emoji);
                                    }
                                  });
                                }
                              : null,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 110),
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: selected ? p.accentSoft : p.hoverRow,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color:
                                    selected ? p.accent : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: AppleEmojiGlyph(emoji: emoji, size: 20),
                          ),
                        ),
                      );
                    }).toList(growable: false),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraTextField(
                          controller: _reactionLimitCtrl,
                          palette: p,
                          fontFamily: fontFamily,
                          labelText: 'Max Reactions per Post (1–11)',
                          keyboardType: TextInputType.number,
                          readOnly: !canEdit,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ExteraPrimaryButton(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Apply',
                        expanded: false,
                        height: 44,
                        onTap: canEdit ? () => _saveReactions() : null,
                      ),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            ExteraSectionCard(
              palette: p,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'settings_stars',
                  title: 'Paid Stars Reactions',
                  subtitle: 'Allow Telegram Stars reactions on posts',
                  switchValue: _paidReactionsEnabled,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: canEdit
                      ? (v) => _saveReactions(paidOverride: v)
                      : null,
                ),
                if (admin.isChannel) ...<Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'edit',
                    title: 'Sign Messages',
                    subtitle: 'Add admin names to published posts',
                    switchValue: admin.signatures,
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    onSwitchChanged: canEdit
                        ? (v) => widget.store.updateChatAdmin(
                              widget.peerId,
                              'toggle_signatures',
                              extra: <String, dynamic>{
                                'signatures': v,
                                'signatureProfiles': admin.signatureProfiles,
                              },
                            )
                        : null,
                  ),
                  if (admin.signatures)
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'profile',
                      title: 'Show Author Profiles',
                      subtitle: 'Link signature to admin profile',
                      switchValue: admin.signatureProfiles,
                      md3Controls: config.md3Controls,
                      transitionMode: config.transitionMode,
                      onSwitchChanged: canEdit
                          ? (v) => widget.store.updateChatAdmin(
                                widget.peerId,
                                'toggle_signatures',
                                extra: <String, dynamic>{
                                  'signatures': true,
                                  'signatureProfiles': v,
                                },
                              )
                          : null,
                    ),
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'chat_bubble',
                    title: 'Discussion Group',
                    subtitle: admin.discussionPeerId != 0
                        ? (admin.discussionTitle.isNotEmpty
                            ? admin.discussionTitle
                            : 'Group #${admin.discussionPeerId}')
                        : 'No linked discussion group',
                    trailing: canEdit
                        ? SolarIcon(
                            'chevron_right',
                            size: 17,
                            color: p.iconSecondary,
                          )
                        : null,
                    onTap: canEdit ? () => _pickDiscussionGroup(admin) : null,
                  ),
                ],
                if (admin.isMegagroup) ...<Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'stop_hand',
                    title: 'Aggressive Anti-Spam',
                    subtitle: 'Automatically filter automated spam messages',
                    switchValue: admin.antiSpam,
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    onSwitchChanged: canEdit
                        ? (v) => widget.store.updateChatAdmin(
                              widget.peerId,
                              'toggle_antispam',
                              extra: <String, dynamic>{'enabled': v},
                            )
                        : null,
                  ),
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'eye_off',
                    title: 'Hide Members',
                    subtitle: 'Only admins can view the full member list',
                    switchValue: admin.participantsHidden,
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    onSwitchChanged: canEdit
                        ? (v) => widget.store.updateChatAdmin(
                              widget.peerId,
                              'toggle_participants_hidden',
                              extra: <String, dynamic>{'enabled': v},
                            )
                        : null,
                  ),
                ],
              ],
            ),
          ],
          if (admin.canGetStatistics) ...<Widget>[
            ExteraSectionHeader(
              title: 'Analytics',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
            ),
            ExteraSectionCard(
              palette: p,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'settings_data',
                  title: 'Statistics',
                  subtitle: 'View growth, interactions, and recent posts',
                  trailing: SolarIcon(
                    'chevron_right',
                    size: 17,
                    color: p.iconSecondary,
                  ),
                  onTap: () => ChannelStatsModal.show(
                    context,
                    widget.store,
                    widget.peerId,
                  ),
                ),
              ],
            ),
          ],
          ExteraSectionHeader(
            title: 'Privacy & History',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
          ),
          ExteraSectionCard(
            palette: p,
            children: <Widget>[
              if (!admin.isChannel)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'history',
                  title: 'Chat History for New Members',
                  subtitle: admin.isBasicGroup
                      ? 'Available after upgrading to a supergroup'
                      : (!_chatHistoryHidden
                          ? 'New members can see earlier messages'
                          : 'New members only see messages sent after joining'),
                  switchValue: admin.isBasicGroup ? false : !_chatHistoryHidden,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (!admin.isBasicGroup && canEdit)
                      ? (visible) {
                          final hidden = !visible;
                          setState(() => _chatHistoryHidden = hidden);
                          widget.store.updateChatAdmin(
                            widget.peerId,
                            'toggle_history_hidden',
                            extra: <String, dynamic>{'hidden': hidden},
                          );
                        }
                      : null,
                ),
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'privacy',
                title: 'Restrict Saving Content',
                subtitle:
                    'Prevent members from saving, copying, or forwarding content',
                switchValue: _noforwards,
                md3Controls: config.md3Controls,
                transitionMode: config.transitionMode,
                onSwitchChanged: canEdit
                    ? (enabled) {
                        setState(() => _noforwards = enabled);
                        widget.store.updateChatAdmin(
                          widget.peerId,
                          'toggle_noforwards',
                          extra: <String, dynamic>{'enabled': enabled},
                        );
                      }
                    : null,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
            child: ExteraDangerButton(
              palette: p,
              fontFamily: fontFamily,
              icon: 'delete',
              label: 'Delete Chat',
              onTap: () => _confirmDeleteChat(admin),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (admin.isChannel) {
      return _AdminEmptyState(
        palette: p,
        icon: 'channel',
        message: 'Broadcast channels do not use default member permissions.',
        fontFamily: fontFamily,
      );
    }

    final config = widget.store.config;
    final canEditPerms = admin.canBanUsers || admin.canEditInfo;
    final rightsChanged = _rightsMask != admin.defaultRightsMask;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (admin.isMegagroup) ...<Widget>[
            ExteraSectionHeader(
              title: 'Slow Mode',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: IgnorePointer(
                ignoring: !canEditPerms,
                child: Opacity(
                  opacity: canEditPerms ? 1.0 : 0.55,
                  child: ExteraPillSelector<int>(
                    palette: p,
                    fontFamily: fontFamily,
                    options: _kSlowModeOptions,
                    value: _kSlowModeOptions.any((o) => o.value == _slowMode)
                        ? _slowMode
                        : 0,
                    onChanged: _setSlowMode,
                  ),
                ),
              ),
            ),
            ExteraSectionCaption(
              text:
                  'Members will only be able to send one message per selected interval.',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
            ),
          ],
          ExteraSectionHeader(
            title: 'What members of this group can do',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
          ),
          ExteraSectionCard(
            palette: p,
            dividerIndent: 16,
            children: _kDefaultRightDefs.map((def) {
              final allowed = (_rightsMask & (1 << def.bit)) == 0;
              return ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: def.label,
                switchValue: allowed,
                md3Controls: config.md3Controls,
                transitionMode: config.transitionMode,
                minHeight: 44,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                onSwitchChanged: canEditPerms
                    ? (v) => _toggleRightBit(def.bit, v)
                    : null,
              );
            }).toList(growable: false),
          ),
          if (!canEditPerms)
            ExteraSectionCaption(
              text: 'You do not have permission to change default rights.',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: ExteraPrimaryButton(
              palette: p,
              fontFamily: fontFamily,
              label: 'Save Permissions',
              icon: 'check',
              onTap: canEditPerms && rightsChanged ? _saveDefaultRights : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantsTab(
    ChatAdminState admin,
    String filter,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (filter == 'banned' && admin.isBasicGroup) {
      return _AdminEmptyState(
        palette: p,
        icon: 'settings_privacy',
        message: 'Banned users list is available for supergroups and channels.',
        fontFamily: fontFamily,
      );
    }

    final canViewRestricted = _canViewRestricted(admin);
    if (filter == 'restricted' && !canViewRestricted) {
      return _AdminEmptyState(
        palette: p,
        icon: 'privacy',
        message: 'Only administrators can view restricted users.',
        fontFamily: fontFamily,
      );
    }

    final rawList = widget.store.chatParticipantsFor(widget.peerId, filter);
    final isNonAdmin = !_hasAnyAdminAccess(admin);
    final membersHiddenForNonAdmin = admin.participantsHidden &&
        isNonAdmin &&
        (filter == 'recent' || filter == 'bots');
    if (membersHiddenForNonAdmin && rawList.isEmpty) {
      return _AdminEmptyState(
        palette: p,
        icon: 'eye_off',
        message:
            'Member list is hidden by group administrators.\nOnly admins can view all members.',
        fontFamily: fontFamily,
      );
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final items = q.isEmpty
        ? rawList
        : rawList.where((m) {
            return m.name.toLowerCase().contains(q) ||
                m.username.toLowerCase().contains(q) ||
                m.rank.toLowerCase().contains(q);
          }).toList(growable: false);

    final emptyLabel = switch (filter) {
      'admins' => 'No administrators found.',
      'banned' => 'No banned users.',
      'restricted' => 'No restricted users.',
      'bots' => 'No bots found.',
      _ => 'No members found.',
    };

    final canAddAction = switch (filter) {
      'admins' => admin.canManageAdmins,
      'banned' => admin.canBanUsers && !admin.isBasicGroup,
      _ => admin.canInvite,
    };
    final addActionLabel = switch (filter) {
      'admins' => 'Add Admin',
      'banned' => 'Ban User',
      _ => 'Add Member',
    };
    final isMembersTab =
        filter == 'recent' || filter == 'restricted' || filter == 'bots';
    final memberFilters = <({String key, String label})>[
      (key: 'recent', label: 'All'),
      if (canViewRestricted) (key: 'restricted', label: 'Restricted'),
      (key: 'bots', label: 'Bots'),
    ];

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: ExteraSearchBar(
                  controller: _searchCtrl,
                  palette: p,
                  fontFamily: fontFamily,
                  hintText: switch (filter) {
                    'admins' => 'Search admins',
                    'banned' => 'Search banned users',
                    'restricted' => 'Search restricted users',
                    'bots' => 'Search bots',
                    _ => 'Search members',
                  },
                  onChanged: _onSearchChanged,
                  onClear: () => _onSearchChanged(''),
                ),
              ),
              if (canAddAction) ...<Widget>[
                const SizedBox(width: 8),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: addActionLabel,
                  icon: 'add',
                  height: 38,
                  radius: 12,
                  expanded: false,
                  onTap: () => _openParticipantActionPicker(admin, filter),
                ),
              ],
            ],
          ),
        ),
        if (isMembersTab)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: memberFilters.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final f = memberFilters[idx];
                  final selected = _resolvedMemberFilter(admin) == f.key;
                  return _FilterChipPill(
                    palette: p,
                    label: f.label,
                    selected: selected,
                    fontFamily: fontFamily,
                    onTap: () {
                      if (_memberFilter == f.key) {
                        return;
                      }
                      setState(() => _memberFilter = f.key);
                      widget.store.loadChatParticipants(
                        widget.peerId,
                        f.key,
                        query: _searchCtrl.text.trim(),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        if (membersHiddenForNonAdmin)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: p.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                SolarIcon('eye_off', size: 15, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Members are hidden by group administrators. Only admins can view the full list.',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.0,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: items.isEmpty
              ? _AdminEmptyState(
                  palette: p,
                  icon: filter == 'banned'
                      ? 'privacy'
                      : (filter == 'bots' ? 'bot' : 'group'),
                  message: emptyLabel,
                  fontFamily: fontFamily,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _ParticipantRow(
                      item: item,
                      admin: admin,
                      filter: filter,
                      store: widget.store,
                      palette: p,
                      fontFamily: fontFamily,
                      onPromote: () => _promoteOrEditAdmin(
                        item,
                        admin,
                        isAlreadyAdmin: false,
                      ),
                      onEditAdmin: () => _promoteOrEditAdmin(
                        item,
                        admin,
                        isAlreadyAdmin: true,
                      ),
                      onRestrict: () => _restrictMember(item, admin),
                      onDemote: () => _demoteAdmin(item),
                      onKick: () => _kickMember(item, admin),
                      onBan: () => _banMember(item),
                      onUnban: () => _unbanMember(item),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildInvitesTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (!admin.canInvite) {
      return _AdminEmptyState(
        palette: p,
        icon: 'link',
        message: 'You do not have permission to manage invite links.',
        fontFamily: fontFamily,
      );
    }

    final links = admin.inviteLinks;
    final hasRevoked = links.any((l) => l.revoked);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Create Invite Link',
                  icon: 'add',
                  onTap: () => _createOrEditInviteLink(),
                ),
              ),
              if (hasRevoked) ...<Widget>[
                const SizedBox(width: 8),
                ExteraDangerButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Delete All Revoked',
                  icon: 'delete',
                  expanded: false,
                  height: 44,
                  onTap: _destroyRevokedInvites,
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: links.isEmpty
              ? _AdminEmptyState(
                  palette: p,
                  icon: 'link',
                  message: 'No invite links yet.',
                  fontFamily: fontFamily,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  itemCount: links.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final link = links[index];
                    return _InviteLinkCard(
                      item: link,
                      palette: p,
                      fontFamily: fontFamily,
                      onCopy: () => _copyInviteLink(link.link),
                      onQr: () => showProfileQrModal(
                        context,
                        widget.store,
                        title: link.label.isNotEmpty
                            ? link.label
                            : (admin.title.isNotEmpty
                                ? admin.title
                                : 'Invite Link'),
                        url: link.link,
                        subtitle: 'Scan to join this chat',
                        peerId: widget.peerId,
                        colorIndex: (widget.peerId.abs()) % 7,
                      ),
                      onEdit: (!link.revoked && !link.permanent)
                          ? () => _createOrEditInviteLink(existing: link)
                          : null,
                      onRevoke: !link.revoked
                          ? () => _revokeInviteLink(link)
                          : null,
                      onDelete: (!link.permanent || link.revoked)
                          ? () => _deleteInviteLink(link)
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildJoinRequestsTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    final requests = widget.store.joinRequests;
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? requests
        : requests.where((r) {
            return r.name.toLowerCase().contains(q) ||
                r.username.toLowerCase().contains(q) ||
                r.bio.toLowerCase().contains(q);
          }).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          child: ExteraSearchBar(
            controller: _searchCtrl,
            palette: p,
            fontFamily: fontFamily,
            hintText: 'Search join requests',
            onChanged: _onSearchChanged,
            onClear: () => _onSearchChanged(''),
          ),
        ),
        if (requests.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    height: 36,
                    label: 'Approve All (${formatGroupedInt(requests.length)})',
                    icon: 'check_circle',
                    onTap: () => _processAllJoinRequests(approve: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ExteraDangerButton(
                    palette: p,
                    fontFamily: fontFamily,
                    height: 36,
                    label: 'Decline All',
                    icon: 'close',
                    onTap: () => _processAllJoinRequests(approve: false),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: filtered.isEmpty
              ? _AdminEmptyState(
                  palette: p,
                  icon: 'profile',
                  message: 'No pending join requests.',
                  fontFamily: fontFamily,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final req = filtered[index];
                    return _JoinRequestRow(
                      item: req,
                      store: widget.store,
                      palette: p,
                      fontFamily: fontFamily,
                      onApprove: () => widget.store.processJoinRequest(
                        widget.peerId,
                        req.userId,
                        link: req.inviteLink,
                        approve: true,
                      ),
                      onDecline: () => widget.store.processJoinRequest(
                        widget.peerId,
                        req.userId,
                        link: req.inviteLink,
                        approve: false,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAdminLogTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (admin.isBasicGroup) {
      return _AdminEmptyState(
        palette: p,
        icon: 'history',
        message: 'Admin log is available for supergroups and channels.',
        fontFamily: fontFamily,
      );
    }

    final events = widget.store.adminLogEvents;
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? events
        : events.where((e) {
            return e.actorName.toLowerCase().contains(q) ||
                e.action.toLowerCase().contains(q) ||
                e.summary.toLowerCase().contains(q) ||
                e.detail.toLowerCase().contains(q);
          }).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          child: ExteraSearchBar(
            controller: _searchCtrl,
            palette: p,
            fontFamily: fontFamily,
            hintText: 'Search recent actions',
            onChanged: _onSearchChanged,
            onClear: () => _onSearchChanged(''),
          ),
        ),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: _kAdminLogFilters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (context, idx) {
              final f = _kAdminLogFilters[idx];
              final selected = _logFilterMask == f.mask;
              return _FilterChipPill(
                palette: p,
                label: f.label,
                selected: selected,
                fontFamily: fontFamily,
                onTap: () {
                  if (_logFilterMask == f.mask) {
                    return;
                  }
                  setState(() {
                    _logFilterMask = f.mask;
                    _adminLogLoading = true;
                    _adminLogHasMore = false;
                  });
                  widget.store.loadAdminLog(
                    widget.peerId,
                    query: _searchCtrl.text.trim(),
                    filterMask: f.mask,
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _adminLogLoading && filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ExteraM3Loader(
                        color: p.accent,
                        size: 30,
                        enabled: widget.store.config.newLoadingStyle,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Loading admin log…',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.0,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ),
                )
              : filtered.isEmpty
                  ? _AdminEmptyState(
                      palette: p,
                      icon: 'history',
                      message: 'No recent admin actions.',
                      fontFamily: fontFamily,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      itemCount: filtered.length + (_adminLogHasMore ? 1 : 0),
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        if (index == filtered.length) {
                          final lastId = events.isNotEmpty ? events.last.id : 0;
                          if (lastId == 0 || !_adminLogHasMore) {
                            return const SizedBox.shrink();
                          }
                          if (_adminLogLoading) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Center(
                                child: ExteraM3Loader(
                                  color: p.accent,
                                  size: 24,
                                  enabled: widget.store.config.newLoadingStyle,
                                ),
                              ),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: ExteraTonalButton(
                              palette: p,
                              fontFamily: fontFamily,
                              height: 38,
                              label: 'Load Older Actions',
                              icon: 'history',
                              onTap: () {
                                setState(() => _adminLogLoading = true);
                                widget.store.loadAdminLog(
                                  widget.peerId,
                                  query: _searchCtrl.text.trim(),
                                  filterMask: _logFilterMask,
                                  maxId: lastId,
                                );
                              },
                            ),
                          );
                        }
                        return _AdminLogRow(
                          event: filtered[index],
                          palette: p,
                          fontFamily: fontFamily,
                        );
                      },
                    ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final rawAdmin = widget.store.chatAdmin;
    final admin = (rawAdmin != null && rawAdmin.peerId == widget.peerId)
        ? rawAdmin
        : null;

    final pendingCount = admin != null
        ? (admin.pendingRequestsCount > 0
            ? admin.pendingRequestsCount
            : widget.store.joinRequests.length)
        : widget.store.joinRequests.length;

    final headerTitle = admin != null && admin.title.isNotEmpty
        ? 'Manage ${admin.title}'
        : 'Manage Chat';

    final visibleTabs = _visibleTabsFor(admin);
    final effectiveTab = visibleTabs.any((t) => t.value == _tab) ? _tab : 0;

    return ExteraDialogShell(
      palette: p,
      config: config,
      title: headerTitle,
      fontFamily: fontFamily,
      width: 590,
      maxHeight: 700,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
            child: _AdminTabStrip(
              palette: p,
              fontFamily: fontFamily,
              tabs: visibleTabs,
              selectedTab: effectiveTab,
              pendingRequestsCount: pendingCount,
              onSelect: _selectTab,
            ),
          ),
          Expanded(
            child: admin == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ExteraM3Loader(
                          color: p.accent,
                          size: 30,
                          enabled: config.newLoadingStyle,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Loading chat management…',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.2,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  )
                : AnimatedSwitcher(
                    duration: ExteraMotion.duration(
                      context,
                      const Duration(milliseconds: 200),
                    ),
                    switchInCurve: ExteraMotion.curve(context),
                    switchOutCurve: ExteraMotion.curve(
                      context,
                      smooth: true,
                    ),
                    child: KeyedSubtree(
                      key: ValueKey<int>(effectiveTab),
                      child: switch (effectiveTab) {
                        0 => _buildInfoTab(admin, p, fontFamily),
                        1 => _buildPermissionsTab(admin, p, fontFamily),
                        2 => _buildParticipantsTab(
                            admin,
                            _resolvedMemberFilter(admin),
                            p,
                            fontFamily,
                          ),
                        3 => _buildParticipantsTab(
                            admin,
                            'admins',
                            p,
                            fontFamily,
                          ),
                        4 => _buildParticipantsTab(
                            admin,
                            'banned',
                            p,
                            fontFamily,
                          ),
                        5 => _buildInvitesTab(admin, p, fontFamily),
                        6 => _buildJoinRequestsTab(admin, p, fontFamily),
                        7 => _buildAdminLogTab(admin, p, fontFamily),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _AdminTabStrip extends StatelessWidget {
  const _AdminTabStrip({
    required this.palette,
    required this.fontFamily,
    required this.tabs,
    required this.selectedTab,
    required this.pendingRequestsCount,
    required this.onSelect,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final List<({int value, String label})> tabs;
  final int selectedTab;
  final int pendingRequestsCount;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final items = tabs
        .map(
          (tab) => ExteraPillTabItem<int>(
            value: tab.value,
            label: tab.label,
            badgeCount: tab.value == 6 ? pendingRequestsCount : 0,
          ),
        )
        .toList(growable: false);

    return LayoutBuilder(
      builder: (context, constraints) {
        final duration = ExteraMotion.duration(
          context,
          ExteraSprings.snappyDuration,
        );
        final curve = ExteraMotion.curve(context);
        final textScaler = MediaQuery.textScalerOf(context);
        final tabWidths = <double>[];
        var naturalInnerWidth = 0.0;

        for (final item in items) {
          final labelPainter = TextPainter(
            text: TextSpan(
              text: item.label,
              style: TextStyle(
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            maxLines: 1,
            textDirection: TextDirection.ltr,
            textScaler: textScaler,
          )..layout();

          var width = labelPainter.width.ceilToDouble() + 18.0;
          if (item.badgeCount > 0) {
            final badgePainter = TextPainter(
              text: TextSpan(
                text: '${item.badgeCount}',
                style: TextStyle(
                  fontSize: 10.0,
                  fontWeight: FontWeight.w700,
                  fontFamily: fontFamily,
                ),
              ),
              maxLines: 1,
              textDirection: TextDirection.ltr,
              textScaler: textScaler,
            )..layout();
            width += 5.0 + math.max(18.0, badgePainter.width.ceilToDouble() + 10.0);
          }
          tabWidths.add(width);
          naturalInnerWidth += width;
        }

        const outerPad = 6.0;
        final availableInner = math.max(0.0, constraints.maxWidth - outerPad);
        if (naturalInnerWidth < availableInner && items.isNotEmpty) {
          final extraPerTab = (availableInner - naturalInnerWidth) / items.length;
          for (var i = 0; i < tabWidths.length; i++) {
            tabWidths[i] += extraPerTab;
          }
        }

        final totalInnerWidth = tabWidths.fold<double>(0.0, (a, b) => a + b);
        final selectedIndex = math.max(
          0,
          items.indexWhere((item) => item.value == selectedTab),
        );
        var pillLeft = 0.0;
        for (var i = 0; i < selectedIndex; i++) {
          pillLeft += tabWidths[i];
        }
        final pillWidth = tabWidths[selectedIndex];

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
            width: totalInnerWidth + outerPad,
            height: 38,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Stack(
              children: <Widget>[
                AnimatedPositioned(
                  duration: duration,
                  curve: curve,
                  left: pillLeft,
                  top: 0,
                  bottom: 0,
                  width: pillWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                ),
                Row(
                  children: <Widget>[
                    for (var i = 0; i < items.length; i++)
                      SizedBox(
                        width: tabWidths[i],
                        child: ExteraSpringTap(
                          pressScale: 0.96,
                          onTap: () => onSelect(items[i].value),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  AnimatedDefaultTextStyle(
                                    duration: ExteraMotion.duration(
                                      context,
                                      const Duration(milliseconds: 160),
                                    ),
                                    style: TextStyle(
                                      color: items[i].value == selectedTab
                                          ? p.onAccent
                                          : p.textSecondary,
                                      fontSize: 12.2,
                                      fontWeight: items[i].value == selectedTab
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                    child: Text(
                                      items[i].label,
                                      maxLines: 1,
                                      softWrap: false,
                                    ),
                                  ),
                                  if (items[i].badgeCount > 0) ...<Widget>[
                                    const SizedBox(width: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: items[i].value == selectedTab
                                            ? p.onAccent.withValues(alpha: 0.22)
                                            : p.accent,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '${items[i].badgeCount}',
                                        style: TextStyle(
                                          color: p.onAccent,
                                          fontSize: 10.0,
                                          fontWeight: FontWeight.w700,
                                          fontFamily: fontFamily,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FilterChipPill extends StatefulWidget {
  const _FilterChipPill({
    required this.palette,
    required this.label,
    required this.selected,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String label;
  final bool selected;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_FilterChipPill> createState() => _FilterChipPillState();
}

class _FilterChipPillState extends State<_FilterChipPill> {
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
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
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
              color: widget.selected ? p.onAccent : p.textSecondary,
              fontSize: 12.0,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
              fontFamily: widget.fontFamily,
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminRightsDialog extends StatefulWidget {
  const _AdminRightsDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.item,
    required this.admin,
    required this.isAlreadyAdmin,
    required this.initialRightsMask,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ChatParticipantItem item;
  final ChatAdminState admin;
  final bool isAlreadyAdmin;
  final int initialRightsMask;

  @override
  State<_AdminRightsDialog> createState() => _AdminRightsDialogState();
}

class _AdminRightsDialogState extends State<_AdminRightsDialog> {
  late final TextEditingController _rankCtrl;
  late int _mask;

  @override
  void initState() {
    super.initState();
    _rankCtrl = TextEditingController(text: widget.item.rank);
    _mask = widget.initialRightsMask;
  }

  @override
  void dispose() {
    _rankCtrl.dispose();
    super.dispose();
  }

  void _toggleBit(int bit, bool enabled) {
    setState(() {
      if (enabled) {
        _mask |= (1 << bit);
      } else {
        _mask &= ~(1 << bit);
      }
    });
  }

  void _grantAll() {
    var m = 0;
    for (final def in _kAdminRightDefs) {
      m |= (1 << def.bit);
    }
    setState(() => _mask = m);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final defs = _kAdminRightDefs.where((d) {
      if (d.channelOnly && !widget.admin.isChannel) {
        return false;
      }
      if (d.groupOnly && widget.admin.isChannel) {
        return false;
      }
      return true;
    }).toList(growable: false);

    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: widget.isAlreadyAdmin ? 'Admin Rights' : 'Promote to Admin',
      fontFamily: widget.fontFamily,
      width: 470,
      maxHeight: 650,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  widget.item.name.isNotEmpty
                      ? widget.item.name
                      : 'User ${widget.item.peerId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: widget.fontFamily,
                  ),
                ),
                const SizedBox(height: 8),
                ExteraTextField(
                  controller: _rankCtrl,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  labelText: 'Custom Title (Rank)',
                  hintText: 'e.g. Moderator (optional)',
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: <Widget>[
                Text(
                  'PERMISSIONS (${defs.length})',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: widget.fontFamily,
                  ),
                ),
                const Spacer(),
                _CompactActionPill(
                  palette: p,
                  label: 'All',
                  fontFamily: widget.fontFamily,
                  onTap: _grantAll,
                ),
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'Clear',
                  fontFamily: widget.fontFamily,
                  onTap: () => setState(() => _mask = 0),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 10),
              child: ExteraSectionCard(
                palette: p,
                dividerIndent: 16,
                children: defs.map((def) {
                  final enabled = (_mask & (1 << def.bit)) != 0;
                  return ExteraSettingsRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    title: def.label,
                    switchValue: enabled,
                    md3Controls: widget.config.md3Controls,
                    transitionMode: widget.config.transitionMode,
                    minHeight: 42,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    onSwitchChanged: (v) => _toggleBit(def.bit, v),
                  );
                }).toList(growable: false),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              children: <Widget>[
                if (widget.isAlreadyAdmin) ...<Widget>[
                  ExteraDangerButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Dismiss',
                    expanded: false,
                    onTap: () => Navigator.of(context).pop((
                      rightsMask: 0,
                      rank: '',
                      demote: true,
                    )),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: widget.isAlreadyAdmin ? 'Save' : 'Promote',
                    onTap: () => Navigator.of(context).pop((
                      rightsMask: _mask,
                      rank: _rankCtrl.text,
                      demote: false,
                    )),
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

class _MemberRestrictionsDialog extends StatefulWidget {
  const _MemberRestrictionsDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.item,
    required this.initialRightsMask,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ChatParticipantItem item;
  final int initialRightsMask;

  @override
  State<_MemberRestrictionsDialog> createState() =>
      _MemberRestrictionsDialogState();
}

class _MemberRestrictionsDialogState extends State<_MemberRestrictionsDialog> {
  static const List<({int seconds, String label})> _durations =
      <({int seconds, String label})>[
    (seconds: 3600, label: '1h'),
    (seconds: 86400, label: '1d'),
    (seconds: 604800, label: '1w'),
    (seconds: 0, label: 'Forever'),
  ];

  late int _mask;
  int _durationSec = 86400;

  @override
  void initState() {
    super.initState();
    _mask = widget.initialRightsMask;
  }

  void _toggleBit(int bit, bool allowed) {
    setState(() {
      if (allowed) {
        _mask &= ~(1 << bit);
      } else {
        _mask |= (1 << bit);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Restrict ${widget.item.name}',
      fontFamily: widget.fontFamily,
      width: 460,
      maxHeight: 620,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Duration',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                  ),
                ),
                const SizedBox(height: 6),
                ExteraPillSelector<int>(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  options: _durations
                      .map((d) => (value: d.seconds, label: d.label))
                      .toList(growable: false),
                  value: _durationSec,
                  onChanged: (v) => setState(() => _durationSec = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Text(
                      'RESTRICTIONS (${_kMemberRestrictionDefs.length})',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                    const Spacer(),
                    _CompactActionPill(
                      palette: p,
                      label: 'Allow All',
                      fontFamily: widget.fontFamily,
                      onTap: () => setState(() => _mask = 0),
                    ),
                    const SizedBox(width: 6),
                    _CompactActionPill(
                      palette: p,
                      label: 'Restrict All',
                      danger: true,
                      fontFamily: widget.fontFamily,
                      onTap: () {
                        var m = 0;
                        for (final def in _kMemberRestrictionDefs) {
                          m |= (1 << def.bit);
                        }
                        setState(() => _mask = m);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 10),
              child: ExteraSectionCard(
                palette: p,
                dividerIndent: 16,
                children: _kMemberRestrictionDefs.map((def) {
                  final allowed = (_mask & (1 << def.bit)) == 0;
                  return ExteraSettingsRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    title: def.label,
                    switchValue: allowed,
                    md3Controls: widget.config.md3Controls,
                    transitionMode: widget.config.transitionMode,
                    minHeight: 42,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    onSwitchChanged: (v) => _toggleBit(def.bit, v),
                  );
                }).toList(growable: false),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Apply Restrictions',
                    onTap: () {
                      final nowSec =
                          DateTime.now().millisecondsSinceEpoch ~/ 1000;
                      final untilDate =
                          _durationSec == 0 ? 0 : nowSec + _durationSec;
                      Navigator.of(context).pop((
                        rightsMask: _mask,
                        untilDate: untilDate,
                      ));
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

class _InviteLinkEditorDialog extends StatefulWidget {
  const _InviteLinkEditorDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.existing,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final InviteLinkItem? existing;

  @override
  State<_InviteLinkEditorDialog> createState() =>
      _InviteLinkEditorDialogState();
}

class _InviteLinkEditorDialogState extends State<_InviteLinkEditorDialog> {
  static const List<({int seconds, String label})> _expirePresets =
      <({int seconds, String label})>[
    (seconds: 3600, label: '1h'),
    (seconds: 86400, label: '1d'),
    (seconds: 604800, label: '7d'),
    (seconds: 0, label: 'Never'),
  ];

  static const List<int> _usagePresets = <int>[0, 1, 10, 50, 100];

  late final TextEditingController _labelCtrl;
  late final TextEditingController _usageLimitCtrl;
  int _expirePresetSec = 0;
  late bool _requestApproval;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _labelCtrl = TextEditingController(text: ex?.label ?? '');
    _usageLimitCtrl = TextEditingController(
      text: (ex != null && ex.usageLimit > 0) ? '${ex.usageLimit}' : '',
    );
    _requestApproval = ex?.requestApproval ?? false;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _usageLimitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final isEdit = widget.existing != null;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: isEdit ? 'Edit Invite Link' : 'Create Invite Link',
      fontFamily: widget.fontFamily,
      width: 440,
      maxHeight: 500,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraTextField(
                controller: _labelCtrl,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'Link Name (Optional)',
                hintText: 'e.g. Website banner',
              ),
              const SizedBox(height: 14),
              Text(
                'Limit by Time',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                ),
              ),
              const SizedBox(height: 6),
              ExteraPillSelector<int>(
                palette: p,
                fontFamily: widget.fontFamily,
                options: _expirePresets
                    .map((e) => (value: e.seconds, label: e.label))
                    .toList(growable: false),
                value: _expirePresetSec,
                onChanged: (v) => setState(() => _expirePresetSec = v),
              ),
              const SizedBox(height: 14),
              ExteraTextField(
                controller: _usageLimitCtrl,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'Limit by Number of Users',
                hintText: 'Unlimited (leave empty or 0)',
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _usagePresets.map((count) {
                  final current = int.tryParse(_usageLimitCtrl.text.trim()) ?? 0;
                  final selected = current == count;
                  return _FilterChipPill(
                    palette: p,
                    label: count == 0 ? 'Unlimited' : '$count',
                    selected: selected,
                    fontFamily: widget.fontFamily,
                    onTap: () => setState(() {
                      _usageLimitCtrl.text = count == 0 ? '' : '$count';
                    }),
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: 12),
              ExteraSectionCard(
                palette: p,
                margin: EdgeInsets.zero,
                children: <Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    title: 'Request Admin Approval',
                    subtitle: 'Require admins to approve join requests',
                    switchValue: _requestApproval,
                    md3Controls: widget.config.md3Controls,
                    transitionMode: widget.config.transitionMode,
                    onSwitchChanged: (v) =>
                        setState(() => _requestApproval = v),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: 'Cancel',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: isEdit ? 'Save' : 'Create',
                      onTap: () {
                        final nowSec =
                            DateTime.now().millisecondsSinceEpoch ~/ 1000;
                        final expireDate = _expirePresetSec == 0
                            ? 0
                            : nowSec + _expirePresetSec;
                        final usageLimit =
                            (int.tryParse(_usageLimitCtrl.text.trim()) ?? 0)
                                .clamp(0, 999999);
                        Navigator.of(context).pop((
                          label: _labelCtrl.text.trim(),
                          expireDate: expireDate,
                          usageLimit: usageLimit,
                          requestApproval: _requestApproval,
                        ));
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscussionCandidate {
  const _DiscussionCandidate({
    required this.peerId,
    required this.title,
    required this.username,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.isForum,
    required this.isMegagroup,
    required this.membersCount,
  });

  final int peerId;
  final String title;
  final String username;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isForum;
  final bool isMegagroup;
  final int membersCount;
}

class _DiscussionGroupPickerDialog extends StatefulWidget {
  const _DiscussionGroupPickerDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.channelPeerId,
    required this.currentDiscussionPeerId,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final int channelPeerId;
  final int currentDiscussionPeerId;

  @override
  State<_DiscussionGroupPickerDialog> createState() =>
      _DiscussionGroupPickerDialogState();
}

class _DiscussionGroupPickerDialogState
    extends State<_DiscussionGroupPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  final List<_DiscussionCandidate> _remoteCandidates =
      <_DiscussionCandidate>[];
  StreamSubscription<BridgeJsonEvent>? _sub;
  Timer? _debounce;
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _sub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'linked_dialog_candidates' || !mounted) {
        return;
      }
      final evPeerId = parseUint64Id(event.payload['peerId']);
      if (evPeerId != 0 && evPeerId != widget.channelPeerId) {
        return;
      }
      final raw = event.payload['groups'] as List<dynamic>? ?? const [];
      final err = event.payload['error'] as String? ?? '';
      final parsed = <_DiscussionCandidate>[];
      for (final item in raw.whereType<Map<String, dynamic>>()) {
        final pid = parseUint64Id(item['peerId']);
        if (pid == 0 || pid == widget.channelPeerId) {
          continue;
        }
        parsed.add(
          _DiscussionCandidate(
            peerId: pid,
            title: item['title'] as String? ?? 'Group #$pid',
            username: item['username'] as String? ?? '',
            colorIndex: (item['colorIndex'] as num?)?.toInt() ?? 0,
            initials: item['initials'] as String? ?? '?',
            hasAvatar: item['hasAvatar'] as bool? ?? false,
            isForum: item['isForum'] as bool? ?? false,
            isMegagroup: item['isMegagroup'] as bool? ?? false,
            membersCount: (item['membersCount'] as num?)?.toInt() ?? 0,
          ),
        );
      }
      setState(() {
        _loading = false;
        _error = err;
        _remoteCandidates
          ..clear()
          ..addAll(parsed);
      });
    });
    _requestCandidates('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _sub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _requestCandidates(String query) {
    widget.store.updateChatAdmin(
      widget.channelPeerId,
      'search_dialogs_for_linked',
      extra: <String, dynamic>{'query': query.trim()},
    );
  }

  void _onQueryChanged(String raw) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      if (mounted) {
        _requestCandidates(raw);
      }
    });
  }

  List<_DiscussionCandidate> _mergedCandidates() {
    final q = _searchCtrl.text.trim().toLowerCase();
    final byId = <int, _DiscussionCandidate>{};

    for (final c in _remoteCandidates) {
      byId[c.peerId] = c;
    }

    for (final d in widget.store.dialogs) {
      if (d.peerId == 0 || d.peerId == widget.channelPeerId) {
        continue;
      }
      if (d.peerKind != 'group' && !d.isForum) {
        continue;
      }
      byId.putIfAbsent(
        d.peerId,
        () => _DiscussionCandidate(
          peerId: d.peerId,
          title: d.title,
          username: widget.store.profileFor(d.peerId)?.username ?? '',
          colorIndex: d.colorIndex,
          initials: d.initials,
          hasAvatar: d.hasAvatar,
          isForum: d.isForum,
          isMegagroup: d.isForum,
          membersCount: widget.store.profileFor(d.peerId)?.membersCount ?? -1,
        ),
      );
    }

    final list = byId.values.where((c) {
      if (q.isEmpty) {
        return true;
      }
      return c.title.toLowerCase().contains(q) ||
          c.username.toLowerCase().contains(q);
    }).toList();

    list.sort((a, b) {
      final aLinked = a.peerId == widget.currentDiscussionPeerId;
      final bLinked = b.peerId == widget.currentDiscussionPeerId;
      if (aLinked != bLinked) {
        return aLinked ? -1 : 1;
      }
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final groups = _mergedCandidates();
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Link Discussion Group',
      fontFamily: widget.fontFamily,
      width: 440,
      maxHeight: 560,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: ExteraSearchBar(
              controller: _searchCtrl,
              palette: p,
              fontFamily: widget.fontFamily,
              hintText: 'Search groups & forums',
              onChanged: _onQueryChanged,
              onClear: () => _onQueryChanged(''),
            ),
          ),
          if (widget.currentDiscussionPeerId != 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: ExteraDangerButton(
                palette: p,
                fontFamily: widget.fontFamily,
                height: 38,
                label: 'Unlink Current Group',
                icon: 'delete',
                onTap: () => Navigator.of(context).pop(0),
              ),
            ),
          Expanded(
            child: _loading && groups.isEmpty
                ? Center(
                    child: ExteraM3Loader(
                      color: p.accent,
                      size: 28,
                      enabled: widget.config.newLoadingStyle,
                    ),
                  )
                : groups.isEmpty
                    ? _AdminEmptyState(
                        palette: p,
                        icon: 'group',
                        message: _error.isNotEmpty
                            ? 'Could not load groups ($_error).'
                            : 'No eligible groups or forums found.',
                        fontFamily: widget.fontFamily,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                        itemCount: groups.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, idx) {
                          final g = groups[idx];
                          final isLinked =
                              g.peerId == widget.currentDiscussionPeerId;
                          final subtitleParts = <String>[
                            if (g.isForum)
                              'Forum'
                            else if (g.isMegagroup)
                              'Supergroup'
                            else
                              'Group',
                            if (g.username.isNotEmpty) '@${g.username}',
                            if (g.membersCount > 0)
                              '${formatGroupedInt(g.membersCount)} members',
                          ];
                          return MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => Navigator.of(context).pop(g.peerId),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      isLinked ? p.accentSoft : p.settingsCard,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    PeerAvatar(
                                      size: 36,
                                      colorIndex: g.colorIndex,
                                      initials: g.initials,
                                      avatarCorners:
                                          widget.config.avatarCorners,
                                      store: widget.store,
                                      peerId: g.peerId,
                                      hasAvatar: g.hasAvatar,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            g.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 13.6,
                                              fontWeight: FontWeight.w500,
                                              fontFamily: widget.fontFamily,
                                            ),
                                          ),
                                          if (subtitleParts.isNotEmpty)
                                            Text(
                                              subtitleParts.join(' · '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11.8,
                                                fontFamily: widget.fontFamily,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (isLinked)
                                      SolarIcon(
                                        'check',
                                        size: 16,
                                        color: p.accent,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _ParticipantRow extends StatelessWidget {
  const _ParticipantRow({
    required this.item,
    required this.admin,
    required this.filter,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.onPromote,
    required this.onEditAdmin,
    required this.onRestrict,
    required this.onDemote,
    required this.onKick,
    required this.onBan,
    required this.onUnban,
  });

  final ChatParticipantItem item;
  final ChatAdminState admin;
  final String filter;
  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onPromote;
  final VoidCallback onEditAdmin;
  final VoidCallback onRestrict;
  final VoidCallback onDemote;
  final VoidCallback onKick;
  final VoidCallback onBan;
  final VoidCallback onUnban;

  ({String label, Color fg, Color bg})? _roleBadge(ExteraPalette p) {
    if (item.role == 'creator') {
      return (
        label: item.rank.isNotEmpty ? item.rank : 'Creator',
        fg: p.accent,
        bg: p.accent.withValues(alpha: 0.15),
      );
    }
    if (item.role == 'admin') {
      return (
        label: item.rank.isNotEmpty ? item.rank : 'Admin',
        fg: p.accent,
        bg: p.accent.withValues(alpha: 0.14),
      );
    }
    if (item.role == 'banned') {
      return (
        label: 'Banned',
        fg: p.danger,
        bg: p.danger.withValues(alpha: 0.14),
      );
    }
    if (item.role == 'restricted') {
      return (
        label: 'Restricted',
        fg: p.danger,
        bg: p.danger.withValues(alpha: 0.12),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final config = store.config;
    final isSelf = item.peerId == store.session.selfId;
    final isCreator = item.role == 'creator';
    final isAdmin = item.role == 'admin';
    final canActOnTarget = !isSelf && !isCreator;
    final canEditRole =
        canActOnTarget && admin.canManageAdmins && (!isAdmin || item.canBeEdited);
    final canModerate =
        canActOnTarget && admin.canBanUsers && (!isAdmin || item.canBeEdited);

    final badge = _roleBadge(p);
    final actions = <Widget>[];

    if (filter == 'banned') {
      if (canActOnTarget && admin.canBanUsers) {
        actions.add(
          _CompactActionPill(
            palette: p,
            label: 'Unban',
            fontFamily: fontFamily,
            onTap: onUnban,
          ),
        );
      }
    } else if (filter == 'admins') {
      if (canEditRole && isAdmin) {
        if (!admin.isBasicGroup) {
          actions.add(
            _CompactIconAction(
              palette: p,
              icon: 'edit',
              tooltip: 'Edit Admin Rights & Title',
              onTap: onEditAdmin,
            ),
          );
        }
        actions.add(
          _CompactActionPill(
            palette: p,
            label: 'Demote',
            danger: true,
            fontFamily: fontFamily,
            onTap: onDemote,
          ),
        );
      }
    } else {
      if (canEditRole) {
        if (isAdmin) {
          if (!admin.isBasicGroup) {
            actions.add(
              _CompactIconAction(
                palette: p,
                icon: 'edit',
                tooltip: 'Edit Admin Rights & Title',
                onTap: onEditAdmin,
              ),
            );
          }
          actions.add(
            _CompactActionPill(
              palette: p,
              label: 'Demote',
              fontFamily: fontFamily,
              onTap: onDemote,
            ),
          );
        } else {
          actions.add(
            _CompactActionPill(
              palette: p,
              label: 'Promote',
              fontFamily: fontFamily,
              onTap: onPromote,
            ),
          );
        }
      }
      if (canModerate) {
        if (!admin.isBasicGroup && !admin.isChannel && !isAdmin) {
          actions.add(
            _CompactActionPill(
              palette: p,
              label: filter == 'restricted' ? 'Permissions' : 'Restrict',
              fontFamily: fontFamily,
              onTap: onRestrict,
            ),
          );
        }
        actions.add(
          _CompactActionPill(
            palette: p,
            label: 'Remove',
            tooltip: admin.isChannel
                ? 'Remove subscriber (can rejoin)'
                : 'Remove from group (can rejoin)',
            danger: true,
            fontFamily: fontFamily,
            onTap: onKick,
          ),
        );
        if (!admin.isBasicGroup) {
          actions.add(
            _CompactActionPill(
              palette: p,
              label: 'Ban',
              tooltip: 'Ban user permanently',
              danger: true,
              fontFamily: fontFamily,
              onTap: onBan,
            ),
          );
        }
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: MouseRegion(
              cursor: item.peerId != 0
                  ? SystemMouseCursors.click
                  : MouseCursor.defer,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: item.peerId != 0
                    ? () => showPeerProfileModal(
                          context,
                          store,
                          peerId: item.peerId,
                        )
                    : null,
                child: Row(
                  children: <Widget>[
                    PeerAvatar(
                      size: 38,
                      colorIndex: item.colorIndex,
                      initials: item.initials,
                      avatarCorners: config.avatarCorners,
                      store: store,
                      peerId: item.peerId,
                      hasAvatar: item.hasAvatar,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  item.name.isNotEmpty
                                      ? item.name
                                      : 'User ${item.peerId}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13.8,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              if (badge != null) ...<Widget>[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badge.bg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    badge.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: badge.fg,
                                      fontSize: 10.8,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (item.username.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 1),
                            Text(
                              '@${item.username}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (actions.isNotEmpty) ...<Widget>[
            const SizedBox(width: 8),
            Wrap(
              spacing: 5,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

class _JoinRequestRow extends StatelessWidget {
  const _JoinRequestRow({
    required this.item,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.onApprove,
    required this.onDecline,
  });

  final JoinRequestItem item;
  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onApprove;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: MouseRegion(
              cursor: item.userId != 0
                  ? SystemMouseCursors.click
                  : MouseCursor.defer,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: item.userId != 0
                    ? () => showPeerProfileModal(
                          context,
                          store,
                          peerId: item.userId,
                        )
                    : null,
                child: Row(
                  children: <Widget>[
                    PeerAvatar(
                      size: 38,
                      colorIndex: item.colorIndex,
                      initials: item.initials,
                      avatarCorners: store.config.avatarCorners,
                      store: store,
                      peerId: item.userId,
                      hasAvatar: item.hasAvatar,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.name.isNotEmpty
                                ? item.name
                                : 'User ${item.userId}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.8,
                              fontWeight: FontWeight.w500,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          if (item.username.isNotEmpty)
                            Text(
                              '@${item.username}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 11.8,
                                fontFamily: fontFamily,
                              ),
                            ),
                          if (item.bio.isNotEmpty)
                            Text(
                              item.bio,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.8,
                                fontFamily: fontFamily,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _CompactActionPill(
            palette: p,
            label: 'Approve',
            icon: 'check',
            fontFamily: fontFamily,
            onTap: onApprove,
          ),
          const SizedBox(width: 5),
          _CompactActionPill(
            palette: p,
            label: 'Decline',
            icon: 'close',
            danger: true,
            fontFamily: fontFamily,
            onTap: onDecline,
          ),
        ],
      ),
    );
  }
}

class _AdminLogRow extends StatelessWidget {
  const _AdminLogRow({
    required this.event,
    required this.palette,
    required this.fontFamily,
  });

  final AdminLogEventItem event;
  final ExteraPalette palette;
  final String? fontFamily;

  String _formatDate(int sec) {
    if (sec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(sec * 1000).toLocal();
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$dd.$mo $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final timeStr = _formatDate(event.date);
    final actionText =
        event.action.isNotEmpty ? event.action : 'Action';
    final isDestructive = actionText.toLowerCase().contains('delete') ||
        actionText.toLowerCase().contains('ban') ||
        actionText.toLowerCase().contains('kick') ||
        actionText.toLowerCase().contains('revoke');
    final badgeColor = isDestructive ? p.danger : p.accent;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  event.actorName.isNotEmpty
                      ? event.actorName
                      : 'Admin ${event.actorPeerId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  actionText,
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 10.8,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              if (timeStr.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                Text(
                  timeStr,
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 11.0,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ],
          ),
          if (event.summary.isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              event.summary,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 12.6,
                height: 1.32,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
          if (event.detail.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Text(
              event.detail,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 11.8,
                height: 1.3,
                fontFamily: fontFamily,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AddMembersCandidate {
  const _AddMembersCandidate({
    required this.peerId,
    required this.name,
    required this.username,
    required this.subtitle,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
  });

  final int peerId;
  final String name;
  final String username;
  final String subtitle;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

class _AddMembersDialog extends StatefulWidget {
  const _AddMembersDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.existingMemberIds,
    required this.isChannel,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final Set<int> existingMemberIds;
  final bool isChannel;

  @override
  State<_AddMembersDialog> createState() => _AddMembersDialogState();
}

class _AddMembersDialogState extends State<_AddMembersDialog> {
  final TextEditingController _search = TextEditingController();
  final Set<int> _selectedIds = <int>{};
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_AddMembersCandidate> _buildCandidates() {
    final byId = <int, _AddMembersCandidate>{};
    final selfId = widget.store.session.selfId;

    for (final c in widget.store.contacts) {
      if (c.peerId == 0 || c.peerId == selfId) {
        continue;
      }
      byId[c.peerId] = _AddMembersCandidate(
        peerId: c.peerId,
        name: c.name,
        username: c.username,
        subtitle: c.username.isNotEmpty
            ? '@${c.username}'
            : (c.onlineText.isNotEmpty ? c.onlineText : ''),
        colorIndex: c.colorIndex,
        initials: c.initials,
        hasAvatar: c.hasAvatar,
      );
    }

    for (final d in widget.store.dialogs) {
      if (d.peerId == 0 || d.peerId == selfId) {
        continue;
      }
      if (d.peerKind != 'user' && (widget.isChannel || d.peerKind != 'bot')) {
        continue;
      }
      final profile = widget.store.profileFor(d.peerId);
      final username = profile?.username ?? '';
      byId.putIfAbsent(
        d.peerId,
        () => _AddMembersCandidate(
          peerId: d.peerId,
          name: d.title,
          username: username,
          subtitle: username.isNotEmpty ? '@$username' : '',
          colorIndex: d.colorIndex,
          initials: d.initials,
          hasAvatar: d.hasAvatar,
        ),
      );
    }

    final q = _query.trim().toLowerCase();
    final items = byId.values.where((c) {
      if (q.isEmpty) {
        return true;
      }
      return c.name.toLowerCase().contains(q) ||
          c.username.toLowerCase().contains(q);
    }).toList();

    items.sort((a, b) {
      final aExisting = widget.existingMemberIds.contains(a.peerId);
      final bExisting = widget.existingMemberIds.contains(b.peerId);
      if (aExisting != bExisting) {
        return aExisting ? 1 : -1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final candidates = _buildCandidates();
        return ExteraDialogShell(
          palette: p,
          config: widget.config,
          title: widget.isChannel ? 'Add Subscribers' : 'Add Members',
          fontFamily: widget.fontFamily,
          width: 440,
          maxHeight: 560,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: ExteraSearchBar(
                  controller: _search,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  hintText: 'Search contacts & chats',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Expanded(
                child: candidates.isEmpty
                    ? _AdminEmptyState(
                        palette: p,
                        icon: 'contacts',
                        message: 'No matching users found.',
                        fontFamily: widget.fontFamily,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                        itemCount: candidates.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final c = candidates[index];
                          final alreadyInChat =
                              widget.existingMemberIds.contains(c.peerId);
                          final selected = _selectedIds.contains(c.peerId);
                          return Opacity(
                            opacity: alreadyInChat ? 0.55 : 1.0,
                            child: ExteraSettingsRow(
                              palette: p,
                              fontFamily: widget.fontFamily,
                              minHeight: 54,
                              leading: PeerAvatar(
                                size: 36,
                                colorIndex: c.colorIndex,
                                initials: c.initials,
                                avatarCorners: widget.config.avatarCorners,
                                store: widget.store,
                                peerId: c.peerId,
                                hasAvatar: c.hasAvatar,
                              ),
                              title: c.name.isNotEmpty
                                  ? c.name
                                  : 'User ${c.peerId}',
                              subtitle: alreadyInChat
                                  ? 'Already in chat'
                                  : (c.subtitle.isNotEmpty ? c.subtitle : null),
                              trailing: alreadyInChat
                                  ? null
                                  : (selected
                                      ? SolarIcon(
                                          'check_circle',
                                          size: 20,
                                          color: p.accent,
                                        )
                                      : Container(
                                          width: 18,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: p.iconSecondary
                                                  .withValues(alpha: 0.6),
                                              width: 1.5,
                                            ),
                                          ),
                                        )),
                              onTap: alreadyInChat
                                  ? null
                                  : () => setState(() {
                                        if (selected) {
                                          _selectedIds.remove(c.peerId);
                                        } else {
                                          _selectedIds.add(c.peerId);
                                        }
                                      }),
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        label: 'Cancel',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        icon: 'add',
                        label: _selectedIds.isEmpty
                            ? 'Add'
                            : 'Add (${formatGroupedInt(_selectedIds.length)})',
                        onTap: _selectedIds.isEmpty
                            ? null
                            : () => Navigator.of(context)
                                .pop(_selectedIds.toList(growable: false)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ContactPickDialog extends StatefulWidget {
  const _ContactPickDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.title,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String title;

  @override
  State<_ContactPickDialog> createState() => _ContactPickDialogState();
}

class _ContactPickDialogState extends State<_ContactPickDialog> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final q = _query.trim().toLowerCase();
        final contacts = widget.store.contacts.where((c) {
          if (q.isEmpty) return true;
          return c.name.toLowerCase().contains(q) ||
              c.username.toLowerCase().contains(q);
        }).toList(growable: false);
        return ExteraDialogShell(
          palette: p,
          config: widget.config,
          title: widget.title,
          fontFamily: widget.fontFamily,
          width: 420,
          maxHeight: 520,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: ExteraSearchBar(
                  controller: _search,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  hintText: 'Search contacts',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Expanded(
                child: contacts.isEmpty
                    ? _AdminEmptyState(
                        palette: p,
                        icon: 'contacts',
                        message: 'No matching contacts.',
                        fontFamily: widget.fontFamily,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        itemCount: contacts.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final c = contacts[index];
                          return ExteraSettingsRow(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            minHeight: 54,
                            leading: PeerAvatar(
                              size: 36,
                              colorIndex: c.colorIndex,
                              initials: c.initials,
                              avatarCorners: widget.config.avatarCorners,
                              store: widget.store,
                              peerId: c.peerId,
                              hasAvatar: c.hasAvatar,
                            ),
                            title: c.name,
                            subtitle: c.username.isNotEmpty
                                ? '@${c.username}'
                                : (c.onlineText.isNotEmpty
                                    ? c.onlineText
                                    : null),
                            onTap: () => Navigator.of(context).pop(c),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InviteLinkCard extends StatelessWidget {
  const _InviteLinkCard({
    required this.item,
    required this.palette,
    required this.fontFamily,
    required this.onCopy,
    this.onQr,
    this.onEdit,
    this.onRevoke,
    this.onDelete,
  });

  final InviteLinkItem item;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onCopy;
  final VoidCallback? onQr;
  final VoidCallback? onEdit;
  final VoidCallback? onRevoke;
  final VoidCallback? onDelete;

  String _formatExpire(int expireSec) {
    if (expireSec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(expireSec * 1000).toLocal();
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return 'Exp $dd.$mo $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final usageText = item.usageLimit > 0
        ? '${formatGroupedInt(item.usage)} / ${formatGroupedInt(item.usageLimit)} joined'
        : '${formatGroupedInt(item.usage)} joined';
    final statusParts = <String>[usageText];
    if (item.permanent) {
      statusParts.add('Primary');
    }
    if (item.requestApproval) {
      statusParts.add('Approval');
    }
    if (item.expireDate > 0) {
      statusParts.add(_formatExpire(item.expireDate));
    }
    if (item.revoked) {
      statusParts.add('Revoked');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: (item.revoked ? p.danger : p.accent)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  'link',
                  size: 17,
                  color: item.revoked ? p.danger : p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.label.isNotEmpty ? item.label : item.link,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: item.revoked ? p.textSecondary : p.textPrimary,
                        fontSize: 13.6,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (item.label.isNotEmpty)
                      Text(
                        item.link,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.8,
                          fontFamily: fontFamily,
                        ),
                      ),
                    const SizedBox(height: 1),
                    Text(
                      statusParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: item.revoked ? p.danger : p.textSecondary,
                        fontSize: 11.8,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              _CompactActionPill(
                palette: p,
                label: 'Copy',
                icon: 'copy',
                fontFamily: fontFamily,
                onTap: onCopy,
              ),
              if (onQr != null) ...<Widget>[
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'QR',
                  icon: 'qr',
                  fontFamily: fontFamily,
                  onTap: onQr!,
                ),
              ],
              if (onEdit != null) ...<Widget>[
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'Edit',
                  icon: 'edit',
                  fontFamily: fontFamily,
                  onTap: onEdit!,
                ),
              ],
              if (onRevoke != null) ...<Widget>[
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'Revoke',
                  danger: true,
                  fontFamily: fontFamily,
                  onTap: onRevoke!,
                ),
              ],
              if (onDelete != null) ...<Widget>[
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'Delete',
                  icon: 'delete',
                  danger: true,
                  fontFamily: fontFamily,
                  onTap: onDelete!,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactActionPill extends StatefulWidget {
  const _CompactActionPill({
    required this.palette,
    required this.label,
    required this.onTap,
    this.icon,
    this.tooltip,
    this.danger = false,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final String label;
  final String? icon;
  final String? tooltip;
  final bool danger;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_CompactActionPill> createState() => _CompactActionPillState();
}

class _CompactActionPillState extends State<_CompactActionPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = widget.danger ? p.danger : p.accent;
    final bg = fg.withValues(alpha: _hovered ? 0.22 : 0.13);
    final pill = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (widget.icon != null) ...<Widget>[
                SolarIcon(widget.icon!, size: 13.5, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.0,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(message: widget.tooltip!, child: pill);
    }
    return pill;
  }
}

class _CompactIconAction extends StatefulWidget {
  const _CompactIconAction({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_CompactIconAction> createState() => _CompactIconActionState();
}

class _CompactIconActionState extends State<_CompactIconAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: _hovered ? 0.22 : 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: 14.5, color: p.accent),
          ),
        ),
      ),
    );
  }
}

class _AdminEmptyState extends StatelessWidget {
  const _AdminEmptyState({
    required this.palette,
    required this.icon,
    required this.message,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final String icon;
  final String message;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: palette.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: SolarIcon(icon, size: 22, color: palette.accent),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13.4,
                height: 1.35,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
