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

part 'chat_admin_parts/chat_admin_constants.dart';
part 'chat_admin_parts/chat_admin_actions.dart';
part 'chat_admin_parts/chat_admin_info_tab.dart';
part 'chat_admin_parts/chat_admin_management_tabs.dart';
part 'chat_admin_parts/chat_admin_controls.dart';
part 'chat_admin_parts/chat_admin_rights_invite_dialogs.dart';
part 'chat_admin_parts/chat_admin_picker_dialogs.dart';
part 'chat_admin_parts/chat_admin_rows.dart';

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
    final eventPeerId = parseUint64Id(event.payload['peerId']);
    if (eventPeerId != 0 && eventPeerId != widget.peerId) {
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
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeOutCubic,
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      alignment: Alignment.topCenter,
                      children: <Widget>[
                        for (final prev in previousChildren)
                          IgnorePointer(child: prev),
                        if (currentChild != null) currentChild,
                      ],
                    ),
                    child: ColoredBox(
                      key: ValueKey<int>(effectiveTab),
                      color: p.settingsCanvas,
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

  void _setState(VoidCallback fn) => setState(fn);
}
