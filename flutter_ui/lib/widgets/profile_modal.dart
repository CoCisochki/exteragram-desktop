import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/native_bridge.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../services/extera_badges_service.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_custom_emoji.dart';
import 'animated_media_frame.dart';
import 'apple_emoji_atlas.dart';
import 'boosts_modal.dart';
import 'channel_stats_modal.dart';
import 'chat_admin_modal.dart';
import 'chat_export_modal.dart';
import 'emoji_status_picker.dart';
import 'extera_m3_controls.dart';
import 'extera_settings_modal.dart';
import 'gift_visual_helpers.dart';
import 'glass_surface.dart';
import 'media_viewer_dialog.dart';
import 'peer_avatar.dart';
import 'peer_badges_row.dart';
import 'qr_code_modal.dart';
import 'secret_chats/secret_chats_modal.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';
import 'star_gift_detail_modal.dart';
import 'star_gift_shop_modal.dart';
import 'story_composer_modal.dart';
import 'story_viewer_dialog.dart';
import 'wallet_modal.dart';

part 'profile_parts/profile_action_and_tab_widgets.dart';
part 'profile_parts/profile_anchored_popups.dart';
part 'profile_parts/profile_avatar_gallery.dart';
part 'profile_parts/profile_cards.dart';
part 'profile_parts/profile_format_and_mute.dart';
part 'profile_parts/profile_gift_collections.dart';
part 'profile_parts/profile_gift_tiles.dart';
part 'profile_parts/profile_hero_decorations.dart';
part 'profile_parts/profile_identity_dialogs.dart';
part 'profile_parts/profile_info_rows.dart';
part 'profile_parts/profile_media_list_rows.dart';
part 'profile_parts/profile_modal_actions_builder.dart';
part 'profile_parts/profile_modal_content.dart';
part 'profile_parts/profile_modal_hero_chrome.dart';
part 'profile_parts/profile_modal_hero_sliver.dart';
part 'profile_parts/profile_modal_info_sections.dart';
part 'profile_parts/profile_modal_state_actions.dart';
part 'profile_parts/profile_modal_tab_body.dart';
part 'profile_parts/profile_peer_dialogs.dart';
part 'profile_parts/profile_saved_music.dart';
part 'profile_parts/profile_secondary_cards.dart';

typedef _ResolvedProfileData = ({
  PeerInfo? info,
  DialogItem? dialog,
  String title,
  String username,
  String phone,
  String about,
  String subtitle,
  String peerKind,
  int colorIndex,
  String initials,
  bool hasAvatar,
  bool isVerified,
  bool isPremium,
  bool isScam,
  bool isFake,
  int emojiStatusDocId,
  int wornCollectibleId,
  String wornCollectibleSlug,
  String wornCollectibleTitle,
  int wornCollectibleDocId,
  int wornCollectiblePatternDocId,
  int wornCollectibleCenterColor,
  int wornCollectibleEdgeColor,
  int wornCollectiblePatternColor,
  int wornCollectibleTextColor,
  bool isMuted,
  bool isSelf,
  int membersCount,
  String birthday,
  int muteUntil,
  bool silentPosts,
  int soundId,
  int personalChannelId,
  String personalChannelTitle,
  int accentColorIndex,
  int profileColorIndex,
  String displayId,
});

typedef _ProfileTabEntry = ({_ProfileTab tab, String label});

typedef _ProfileActionItem = ({
  GlobalKey? key,
  String icon,
  String label,
  bool active,
  VoidCallback onTap,
});

typedef _ProfileOverflowItem = ({
  String icon,
  String label,
  bool destructive,
  bool trailingChevron,
  VoidCallback onTap,
});

Future<void> showPeerProfileModal(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  String? initialTab,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close profile',
    barrierColor: Colors.black.withValues(alpha: 0.54),
    builder: (dialogCtx) => _PeerProfileModal(
      store: store,
      peerId: peerId,
      initialTab: initialTab,
    ),
  );
}

enum _ProfileTab {
  posts,
  archivedPosts,
  members,
  media,
  files,
  links,
  music,
  voice,
  gifs,
  gifts,
  groups,
}

enum _CopyField { username, phone, bio, peerId, location }

class _PeerProfileModal extends StatefulWidget {
  const _PeerProfileModal({
    required this.store,
    required this.peerId,
    this.initialTab,
  });

  final ChatStore store;
  final int peerId;
  final String? initialTab;

  @override
  State<_PeerProfileModal> createState() => _PeerProfileModalState();
}

class _PeerProfileModalState extends State<_PeerProfileModal> {
  final ScrollController _scrollCtrl = ScrollController();
  final ValueNotifier<double> _collapseProgressNotifier =
      ValueNotifier<double>(0.0);
  final Set<String> _requestedMedia = <String>{};
  final Map<int, bool> _blockedOverrides = <int, bool>{};

  _ProfileTab _activeTab = _ProfileTab.media;
  int _tabSwitchDir = 1;
  int _selectedCollectionId = 0;
  _CopyField? _copiedField;
  Timer? _copyTimer;
  Timer? _muteTickTimer;
  double _lastHeroHeight = 296.0;
  bool _revealPhone = false;
  bool _revealId = false;
  bool _commonGroupsLoaded = false;
  bool _adminLoaded = false;
  bool _participantsLoaded = false;
  bool _similarLoaded = false;
  bool _storiesLoaded = false;
  bool _archiveLoaded = false;
  bool _userPickedTab = false;
  bool _moreMenuOpen = false;
  bool _avatarExpanded = false;
  final GlobalKey _mutePillKey = GlobalKey();
  final GlobalKey _heroStackKey = GlobalKey();
  final GlobalKey _nameBadgesKey = GlobalKey();
  final GlobalKey _statusBadgeKey = GlobalKey();
  final GlobalKey _bioRowKey = GlobalKey();
  final GlobalKey _phoneRowKey = GlobalKey();
  final GlobalKey _regDateKey = GlobalKey();
  int _avatarPickSeq = 0;
  StreamSubscription<BridgeJsonEvent>? _avatarPickSub;
  VoidCallback? _previousBackHandler;

  int get _targetPeerId =>
      widget.peerId != 0 ? widget.peerId : widget.store.session.selfId;

  @override
  void initState() {
    super.initState();
    switch (widget.initialTab) {
      case 'posts':
        _activeTab = _ProfileTab.posts;
        _userPickedTab = true;
      case 'archived_posts':
        _activeTab = _ProfileTab.archivedPosts;
        _userPickedTab = true;
      case 'gifts':
        _activeTab = _ProfileTab.gifts;
        _userPickedTab = true;
      case 'groups':
        _activeTab = _ProfileTab.groups;
        _userPickedTab = true;
      case 'members':
        _activeTab = _ProfileTab.members;
        _userPickedTab = true;
      case 'media':
        _activeTab = _ProfileTab.media;
        _userPickedTab = true;
      case 'music':
        _activeTab = _ProfileTab.music;
        _userPickedTab = true;
      case 'gifs':
        _activeTab = _ProfileTab.gifs;
        _userPickedTab = true;
    }
    _scrollCtrl.addListener(_onScroll);
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    _previousBackHandler = widget.store.activeModalBackHandler;
    widget.store.activeModalBackHandler = _handleBack;
    _loadInitialData();
  }

  void _setState(VoidCallback fn) => setState(fn);

  @override
  void dispose() {
    _copyTimer?.cancel();
    _muteTickTimer?.cancel();
    _avatarPickSub?.cancel();
    if (widget.store.activeModalBackHandler == _handleBack) {
      widget.store.activeModalBackHandler = _previousBackHandler;
    }
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _collapseProgressNotifier.dispose();
    super.dispose();
  }

  static String _initials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return '?';
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first.characters.first.toUpperCase();
    }
    return '${parts.first.characters.first}${parts.last.characters.first}'
        .toUpperCase();
  }

  static String _formatCount(int count) => formatGroupedInt(count);

  static String _tabKey(_ProfileTab tab) => switch (tab) {
        _ProfileTab.posts => 'posts',
        _ProfileTab.archivedPosts => 'archived_posts',
        _ProfileTab.members => 'members',
        _ProfileTab.media => 'media',
        _ProfileTab.files => 'files',
        _ProfileTab.links => 'links',
        _ProfileTab.music => 'music',
        _ProfileTab.voice => 'voice',
        _ProfileTab.gifs => 'gifs',
        _ProfileTab.gifts => 'gifts',
        _ProfileTab.groups => 'groups',
      };

  static String _formatTon(int nano) {
    if (nano <= 0) {
      return '0';
    }
    final whole = nano ~/ 1000000000;
    final frac = nano % 1000000000;
    if (frac == 0) {
      return '$whole';
    }
    var fracStr = frac.toString().padLeft(9, '0').substring(0, 3);
    fracStr = fracStr.replaceFirst(RegExp(r'0+$'), '');
    return fracStr.isEmpty ? '$whole' : '$whole.$fracStr';
  }

  @override
  Widget build(BuildContext context) => _buildProfileModalContent(context);
}
