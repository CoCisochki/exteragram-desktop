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
import '../state/chat_store.dart';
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
import 'extera_m3_controls.dart';
import 'extera_settings_modal.dart';
import 'gift_visual_helpers.dart';
import 'glass_surface.dart';
import 'media_viewer_dialog.dart';
import 'peer_avatar.dart';
import 'peer_badges_row.dart';
import 'qr_code_modal.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';
import 'star_gift_detail_modal.dart';
import 'star_gift_shop_modal.dart';
import 'story_composer_modal.dart';
import 'story_viewer_dialog.dart';
import 'wallet_modal.dart';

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

  void _loadInitialData() {
    final pid = _targetPeerId;
    if (pid == 0) {
      return;
    }
    widget.store.loadProfileInfo(pid);
    widget.store.loadStarGifts(peerId: pid);
    widget.store.starGiftCollectionsAction(<String, dynamic>{
      'action': 'load',
      'peerId': pid.toString(),
    });
    _requestedMedia.add('media');
    widget.store.loadSharedMedia(pid, 'media');

    final resolved = _resolveProfileData();
    final info = resolved.info;
    final isSelf = pid == widget.store.session.selfId || (info?.isSelf ?? false);
    if (isSelf) {
      widget.store.loadWalletState();
      _storiesLoaded = true;
      _archiveLoaded = true;
      widget.store.openPeerStories(pid);
      widget.store.loadStoryArchive(pid);
      if (!_userPickedTab) {
        _activeTab = _ProfileTab.posts;
      }
    }
    final kind = resolved.peerKind;
    if (kind == 'group' || kind == 'channel') {
      _adminLoaded = true;
      widget.store.loadChatAdmin(pid);
      if (kind == 'channel') {
        _similarLoaded = true;
        widget.store.loadSimilarChannels(pid);
      }
      if (kind == 'group') {
        if (!_userPickedTab) {
          _activeTab = _ProfileTab.members;
        }
        _participantsLoaded = true;
        widget.store.loadChatParticipants(pid, 'recent');
      }
    }
    if (!isSelf && kind != 'channel' && kind != 'group') {
      _commonGroupsLoaded = true;
      widget.store.loadCommonGroups(pid);
      _storiesLoaded = true;
      widget.store.openPeerStories(pid);
    }
  }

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

  void _onScroll() {
    if (!_scrollCtrl.hasClients) {
      return;
    }
    if (_avatarExpanded && _scrollCtrl.offset > 28.0) {
      setState(() => _avatarExpanded = false);
    }
    final span = math.max(1.0, _lastHeroHeight - 58.0);
    final next = (_scrollCtrl.offset / span).clamp(0.0, 1.0);
    if ((next - _collapseProgressNotifier.value).abs() >= 0.002) {
      _collapseProgressNotifier.value = next;
    }
  }

  String _collapsedTabSubtitle(
    ChatStore store,
    int pid, {
    required bool isSelf,
    required int membersCount,
    required int giftsCount,
    required int commonGroupsCount,
  }) {
    switch (_activeTab) {
      case _ProfileTab.posts:
        final n = store.peerStoriesFor(pid).isNotEmpty
            ? store.peerStoriesFor(pid).length
            : (isSelf ? store.storySavedProfile.length : 0);
        return '$n ${n == 1 ? 'post' : 'posts'}';
      case _ProfileTab.archivedPosts:
        final n = store.storyArchive.length;
        return '$n ${n == 1 ? 'archived post' : 'archived posts'}';
      case _ProfileTab.members:
        final pCount = store.chatParticipantsFor(pid, 'recent').length;
        final n = math.max(0, pCount > 0 ? pCount : membersCount);
        return '${formatGroupedInt(n)} ${n == 1 ? 'member' : 'members'}';
      case _ProfileTab.media:
        final n = store.sharedMediaFor(pid, 'media').length;
        return '${formatGroupedInt(n)} media';
      case _ProfileTab.files:
        final n = store.sharedMediaFor(pid, 'files').length;
        return '${formatGroupedInt(n)} ${n == 1 ? 'file' : 'files'}';
      case _ProfileTab.links:
        final n = store.sharedMediaFor(pid, 'links').length;
        return '${formatGroupedInt(n)} ${n == 1 ? 'link' : 'links'}';
      case _ProfileTab.music:
        final n = store.sharedMediaFor(pid, 'music').length;
        return '${formatGroupedInt(n)} music';
      case _ProfileTab.voice:
        final n = store.sharedMediaFor(pid, 'voice').length;
        return '${formatGroupedInt(n)} voice';
      case _ProfileTab.gifs:
        final n = store.sharedMediaFor(pid, 'gifs').length;
        return '${formatGroupedInt(n)} ${n == 1 ? 'GIF' : 'GIFs'}';
      case _ProfileTab.gifts:
        final safeGifts = math.max(0, giftsCount);
        return '${formatGroupedInt(safeGifts)} ${safeGifts == 1 ? 'gift' : 'gifts'}';
      case _ProfileTab.groups:
        final safeGroups = math.max(0, commonGroupsCount);
        return '${formatGroupedInt(safeGroups)} ${safeGroups == 1 ? 'group' : 'groups'}';
    }
  }

  void _handleBack() {
    if (!mounted) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) {
      return;
    }
    Navigator.of(context).pop();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) {
      return false;
    }
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return false;
    }
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) {
      return false;
    }
    Navigator.of(context).pop();
    return true;
  }

  ({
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
  }) _resolveProfileData() {
    final store = widget.store;
    final pid = _targetPeerId;
    final self = store.session;
    final info = store.profileFor(pid) ??
        (store.peerInfo?.peerId == pid ? store.peerInfo : null);
    DialogItem? dialog;
    for (final d in store.dialogs) {
      if (d.peerId == pid) {
        dialog = d;
        break;
      }
    }
    final isSelf = (info?.isSelf ?? false) || (pid != 0 && pid == self.selfId);
    final title = (info != null && info.title.trim().isNotEmpty)
        ? info.title.trim()
        : (dialog != null && dialog.title.trim().isNotEmpty)
            ? dialog.title.trim()
            : (isSelf && self.selfName.trim().isNotEmpty)
                ? self.selfName.trim()
                : 'Profile';
    final rawUsername = (info != null && info.username.trim().isNotEmpty)
        ? info.username.trim()
        : (isSelf ? self.selfUsername.trim() : '');
    final username = rawUsername.replaceFirst(RegExp(r'^@+'), '');
    final rawPhone = (info != null && info.phone.trim().isNotEmpty)
        ? info.phone.trim()
        : (isSelf ? self.selfPhone.trim() : '');
    final phone = rawPhone.isEmpty
        ? ''
        : (rawPhone.startsWith('+') ? rawPhone : '+$rawPhone');
    final about = info?.about.trim() ?? '';
    final peerKind = info?.peerKind ?? dialog?.peerKind ?? 'user';
    final colorIndex = info?.colorIndex ??
        dialog?.colorIndex ??
        (isSelf ? self.selfColorIndex : 0);
    final initials = (info != null && info.initials.isNotEmpty)
        ? info.initials
        : (dialog != null && dialog.initials.isNotEmpty)
            ? dialog.initials
            : _initials(title);
    final hasAvatar = info?.hasAvatar ?? dialog?.hasAvatar ?? (pid != 0);
    final isVerified = info?.isVerified ?? dialog?.isVerified ?? false;
    final isPremium =
        info?.isPremium ?? (isSelf ? store.premiumStars.isPremium : false);
    final isScam = info?.isScam ?? dialog?.isScam ?? false;
    final isFake = info?.isFake ?? dialog?.isFake ?? false;
    final emojiStatusDocId = info?.emojiStatusDocId ??
        dialog?.emojiStatusDocId ??
        0;
    final wornCollectibleId = info?.wornCollectibleId ?? 0;
    final wornCollectibleSlug = info?.wornCollectibleSlug ?? '';
    final wornCollectibleTitle = info?.wornCollectibleTitle ?? '';
    final wornCollectibleDocId = info?.wornCollectibleDocId ?? 0;
    final wornCollectiblePatternDocId = info?.wornCollectiblePatternDocId ?? 0;
    final wornCollectibleCenterColor = info?.wornCollectibleCenterColor ?? 0;
    final wornCollectibleEdgeColor = info?.wornCollectibleEdgeColor ?? 0;
    final wornCollectiblePatternColor = info?.wornCollectiblePatternColor ?? 0;
    final wornCollectibleTextColor = info?.wornCollectibleTextColor ?? 0;
    final isMuted = info?.isMuted ?? dialog?.isMuted ?? false;
    final membersCount = math.max(0, info?.membersCount ?? 0);
    final birthday = formatPeerBirthday(info);
    final muteUntil = info?.muteUntil ?? 0;
    final silentPosts = info?.silentPosts ?? false;
    final soundId = info?.soundId ?? 0;
    final personalChannelId = info?.personalChannelId ?? 0;
    final personalChannelTitle = info?.personalChannelTitle.trim() ?? '';
    final accentColorIndex = info?.accentColorIndex ?? -1;
    final profileColorIndex = info?.profileColorIndex ?? -1;
    final displayId = (info != null && info.botApiId.isNotEmpty)
        ? info.botApiId
        : (info != null && info.bareId.isNotEmpty)
            ? info.bareId
            : (pid != 0 ? '$pid' : '');

    return (
      info: info,
      dialog: dialog,
      title: title,
      username: username,
      phone: phone,
      about: about,
      subtitle: info?.subtitle ?? '',
      peerKind: peerKind,
      colorIndex: colorIndex,
      initials: initials,
      hasAvatar: hasAvatar,
      isVerified: isVerified,
      isPremium: isPremium,
      isScam: isScam,
      isFake: isFake,
      emojiStatusDocId: emojiStatusDocId,
      wornCollectibleId: wornCollectibleId,
      wornCollectibleSlug: wornCollectibleSlug,
      wornCollectibleTitle: wornCollectibleTitle,
      wornCollectibleDocId: wornCollectibleDocId,
      wornCollectiblePatternDocId: wornCollectiblePatternDocId,
      wornCollectibleCenterColor: wornCollectibleCenterColor,
      wornCollectibleEdgeColor: wornCollectibleEdgeColor,
      wornCollectiblePatternColor: wornCollectiblePatternColor,
      wornCollectibleTextColor: wornCollectibleTextColor,
      isMuted: isMuted,
      isSelf: isSelf,
      membersCount: membersCount,
      birthday: birthday,
      muteUntil: muteUntil,
      silentPosts: silentPosts,
      soundId: soundId,
      personalChannelId: personalChannelId,
      personalChannelTitle: personalChannelTitle,
      accentColorIndex: accentColorIndex,
      profileColorIndex: profileColorIndex,
      displayId: displayId,
    );
  }

  void _syncMuteTicker(int muteUntil) {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final remaining = muteUntil - nowSec;
    final needsTicker = remaining > 0 && remaining <= 365 * 86400;
    if (needsTicker) {
      _muteTickTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) {
          setState(() {});
        }
      });
    } else {
      _muteTickTimer?.cancel();
      _muteTickTimer = null;
    }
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

  void _selectTab(
    _ProfileTab tab, {
    List<({_ProfileTab tab, String label})>? tabs,
  }) {
    var dir = _tabSwitchDir;
    if (tabs != null && tabs.isNotEmpty) {
      final oldIdx = tabs.indexWhere((t) => t.tab == _activeTab);
      final newIdx = tabs.indexWhere((t) => t.tab == tab);
      if (oldIdx >= 0 && newIdx >= 0 && oldIdx != newIdx) {
        dir = newIdx > oldIdx ? 1 : -1;
      }
    }
    setState(() {
      _tabSwitchDir = dir;
      _activeTab = tab;
      _userPickedTab = true;
    });
    final pid = _targetPeerId;
    if (pid == 0) {
      return;
    }
    if (tab == _ProfileTab.posts) {
      widget.store.openPeerStories(pid);
      return;
    }
    if (tab == _ProfileTab.archivedPosts) {
      widget.store.loadStoryArchive(pid);
      return;
    }
    if (tab == _ProfileTab.members) {
      widget.store.loadChatParticipants(pid, 'recent');
      return;
    }
    if (tab == _ProfileTab.gifts) {
      widget.store.loadStarGifts(peerId: pid);
      widget.store.starGiftCollectionsAction(<String, dynamic>{
        'action': 'load',
        'peerId': pid.toString(),
      });
      return;
    }
    if (tab == _ProfileTab.groups) {
      widget.store.loadCommonGroups(pid);
      return;
    }
    final key = _tabKey(tab);
    if (_requestedMedia.add(key) ||
        widget.store.sharedMediaFor(pid, key).isEmpty) {
      widget.store.loadSharedMedia(pid, key);
    }
  }

  Future<void> _copyValue(
    String value,
    _CopyField field,
    String toast,
  ) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) {
      return;
    }
    widget.store.showToast(toast);
    _copyTimer?.cancel();
    setState(() => _copiedField = field);
    _copyTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() => _copiedField = null);
      }
    });
  }

  String? _shareUrlFor({
    required int peerId,
    required String username,
    required String peerKind,
    required String bareId,
  }) {
    if (username.isNotEmpty) {
      return 'https://t.me/$username';
    }
    final resolvedBare = bareId.isNotEmpty ? bareId : '$peerId';
    if (peerKind == 'user') {
      return 'tg://user?id=$resolvedBare';
    }
    if (peerKind == 'channel' && bareId.isNotEmpty) {
      return 'https://t.me/c/$bareId';
    }
    return null;
  }

  void _openQr(
    String title,
    String username,
    int colorIndex, {
    required String peerKind,
    required String bareId,
  }) {
    final pid = _targetPeerId;
    final url = _shareUrlFor(
      peerId: pid,
      username: username,
      peerKind: peerKind,
      bareId: bareId,
    );
    if (url == null) {
      final fallbackId = bareId.isNotEmpty ? bareId : '$pid';
      _copyValue(fallbackId, _CopyField.peerId, 'Chat ID copied');
      return;
    }
    showProfileQrModal(
      context,
      widget.store,
      title: title,
      url: url,
      subtitle: username.isNotEmpty ? '@$username' : null,
      peerId: pid,
      colorIndex: colorIndex,
    );
  }

  bool _isPeerBlocked(int peerId) {
    final override = _blockedOverrides[peerId];
    if (override != null) {
      return override;
    }
    return widget.store.blockedPeers.any((b) => b.peerId == peerId);
  }

  void _togglePeerBlocked(int peerId) {
    final nextBlocked = !_isPeerBlocked(peerId);
    setState(() => _blockedOverrides[peerId] = nextBlocked);
    widget.store.setPeerBlocked(peerId, nextBlocked);
    widget.store.showToast(nextBlocked ? 'User blocked' : 'User unblocked');
  }

  void _openEditSelf() {
    final navContext = Navigator.of(context).context;
    Navigator.of(context).pop();
    showExteraSettingsModal(
      navContext,
      widget.store,
      initialPage: 'account',
    );
  }

  void _openSettingsSelf() {
    final navContext = Navigator.of(context).context;
    Navigator.of(context).pop();
    showExteraSettingsModal(navContext, widget.store);
  }

  void _pickProfilePhoto() {
    _avatarPickSub?.cancel();
    final reqId = ++_avatarPickSeq;
    _avatarPickSub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'file_picked') {
        return;
      }
      final payloadReqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
      if (payloadReqId != reqId) {
        return;
      }
      _avatarPickSub?.cancel();
      _avatarPickSub = null;
      final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
      final paths = rawPaths.whereType<String>().toList(growable: false);
      if (paths.isNotEmpty) {
        widget.store.uploadProfilePhoto(paths.first);
      }
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: true);
  }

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

  Future<void> _openAvatarGallery(
    String title,
    int colorIndex,
    String initials,
    bool hasAvatar,
    bool isSelf,
    double avatarCorners,
  ) {
    return showPeerAvatarGallery(
      context,
      widget.store,
      peerId: _targetPeerId,
      title: title,
      colorIndex: colorIndex,
      initials: initials,
      hasAvatar: hasAvatar,
      isSelf: isSelf,
      avatarCorners: avatarCorners,
    );
  }

  Future<void> _confirmAndLeaveChat(
    int pid,
    String title,
    String peerKind,
  ) async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final isChannel = peerKind == 'channel';
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      title: isChannel ? 'Leave Channel' : 'Leave Group',
      message: isChannel
          ? 'Leave "$title"?'
          : 'Leave "$title"?',
      confirmLabel: 'Leave',
      destructive: true,
      fontFamily: ff,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.deleteOrLeaveChat(pid);
    Navigator.of(context).pop();
  }

  Future<void> _openManageCollectionsModal(
    int pid,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    return showStarGiftCollectionsDialog(
      context,
      widget.store,
      peerId: pid,
      fontFamily: fontFamily,
      selectedCollectionId: _selectedCollectionId,
      onCollectionDeleted: () => setState(() => _selectedCollectionId = 0),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.store.peerInfoTick,
        widget.store.peerPhotosTick,
        widget.store.shellTick,
      ]),
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final data = _resolveProfileData();
        final pid = _targetPeerId;
        final info = data.info;

        if (!_commonGroupsLoaded &&
            info != null &&
            !info.isSelf &&
            info.peerKind == 'user') {
          _commonGroupsLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadCommonGroups(pid);
            }
          });
        }

        final gifts = store.starGiftsFor(pid);
        final commonGroups = store.commonGroupsFor(pid);
        final bareId = info?.bareId ?? '';
        final showQrButton = _shareUrlFor(
              peerId: pid,
              username: data.username,
              peerKind: data.peerKind,
              bareId: bareId,
            ) !=
            null;
        final showGiftsTab = gifts.isNotEmpty ||
            (info == null
                ? (data.peerKind == 'user' || data.peerKind == 'channel')
                : (info.giftsCount != 0 &&
                    (info.giftsCount > 0 ||
                        data.peerKind == 'user' ||
                        data.peerKind == 'channel')));
        final showGroupsTab = commonGroups.isNotEmpty ||
            (!data.isSelf &&
                data.peerKind == 'user' &&
                (info == null || info.commonGroupsCount != 0));
        final showMediaTab = store.sharedMediaFor(pid, 'media').isNotEmpty ||
            info == null ||
            info.sharedMediaCount != 0;
        final showFilesTab = store.sharedMediaFor(pid, 'files').isNotEmpty ||
            info == null ||
            info.sharedFilesCount != 0;
        final showLinksTab = store.sharedMediaFor(pid, 'links').isNotEmpty ||
            info == null ||
            info.sharedLinksCount != 0;
        final showMusicTab = store.sharedMediaFor(pid, 'music').isNotEmpty ||
            info == null ||
            info.sharedMusicCount != 0;
        final showVoiceTab = store.sharedMediaFor(pid, 'voice').isNotEmpty ||
            info == null ||
            info.sharedVoiceCount != 0;
        final showGifsTab = store.sharedMediaFor(pid, 'gifs').isNotEmpty ||
            info == null ||
            info.sharedGifsCount != 0;
        final canBlockPeer = data.peerKind == 'user' && !data.isSelf;
        final isBlocked = canBlockPeer && _isPeerBlocked(pid);

        final isGroupOrChannel =
            data.peerKind == 'group' || data.peerKind == 'channel';
        final rawAdmin = store.chatAdmin;
        final admin = (rawAdmin != null && rawAdmin.peerId == pid)
            ? rawAdmin
            : null;
        final isGroupOrChannelAdmin = admin != null &&
            (admin.canEditInfo ||
                admin.canManageAdmins ||
                admin.canBanUsers ||
                admin.canInvite);
        final showMembersTab = (data.peerKind == 'group' ||
                (data.peerKind == 'channel' &&
                    (isGroupOrChannelAdmin ||
                        (admin?.isMegagroup ?? false)))) &&
            (info == null || info.membersCount != 0);

        if (isGroupOrChannel && !_adminLoaded) {
          _adminLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadChatAdmin(pid);
            }
          });
        }
        if (data.peerKind == 'channel' && !_similarLoaded) {
          _similarLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadSimilarChannels(pid);
            }
          });
        }
        if ((data.isSelf || data.peerKind == 'user' || data.peerKind == 'channel') &&
            !_storiesLoaded) {
          _storiesLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.openPeerStories(pid);
            }
          });
        }
        if (data.isSelf && !_archiveLoaded) {
          _archiveLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadStoryArchive(pid);
            }
          });
        }
        if (showMembersTab && !_participantsLoaded) {
          _participantsLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadChatParticipants(pid, 'recent');
            }
          });
        }
        if (showMembersTab &&
            !_userPickedTab &&
            data.peerKind == 'group' &&
            _activeTab == _ProfileTab.media) {
          _activeTab = _ProfileTab.members;
        }
        if (data.isSelf && !_userPickedTab && _activeTab == _ProfileTab.media) {
          _activeTab = _ProfileTab.posts;
        }
        if (_activeTab == _ProfileTab.members && !showMembersTab) {
          _activeTab = _ProfileTab.media;
        }
        if (_activeTab == _ProfileTab.groups && !showGroupsTab) {
          _activeTab = showMembersTab ? _ProfileTab.members : _ProfileTab.media;
        }

        final showCallButtons = data.peerKind == 'user' && !data.isSelf;
        final showLineDivider = config.dividerStyle == DividerStyle.line;
        final useBlur = config.headerBlurStyle != HeaderBlurStyle.solid;
        final canEditChat = (data.info?.canEditInfo ?? false) ||
            (admin?.canEditInfo ?? false);
        final similarChannels = data.peerKind == 'channel'
            ? store.similarChannelsFor(pid)
            : const <SimilarChannelItem>[];

        // Collectible / accent radial backdrop resolution (prioritizing worn collectible)
        final giftPriority = prioritizeProfileGifts(gifts);
        final wornGift = (info != null && info.wornCollectibleFromStatus)
            ? wornCollectibleGiftFor(info)
            : null;
        final backdropGift = giftPriority.backdropGift;
        final badgeGift = wornGift ?? giftPriority.badgeGift;
        final hasWornBackdrop = data.wornCollectibleId != 0 &&
            (data.wornCollectibleCenterColor != 0 ||
                data.wornCollectibleEdgeColor != 0);
        final Color heroCenter;
        final Color heroEdge;
        final int heroPatternDocId;
        final int heroPatternColor;
        if (hasWornBackdrop) {
          final rawC = data.wornCollectibleCenterColor != 0
              ? data.wornCollectibleCenterColor
              : data.wornCollectibleEdgeColor;
          final rawE = data.wornCollectibleEdgeColor != 0
              ? data.wornCollectibleEdgeColor
              : data.wornCollectibleCenterColor;
          heroCenter = _resolveGiftColor(rawC);
          heroEdge = _resolveGiftColor(rawE);
          heroPatternDocId = data.wornCollectiblePatternDocId != 0
              ? data.wornCollectiblePatternDocId
              : (backdropGift?.patternDocId ?? 0);
          heroPatternColor = data.wornCollectiblePatternColor != 0
              ? data.wornCollectiblePatternColor
              : (backdropGift?.backdropPattern ?? 0);
        } else if (backdropGift != null) {
          final rawC = backdropGift.backdropCenterColor != 0
              ? backdropGift.backdropCenterColor
              : backdropGift.backdropCenter;
          final rawE = backdropGift.backdropEdgeColor != 0
              ? backdropGift.backdropEdgeColor
              : backdropGift.backdropEdge;
          heroCenter = _resolveGiftColor(rawC != 0 ? rawC : rawE);
          heroEdge = _resolveGiftColor(rawE != 0 ? rawE : rawC);
          heroPatternDocId = data.wornCollectiblePatternDocId != 0
              ? data.wornCollectiblePatternDocId
              : backdropGift.patternDocId;
          heroPatternColor = data.wornCollectiblePatternColor != 0
              ? data.wornCollectiblePatternColor
              : backdropGift.backdropPattern;
        } else {
          final peerTone = resolvePeerBackdropTint(
            store,
            data.info,
            data.colorIndex,
            p,
          );
          heroCenter =
              Color.lerp(peerTone, p.accent, 0.24) ?? peerTone;
          heroEdge =
              Color.lerp(peerTone, const Color(0xFF0E1722), 0.42) ?? peerTone;
          heroPatternDocId = data.wornCollectiblePatternDocId;
          heroPatternColor = data.wornCollectiblePatternColor;
        }
        final hasCollectibleHero = hasWornBackdrop || backdropGift != null;
        _syncMuteTicker(data.muteUntil);

        final floatingUniqueGifts = giftPriority.orbitingGifts
            .where((g) =>
                data.wornCollectibleId == 0 ||
                (g.uniqueId != data.wornCollectibleId &&
                    g.id != data.wornCollectibleId))
            .toList(growable: false);

        final infoRows = <Widget>[];
        if (data.phone.isNotEmpty) {
          final strictMask = config.hidePhoneNumber || config.ayuStreamerMode;
          final masked = strictMask && !_revealPhone;
          final isCopied = _copiedField == _CopyField.phone;
          final formattedPhone = formatPhoneNumber(data.phone);
          infoRows.add(
            KeyedSubtree(
              key: _phoneRowKey,
              child: ProfileHoverCopyRow(
                palette: p,
                fontFamily: fontFamily,
                title: masked ? '••••••••••' : formattedPhone,
                subtitle: masked ? 'Mobile · Tap to reveal' : 'Mobile',
                copied: isCopied,
                showCopyOnHover: !strictMask,
                onTap: () {
                  if (masked) {
                    setState(() => _revealPhone = true);
                  } else {
                    showAnchoredPhonePopup(
                      context,
                      store,
                      anchorKey: _phoneRowKey,
                      phone: formattedPhone,
                      isSelf: data.isSelf,
                      onCopy: () => _copyValue(
                        formattedPhone,
                        _CopyField.phone,
                        'Mobile copied',
                      ),
                    );
                  }
                },
                persistentTrailing: strictMask
                    ? _IconActionBtn(
                        tooltip: _revealPhone ? 'Hide mobile' : 'Reveal mobile',
                        palette: p,
                        icon: _revealPhone ? 'eye_off' : 'eye',
                        onTap: () =>
                            setState(() => _revealPhone = !_revealPhone),
                      )
                    : null,
              ),
            ),
          );
        }

        if (data.about.isNotEmpty) {
          final isCopied = _copiedField == _CopyField.bio;
          infoRows.add(
            KeyedSubtree(
              key: _bioRowKey,
              child: _ProfileBioRow(
                palette: p,
                fontFamily: fontFamily,
                value: data.about,
                label: data.peerKind == 'user' ? 'Bio' : 'About',
                copied: isCopied,
                onTap: () => showAnchoredBioPopup(
                  context,
                  store,
                  anchorKey: _bioRowKey,
                  bio: data.about,
                  isSelf: data.isSelf,
                  onCopy: () =>
                      _copyValue(data.about, _CopyField.bio, 'Bio copied'),
                ),
                onTapUsername: (username) => store.resolveUsernameInfo(username),
                onTapUrl: (url) => unawaited(
                  openExternalUrl(url).then((ok) {
                    if (!ok) {
                      Clipboard.setData(ClipboardData(text: url));
                      store.showToast('Link copied');
                    }
                  }),
                ),
              ),
            ),
          );
        }

        if (data.username.isNotEmpty) {
          final formattedUsername = '@${data.username}';
          final secondary = secondaryUsernamesFor(data.info, data.username);
          final isCopied = _copiedField == _CopyField.username;
          infoRows.add(
            ProfileUsernameRow(
              palette: p,
              fontFamily: fontFamily,
              primaryUsername: formattedUsername,
              secondaryUsernames: secondary,
              copied: isCopied,
              onTap: () => _copyValue(
                formattedUsername,
                _CopyField.username,
                'Username copied',
              ),
              onTapSecondaryUsername: (u) {
                final clean = u.replaceFirst(RegExp(r'^@+'), '');
                store.requestCollectibleInfo(pid, clean);
                showFragmentCollectibleUsernameSheet(
                  context,
                  store,
                  username: clean,
                  peerId: pid,
                  peerTitle: data.title,
                  colorIndex: data.colorIndex,
                  initials: data.initials,
                  hasAvatar: data.hasAvatar,
                );
              },
              onTapQr: !data.isSelf
                  ? () => _openQr(
                        data.title,
                        data.username,
                        data.colorIndex,
                        peerKind: data.peerKind,
                        bareId: bareId,
                      )
                  : null,
            ),
          );
        } else if (isGroupOrChannel &&
            !data.isSelf &&
            admin != null &&
            admin.inviteLinks.isNotEmpty &&
            admin.inviteLinks.first.link.trim().isNotEmpty) {
          final inviteUrl = admin.inviteLinks.first.link.trim();
          final isCopied = _copiedField == _CopyField.username;
          infoRows.add(
            ProfileHoverCopyRow(
              palette: p,
              fontFamily: fontFamily,
              title: inviteUrl,
              subtitle: 'Invite link',
              copied: isCopied,
              onTap: () => _copyValue(
                inviteUrl,
                _CopyField.username,
                'Invite link copied',
              ),
              persistentTrailing: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Tooltip(
                  message: 'QR Code',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => showProfileQrModal(
                      context,
                      store,
                      title: data.title,
                      url: inviteUrl,
                      subtitle: 'Invite link',
                      peerId: pid,
                      colorIndex: data.colorIndex,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: SolarIcon('qr', size: 22, color: p.accent),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final rawDisplayId = switch (config.showIdMode) {
          ShowIdMode.hidden => null,
          ShowIdMode.telegramApi =>
            (info != null && info.bareId.isNotEmpty)
                ? info.bareId
                : (pid != 0 ? '$pid' : ''),
          ShowIdMode.botApi => data.displayId,
        };
        if (rawDisplayId != null && rawDisplayId.isNotEmpty) {
          final maskId = config.ayuStreamerMode && !_revealId;
          final isCopied = _copiedField == _CopyField.peerId;
          final idLabel = data.peerKind == 'user' ? 'User ID' : 'Peer ID';
          final dcLoc = data.info?.dcLocation.trim() ?? '';
          final idSubtitle = maskId
              ? (dcLoc.isNotEmpty
                  ? '$dcLoc · Tap to reveal'
                  : '$idLabel · Tap to reveal')
              : (dcLoc.isNotEmpty ? dcLoc : idLabel);
          final parsedRegId =
              int.tryParse(info?.bareId.isNotEmpty == true ? info!.bareId : rawDisplayId) ??
                  0;
          infoRows.add(
            ProfileHoverCopyRow(
              palette: p,
              fontFamily: fontFamily,
              title: maskId ? '••••••••' : rawDisplayId,
              subtitle: idSubtitle,
              copied: isCopied,
              showCopyOnHover: !config.ayuStreamerMode,
              onTap: () {
                if (maskId) {
                  setState(() => _revealId = true);
                } else {
                  _copyValue(
                    rawDisplayId,
                    _CopyField.peerId,
                    '$idLabel copied',
                  );
                }
              },
              persistentTrailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (data.peerKind == 'user' && !maskId && parsedRegId > 0)
                    KeyedSubtree(
                      key: _regDateKey,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Tooltip(
                          message: 'Estimated registration date',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => showAnchoredRegDateTooltip(
                              context,
                              store,
                              anchorKey: _regDateKey,
                              userId: parsedRegId,
                              isSelf: data.isSelf,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: CalendarOutlineIcon(
                                size: 16,
                                color: p.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (config.ayuStreamerMode)
                    _IconActionBtn(
                      tooltip: _revealId ? 'Hide ID' : 'Reveal ID',
                      palette: p,
                      icon: _revealId ? 'eye_off' : 'eye',
                      onTap: () => setState(() => _revealId = !_revealId),
                    ),
                ],
              ),
            ),
          );
        }

        if (data.birthday.isNotEmpty) {
          infoRows.add(
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: data.birthday,
              subtitle: 'Birthday',
            ),
          );
        }

        if (data.info != null &&
            data.peerKind == 'user' &&
            (data.info!.businessWorkHoursSummary.trim().isNotEmpty ||
                data.info!.businessHoursWeek.isNotEmpty)) {
          infoRows.add(
            ProfileBusinessHoursRow(
              palette: p,
              fontFamily: fontFamily,
              summary: data.info!.businessWorkHoursSummary.trim(),
              isOpen: data.info!.businessIsOpen,
              weekLines: data.info!.businessHoursWeek,
            ),
          );
        }

        if (data.info != null &&
            data.info!.businessLocationAddress.trim().isNotEmpty) {
          final addr = data.info!.businessLocationAddress.trim();
          final lat = data.info!.businessLocationLat;
          final lon = data.info!.businessLocationLon;
          final isCopied = _copiedField == _CopyField.location;
          infoRows.add(
            ProfileHoverCopyRow(
              palette: p,
              fontFamily: fontFamily,
              title: addr,
              subtitle: 'Location',
              copied: isCopied,
              showCopyOnHover: false,
              persistentTrailing: _IconActionBtn(
                tooltip: 'Copy location',
                palette: p,
                icon: 'copy',
                onTap: () => _copyValue(
                  addr,
                  _CopyField.location,
                  'Location copied',
                ),
              ),
              onTap: () {
                final mapUrl = (lat != null && lon != null)
                    ? 'https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=15/$lat/$lon'
                    : 'https://www.openstreetmap.org/search?query=${Uri.encodeComponent(addr)}';
                unawaited(
                  openExternalUrl(mapUrl).then((ok) {
                    if (!ok) {
                      _copyValue(addr, _CopyField.location, 'Location copied');
                    }
                  }),
                );
              },
            ),
          );
        }

        if (!data.isSelf) {
          final muteSubtitle = formatPeerMuteStatus(
            isMuted: data.isMuted,
            muteUntil: data.muteUntil,
            silentPosts: data.silentPosts,
          );
          infoRows.add(
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'notifications',
              title: 'Notifications',
              subtitle: muteSubtitle,
              switchValue: !data.isMuted,
              splitSwitch: true,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onTap: () => showPeerMuteDurationDialog(
                context,
                store,
                peerId: pid,
                peerTitle: data.title,
                isMuted: data.isMuted,
                muteUntil: data.muteUntil,
                silentPosts: data.silentPosts,
                soundId: data.soundId,
              ),
              onSwitchChanged: (enabled) {
                if (enabled) {
                  store.bridge.peerNotifyAction(<String, dynamic>{
                    'action': 'set_mute',
                    'peerId': formatUint64Id(pid),
                    'mode': 'unmute',
                  });
                } else {
                  showPeerMuteDurationDialog(
                    context,
                    store,
                    peerId: pid,
                    peerTitle: data.title,
                    isMuted: data.isMuted,
                    muteUntil: data.muteUntil,
                    silentPosts: data.silentPosts,
                    soundId: data.soundId,
                  );
                }
              },
            ),
          );
        }

        final hasPeerStories = store.peerStoriesFor(pid).isNotEmpty ||
            (data.isSelf && store.storySavedProfile.isNotEmpty);
        final tabs = <({_ProfileTab tab, String label})>[
          if (data.isSelf) ...<({_ProfileTab tab, String label})>[
            (tab: _ProfileTab.posts, label: 'Posts'),
            (tab: _ProfileTab.archivedPosts, label: 'Archived Posts'),
            if (showGiftsTab) (tab: _ProfileTab.gifts, label: 'Gifts'),
            if (showMediaTab) (tab: _ProfileTab.media, label: 'Media'),
            if (showFilesTab) (tab: _ProfileTab.files, label: 'Files'),
            if (showLinksTab) (tab: _ProfileTab.links, label: 'Links'),
            if (showMusicTab) (tab: _ProfileTab.music, label: 'Music'),
            if (showVoiceTab) (tab: _ProfileTab.voice, label: 'Voice'),
            if (showGifsTab) (tab: _ProfileTab.gifs, label: 'GIFs'),
          ] else ...<({_ProfileTab tab, String label})>[
            if (showMembersTab) (tab: _ProfileTab.members, label: 'Members'),
            if (hasPeerStories) (tab: _ProfileTab.posts, label: 'Posts'),
            if (showMediaTab) (tab: _ProfileTab.media, label: 'Media'),
            if (showFilesTab) (tab: _ProfileTab.files, label: 'Files'),
            if (showLinksTab) (tab: _ProfileTab.links, label: 'Links'),
            if (showMusicTab) (tab: _ProfileTab.music, label: 'Music'),
            if (showVoiceTab) (tab: _ProfileTab.voice, label: 'Voice'),
            if (showGifsTab) (tab: _ProfileTab.gifs, label: 'GIFs'),
            if (showGiftsTab) (tab: _ProfileTab.gifts, label: 'Gifts'),
            if (showGroupsTab) (tab: _ProfileTab.groups, label: 'Groups'),
          ],
        ];
        if (!tabs.any((t) => t.tab == _activeTab) && tabs.isNotEmpty) {
          _activeTab = tabs.first.tab;
          final fallbackTab = _activeTab;
          if (fallbackTab != _ProfileTab.posts &&
              fallbackTab != _ProfileTab.archivedPosts &&
              fallbackTab != _ProfileTab.members &&
              fallbackTab != _ProfileTab.gifts &&
              fallbackTab != _ProfileTab.groups) {
            final fallbackKey = _tabKey(fallbackTab);
            if (_requestedMedia.add(fallbackKey)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  store.loadSharedMedia(pid, fallbackKey);
                }
              });
            }
          }
        }

        final nowMuteSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final effectivelyMuted = data.isMuted || data.muteUntil > nowMuteSec;
        void handleMutePillTap() {
          if (effectivelyMuted) {
            store.setPeerMuteDuration(pid, mode: 'unmute', silent: false);
            store.showToast('Notifications enabled');
            return;
          }
          showAnchoredMutePopup(
            context,
            store,
            anchorKey: _mutePillKey,
            peerId: pid,
            peerTitle: data.title,
            isMuted: data.isMuted,
            muteUntil: data.muteUntil,
            silentPosts: data.silentPosts,
            soundId: data.soundId,
          );
        }

        final actions = <({
          GlobalKey? key,
          String icon,
          String label,
          bool active,
          VoidCallback onTap,
        })>[
          if (data.isSelf) ...<({
            GlobalKey? key,
            String icon,
            String label,
            bool active,
            VoidCallback onTap,
          })>[
            (
              key: null,
              icon: 'camera',
              label: 'Set Photo',
              active: false,
              onTap: _pickProfilePhoto,
            ),
            (
              key: null,
              icon: 'edit',
              label: 'Edit Info',
              active: false,
              onTap: _openEditSelf,
            ),
            (
              key: null,
              icon: 'settings',
              label: 'Settings',
              active: false,
              onTap: _openSettingsSelf,
            ),
          ] else if (isGroupOrChannel) ...<({
            GlobalKey? key,
            String icon,
            String label,
            bool active,
            VoidCallback onTap,
          })>[
            (
              key: null,
              icon: 'chat_bubble',
              label: 'Message',
              active: false,
              onTap: () {
                Navigator.of(context).pop();
                store.openChat(pid);
              },
            ),
            (
              key: _mutePillKey,
              icon: effectivelyMuted ? 'unmute' : 'mute',
              label: formatPeerMutePillLabel(
                isMuted: data.isMuted,
                muteUntil: data.muteUntil,
              ),
              active: effectivelyMuted,
              onTap: handleMutePillTap,
            ),
            if (canEditChat)
              (
                key: null,
                icon: 'edit',
                label: 'Edit',
                active: false,
                onTap: () => showChatAdminModal(context, store, pid),
              )
            else if (data.info?.canJoin ?? false)
              (
                key: null,
                icon: 'add',
                label: 'Join',
                active: false,
                onTap: () => store.joinPeer(pid),
              )
            else if ((data.info?.linkedChatId ?? 0) != 0)
              (
                key: null,
                icon: 'chat_bubble',
                label: 'Discuss',
                active: false,
                onTap: () {
                  Navigator.of(context).pop();
                  store.openChat(data.info!.linkedChatId);
                },
              )
            else if (data.peerKind == 'channel')
              (
                key: null,
                icon: 'settings_premium',
                label: 'Boost',
                active: false,
                onTap: () => showBoostsModal(context, store, pid),
              )
            else
              (
                key: null,
                icon: 'logout',
                label: 'Leave',
                active: false,
                onTap: () => _confirmAndLeaveChat(
                  pid,
                  data.title,
                  data.peerKind,
                ),
              ),
          ] else ...<({
            GlobalKey? key,
            String icon,
            String label,
            bool active,
            VoidCallback onTap,
          })>[
            (
              key: null,
              icon: 'chat_bubble',
              label: 'Message',
              active: false,
              onTap: () {
                Navigator.of(context).pop();
                store.openChat(pid);
              },
            ),
            (
              key: _mutePillKey,
              icon: effectivelyMuted ? 'unmute' : 'mute',
              label: formatPeerMutePillLabel(
                isMuted: data.isMuted,
                muteUntil: data.muteUntil,
              ),
              active: effectivelyMuted,
              onTap: handleMutePillTap,
            ),
            if (showCallButtons)
              (
                key: null,
                icon: 'calls',
                label: 'Call',
                active: false,
                onTap: () {
                  Navigator.of(context).pop();
                  store.startCall(pid, video: false);
                },
              ),
            (
              key: null,
              icon: 'gift',
              label: 'Gift',
              active: false,
              onTap: () => showSendStarGiftModal(
                context,
                store,
                peerId: pid,
                peerTitle: data.title,
              ),
            ),
          ],
        ];

        final overflowItems = <({
          String icon,
          String label,
          bool destructive,
          bool trailingChevron,
          VoidCallback onTap,
        })>[
          if (data.isSelf) ...<({
            String icon,
            String label,
            bool destructive,
            bool trailingChevron,
            VoidCallback onTap,
          })>[
            (
              icon: 'palette',
              label: 'Change profile color',
              destructive: false,
              trailingChevron: false,
              onTap: () => showChangeProfileColorDialog(context, store),
            ),
            (
              icon: 'profile',
              label: 'Change username',
              destructive: false,
              trailingChevron: false,
              onTap: () => showChangeUsernameDialog(context, store),
            ),
            (
              icon: 'link',
              label: 'Copy link to profile',
              destructive: false,
              trailingChevron: false,
              onTap: () {
                final url = _shareUrlFor(
                      peerId: pid,
                      username: data.username,
                      peerKind: data.peerKind,
                      bareId: bareId,
                    ) ??
                    'tg://user?id=$pid';
                Clipboard.setData(ClipboardData(text: url));
                store.showToast('Profile link copied');
              },
            ),
            (
              icon: 'gift',
              label: 'Send Gift to Myself',
              destructive: false,
              trailingChevron: false,
              onTap: () => showSendStarGiftModal(
                context,
                store,
                peerId: pid,
                peerTitle: data.title,
              ),
            ),
            (
              icon: 'folder',
              label: 'Manage Collections',
              destructive: false,
              trailingChevron: false,
              onTap: () =>
                  _openManageCollectionsModal(pid, p, config, fontFamily),
            ),
          ],
          if (!data.isSelf && data.peerKind == 'user') ...<({
            String icon,
            String label,
            bool destructive,
            bool trailingChevron,
            VoidCallback onTap,
          })>[
            (
              icon: 'autodelete',
              label: 'Auto-Delete',
              destructive: false,
              trailingChevron: true,
              onTap: () => showAutoDeleteTtlDialog(
                context,
                store,
                peerId: pid,
                currentTtl: admin?.historyTtl ?? 0,
              ),
            ),
            (
              icon: 'download',
              label: 'Export Chat History',
              destructive: false,
              trailingChevron: false,
              onTap: () => showChatExportModal(
                context,
                store,
                pid,
                data.title,
              ),
            ),
            if (!(data.info?.isContact ?? false))
              (
                icon: 'contacts',
                label: 'Add to contacts',
                destructive: false,
                trailingChevron: false,
                onTap: () => showPeerContactEditorDialog(
                  context,
                  store,
                  peerTitle: data.title,
                  phone: data.phone,
                  isEdit: false,
                ),
              ),
            (
              icon: 'share',
              label: 'Share contact',
              destructive: false,
              trailingChevron: false,
              onTap: () => showShareContactModal(
                context,
                store,
                peerId: pid,
                title: data.title,
                phone: data.phone,
                username: data.username,
                colorIndex: data.colorIndex,
                initials: data.initials,
                hasAvatar: data.hasAvatar,
              ),
            ),
            if (canBlockPeer)
              (
                icon: 'block',
                label: isBlocked ? 'Unblock user' : 'Block user',
                destructive: false,
                trailingChevron: false,
                onTap: () => _togglePeerBlocked(pid),
              ),
            (
              icon: 'gift',
              label: 'Send a Gift',
              destructive: false,
              trailingChevron: false,
              onTap: () => showSendStarGiftModal(
                context,
                store,
                peerId: pid,
                peerTitle: data.title,
              ),
            ),
            (
              icon: 'folder',
              label: 'Add to folder',
              destructive: false,
              trailingChevron: false,
              onTap: () => showAddPeerToFolderDialog(
                context,
                store,
                peerId: pid,
                title: data.title,
              ),
            ),
            (
              icon: 'stop_hand',
              label: 'Report',
              destructive: true,
              trailingChevron: false,
              onTap: () => showReportPeerDialog(
                context,
                store,
                peerId: pid,
                title: data.title,
              ),
            ),
          ],
          if (!data.isSelf && data.peerKind == 'group') ...<({
            String icon,
            String label,
            bool destructive,
            bool trailingChevron,
            VoidCallback onTap,
          })>[
            (
              icon: 'autodelete',
              label: 'Auto-Delete',
              destructive: false,
              trailingChevron: true,
              onTap: () => showAutoDeleteTtlDialog(
                context,
                store,
                peerId: pid,
                currentTtl: admin?.historyTtl ?? 0,
              ),
            ),
            (
              icon: 'search',
              label: 'Search Members',
              destructive: false,
              trailingChevron: false,
              onTap: () => showSearchMembersDialog(
                context,
                store,
                peerId: pid,
                title: data.title,
              ),
            ),
            (
              icon: 'download',
              label: 'Export Chat History',
              destructive: false,
              trailingChevron: false,
              onTap: () => showChatExportModal(
                context,
                store,
                pid,
                data.title,
              ),
            ),
            (
              icon: 'folder',
              label: 'Add to folder',
              destructive: false,
              trailingChevron: false,
              onTap: () => showAddPeerToFolderDialog(
                context,
                store,
                peerId: pid,
                title: data.title,
              ),
            ),
            (
              icon: 'delete',
              label: 'Delete My Messages',
              destructive: false,
              trailingChevron: false,
              onTap: () => confirmAndDeleteMyMessages(
                context,
                store,
                peerId: pid,
                title: data.title,
              ),
            ),
            (
              icon: 'logout',
              label: 'Delete and Leave Group',
              destructive: true,
              trailingChevron: false,
              onTap: () => _confirmAndLeaveChat(
                pid,
                data.title,
                data.peerKind,
              ),
            ),
          ],
          if (!data.isSelf && data.peerKind == 'channel') ...<({
            String icon,
            String label,
            bool destructive,
            bool trailingChevron,
            VoidCallback onTap,
          })>[
            if (canEditChat) ...<({
              String icon,
              String label,
              bool destructive,
              bool trailingChevron,
              VoidCallback onTap,
            })>[
              (
                icon: 'edit',
                label: 'Edit Channel',
                destructive: false,
                trailingChevron: false,
                onTap: () => showChatAdminModal(context, store, pid),
              ),
              (
                icon: 'autodelete',
                label: 'Auto-Delete',
                destructive: false,
                trailingChevron: true,
                onTap: () => showAutoDeleteTtlDialog(
                  context,
                  store,
                  peerId: pid,
                  currentTtl: admin?.historyTtl ?? 0,
                ),
              ),
            ],
            (
              icon: 'settings_premium',
              label: 'Boosts',
              destructive: false,
              trailingChevron: false,
              onTap: () => showBoostsModal(context, store, pid),
            ),
            if (admin != null && admin.canGetStatistics)
              (
                icon: 'settings_data',
                label: 'Statistics',
                destructive: false,
                trailingChevron: false,
                onTap: () => ChannelStatsModal.show(context, store, pid),
              ),
            if ((data.info?.linkedChatId ?? 0) != 0)
              (
                icon: 'chat_bubble',
                label: 'Open Discussion',
                destructive: false,
                trailingChevron: false,
                onTap: () {
                  Navigator.of(context).pop();
                  store.openChat(data.info!.linkedChatId);
                },
              ),
            (
              icon: 'gift',
              label: 'Send Gift',
              destructive: false,
              trailingChevron: false,
              onTap: () => showSendStarGiftModal(
                context,
                store,
                peerId: pid,
                peerTitle: data.title,
              ),
            ),
            (
              icon: 'download',
              label: 'Export Chat History',
              destructive: false,
              trailingChevron: false,
              onTap: () => showChatExportModal(
                context,
                store,
                pid,
                data.title,
              ),
            ),
            (
              icon: 'folder',
              label: 'Add to folder',
              destructive: false,
              trailingChevron: false,
              onTap: () => showAddPeerToFolderDialog(
                context,
                store,
                peerId: pid,
                title: data.title,
              ),
            ),
            (
              icon: 'share',
              label: 'Share Profile',
              destructive: false,
              trailingChevron: false,
              onTap: () => _openQr(
                data.title,
                data.username,
                data.colorIndex,
                peerKind: data.peerKind,
                bareId: bareId,
              ),
            ),
            (
              icon: 'stop_hand',
              label: 'Report',
              destructive: true,
              trailingChevron: false,
              onTap: () => showReportPeerDialog(
                context,
                store,
                peerId: pid,
                title: data.title,
              ),
            ),
            if (data.info?.canJoin ?? false)
              (
                icon: 'add',
                label: 'Join Channel',
                destructive: false,
                trailingChevron: false,
                onTap: () => store.joinPeer(pid),
              )
            else
              (
                icon: 'logout',
                label: 'Leave Channel',
                destructive: true,
                trailingChevron: false,
                onTap: () => _confirmAndLeaveChat(
                  pid,
                  data.title,
                  data.peerKind,
                ),
              ),
          ],
        ];

        final screenW = MediaQuery.of(context).size.width;
        final screenH = MediaQuery.of(context).size.height;
        final maxModalW = math.min(520.0, math.max(300.0, screenW - 32.0));
        final maxModalH = math.min(760.0, screenH * 0.88);
        final animateGifts = store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersPanel);
        final starLevel = data.info?.starsRatingLevel ?? 0;
        final heroHeight = _avatarExpanded
            ? (320.0 + (data.isSelf ? 40.0 : 0.0))
            : (296.0 +
                (data.isSelf ? 44.0 : 0.0) +
                (badgeGift != null ? 22.0 : 0.0));
        _lastHeroHeight = heroHeight;
        final participants = showMembersTab
            ? store.chatParticipantsFor(pid, 'recent')
            : const <ChatParticipantItem>[];
        final showInlineMembersCard = data.peerKind == 'group' &&
            participants.isNotEmpty &&
            participants.length <= 15;
        final showAddToContactsCard = info != null &&
            data.peerKind == 'user' &&
            !data.isSelf &&
            !info.isContact;
        final giftTabThumbs = gifts
            .where((g) => g.docId != 0 && !g.refunded && (data.isSelf || !g.hidden))
            .take(3)
            .map((g) => g.docId)
            .toList(growable: false);

        void handleTapEmojiStatus() {
          final box =
              _nameBadgesKey.currentContext?.findRenderObject() as RenderBox?;
          final screenW = MediaQuery.sizeOf(context).width;
          final anchor = box != null
              ? box.localToGlobal(Offset(box.size.width * 0.5, box.size.height))
              : Offset(screenW * 0.5, 220);
          showEmojiStatusPopover(
            context,
            store,
            anchorGlobal: anchor,
            peerId: pid,
            currentDocId: data.emojiStatusDocId,
          );
        }

        Widget buildActionRow() {
          if (config.profileActionsStyle == ProfileActionsStyle.classicTiles) {
            return Container(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.24),
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < actions.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(
                      child: _ProfileClassicTile(
                        key: actions[i].key,
                        icon: actions[i].icon,
                        label: actions[i].label,
                        active: actions[i].active,
                        fontFamily: fontFamily,
                        onTap: actions[i].onTap,
                      ),
                    ),
                  ],
                ],
              ),
            );
          }
          return Row(
            children: <Widget>[
              for (var i = 0; i < actions.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _ProfileActionPill(
                    key: actions[i].key,
                    palette: p,
                    transitionMode: config.transitionMode,
                    icon: actions[i].icon,
                    label: actions[i].label,
                    active: actions[i].active,
                    overHero: true,
                    fontFamily: fontFamily,
                    onTap: actions[i].onTap,
                  ),
                ),
              ],
            ],
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: Material(
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: maxModalW,
                    maxHeight: maxModalH,
                  ),
                  child: GlassSurface(
                    palette: p,
                    surfaceStyle: config.glassSurfaceStyle,
                    outlineStyle: GlassOutlineStyle.hidden,
                    baseColor: p.settingsCanvas,
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      children: <Widget>[
                        GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: _moreMenuOpen
                              ? () => setState(() => _moreMenuOpen = false)
                              : null,
                          child: CustomScrollView(
                            controller: _scrollCtrl,
                            slivers: <Widget>[
                              TweenAnimationBuilder<double>(
                                tween: Tween<double>(end: heroHeight),
                                duration: ExteraMotion.duration(
                                  context,
                                  const Duration(milliseconds: 240),
                                ),
                                curve: Curves.easeOutCubic,
                                builder: (context, animHeroH, _) {
                                  return SliverAppBar(
                                    pinned: true,
                                    elevation: 0,
                                    scrolledUnderElevation: 0,
                                    automaticallyImplyLeading: false,
                                    toolbarHeight: 58,
                                    collapsedHeight: 58,
                                    expandedHeight: animHeroH,
                                    backgroundColor: Colors.transparent,
                                    surfaceTintColor: Colors.transparent,
                                    flexibleSpace: LayoutBuilder(
                                      builder: (context, constraints) {
                                        final curH = constraints.biggest.height;
                                        final span =
                                            math.max(1.0, animHeroH - 58.0);
                                        final collapseT =
                                            ((animHeroH - curH) / span)
                                                .clamp(0.0, 1.0);
                                        final contentOpacity =
                                            (1.0 - collapseT * 1.45)
                                                .clamp(0.0, 1.0);
                                        final showBarTitle = collapseT >= 0.72;
                                        final useTabSubtitle =
                                            collapseT >= 0.86;
                                        final barAlpha = useBlur
                                            ? (collapseT * 0.72)
                                                .clamp(0.0, 0.72)
                                            : Curves.easeIn
                                                .transform(collapseT)
                                                .clamp(0.0, 0.96);
                                        final barBg = p.settingsCanvas
                                            .withValues(alpha: barAlpha);
                                        final isLightCollapsed = showBarTitle &&
                                            !p.isDark &&
                                            !useBlur;
                                        final iconCol = isLightCollapsed
                                            ? p.iconPrimary
                                            : Colors.white;
                                        final iconHover = isLightCollapsed
                                            ? p.hoverRow
                                            : Colors.white
                                                .withValues(alpha: 0.24);
                                        final iconBase = isLightCollapsed
                                            ? Colors.transparent
                                            : Colors.black
                                                .withValues(alpha: 0.28);
                                        final barTitleColor = (useBlur &&
                                                !p.isDark &&
                                                showBarTitle)
                                            ? p.textPrimary
                                            : (showBarTitle && !p.isDark
                                                ? p.textPrimary
                                                : Colors.white);
                                        final barSubColor =
                                            (showBarTitle && !p.isDark)
                                                ? p.textSecondary
                                                : Colors.white
                                                    .withValues(alpha: 0.78);

                                        return ClipRect(
                                          child: Stack(
                                            key: _heroStackKey,
                                            fit: StackFit.expand,
                                            children: <Widget>[
                                              DecoratedBox(
                                                decoration: BoxDecoration(
                                                  gradient: RadialGradient(
                                                    center:
                                                        const Alignment(0, -0.35),
                                                    radius: 1.2,
                                                    colors: <Color>[
                                                      heroCenter,
                                                      heroEdge,
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              if (!_avatarExpanded) ...<Widget>[
                                                if (heroPatternDocId != 0)
                                                  TelegramProfileAvatarPatternOverlay(
                                                    store: store,
                                                    patternDocId:
                                                        heroPatternDocId,
                                                    patternColor:
                                                        heroPatternColor != 0
                                                            ? _resolveGiftColor(
                                                                heroPatternColor,
                                                              )
                                                            : Colors.white,
                                                    avatarSize: 88,
                                                    avatarTop: 52,
                                                    scrollProgress: collapseT,
                                                  )
                                                else if ((data.info
                                                            ?.profileBackgroundEmojiId ??
                                                        0) !=
                                                    0)
                                                  Opacity(
                                                    opacity: contentOpacity,
                                                    child:
                                                        ProfileBackgroundEmojiLayer(
                                                      store: store,
                                                      emojiId: data.info!
                                                          .profileBackgroundEmojiId,
                                                      heroCenter: heroCenter,
                                                      heroEdge: heroEdge,
                                                    ),
                                                  ),
                                              ],
                                              if (contentOpacity > 0.01)
                                                Opacity(
                                                  opacity: contentOpacity,
                                                  child: AnimatedSwitcher(
                                                    duration:
                                                        ExteraMotion.duration(
                                                      context,
                                                      const Duration(
                                                          milliseconds: 220),
                                                    ),
                                                    switchInCurve:
                                                        Curves.easeOutCubic,
                                                    switchOutCurve:
                                                        Curves.easeIn,
                                                    child: _avatarExpanded
                                                        ? _buildExpandedAvatarHero(
                                                            context,
                                                            store: store,
                                                            pid: pid,
                                                            title: data.title,
                                                            subtitle:
                                                                data.subtitle,
                                                            peerKind:
                                                                data.peerKind,
                                                            colorIndex:
                                                                data.colorIndex,
                                                            initials:
                                                                data.initials,
                                                            hasAvatar:
                                                                data.hasAvatar,
                                                            isVerified:
                                                                data.isVerified,
                                                            isPremium:
                                                                data.isPremium,
                                                            isScam: data.isScam,
                                                            isFake: data.isFake,
                                                            emojiStatusDocId: data
                                                                .emojiStatusDocId,
                                                            isSelf: data.isSelf,
                                                            membersCount: data
                                                                .membersCount,
                                                            info: data.info,
                                                            p: p,
                                                            config: config,
                                                            fontFamily:
                                                                fontFamily,
                                                            heroEdge: heroEdge,
                                                            starLevel:
                                                                starLevel,
                                                            isGroupOrChannel:
                                                                isGroupOrChannel,
                                                            nameBadgesKey:
                                                                _nameBadgesKey,
                                                            onTapEmojiStatus:
                                                                data.isSelf
                                                                    ? handleTapEmojiStatus
                                                                    : null,
                                                            onTapExteraBadge: () =>
                                                                showExteraBadgePerksModal(
                                                                    context,
                                                                    store,
                                                                    peerId: pid,
                                                                    peerTitle:
                                                                        data.title,
                                                                    isChannel:
                                                                        data.peerKind ==
                                                                            'channel'),
                                                            onTapPhoto: () =>
                                                                _openAvatarGallery(
                                                              data.title,
                                                              data.colorIndex,
                                                              data.initials,
                                                              data.hasAvatar,
                                                              data.isSelf,
                                                              config
                                                                  .avatarCorners,
                                                            ),
                                                            actionRow:
                                                                buildActionRow(),
                                                          )
                                                        : Align(
                                                            key: const ValueKey<
                                                                String>(
                                                                'compact_hero'),
                                                            alignment: Alignment
                                                                .topCenter,
                                                            child: Padding(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .fromLTRB(
                                                                16,
                                                                52,
                                                                16,
                                                                14,
                                                              ),
                                                              child: Column(
                                                                mainAxisSize:
                                                                    MainAxisSize
                                                                        .min,
                                                                children: <Widget>[
                                                                  ValueListenableBuilder<
                                                                      int>(
                                                                    valueListenable:
                                                                        store.avatarNotifier(
                                                                            pid),
                                                                    builder: (context,
                                                                        _, __) {
                                                                      final bytes =
                                                                          store
                                                                              .avatarFor(
                                                                        pid,
                                                                        hasAvatar:
                                                                            data.hasAvatar,
                                                                      );
                                                                      return MouseRegion(
                                                                        cursor: SystemMouseCursors
                                                                            .click,
                                                                        child:
                                                                            GestureDetector(
                                                                          onTap:
                                                                              () {
                                                                            setState(() => _avatarExpanded = true);
                                                                            store.loadPeerPhotos(pid);
                                                                          },
                                                                          child:
                                                                              Container(
                                                                            decoration:
                                                                                BoxDecoration(
                                                                              shape: BoxShape.circle,
                                                                              boxShadow: <BoxShadow>[
                                                                                BoxShadow(
                                                                                  color: Colors.black.withValues(alpha: 0.28),
                                                                                  blurRadius: 18,
                                                                                  offset: const Offset(0, 6),
                                                                                ),
                                                                              ],
                                                                            ),
                                                                            child:
                                                                                PeerAvatar(
                                                                              size: 88,
                                                                              colorIndex: data.colorIndex,
                                                                              initials: data.initials,
                                                                              imageBytes: bytes,
                                                                              avatarCorners: 44,
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      );
                                                                    },
                                                                  ),
                                                                  SizedBox(
                                                                    height: badgeGift !=
                                                                            null
                                                                        ? 36
                                                                        : 10,
                                                                  ),
                                                                  KeyedSubtree(
                                                                    key:
                                                                        _nameBadgesKey,
                                                                    child: Row(
                                                                      mainAxisSize:
                                                                          MainAxisSize
                                                                              .min,
                                                                      mainAxisAlignment:
                                                                          MainAxisAlignment
                                                                              .center,
                                                                      children: <Widget>[
                                                                        Flexible(
                                                                          child:
                                                                              Text.rich(
                                                                            TextSpan(
                                                                              children: buildAppleEmojiSpans(
                                                                                data.title,
                                                                                style: TextStyle(
                                                                                  color: Colors.white,
                                                                                  fontSize: 21.0,
                                                                                  fontWeight: FontWeight.w600,
                                                                                  height: 1.2,
                                                                                  fontFamily: fontFamily,
                                                                                  fontFamilyFallback: ExteraTypography.fallbackChain,
                                                                                ),
                                                                              ),
                                                                            ),
                                                                            maxLines:
                                                                                1,
                                                                            overflow:
                                                                                TextOverflow.ellipsis,
                                                                            textAlign:
                                                                                TextAlign.center,
                                                                          ),
                                                                        ),
                                                                        const SizedBox(
                                                                            width:
                                                                                5),
                                                                        PeerBadgesRow(
                                                                          store:
                                                                              store,
                                                                          peerId:
                                                                              pid,
                                                                          peerTitle:
                                                                              data.title,
                                                                          size:
                                                                              17.0,
                                                                          emojiStatusKey:
                                                                              _statusBadgeKey,
                                                                          isVerified:
                                                                              data.isVerified,
                                                                          isPremium:
                                                                              data.isPremium,
                                                                          isScam:
                                                                              data.isScam,
                                                                          isFake:
                                                                              data.isFake,
                                                                          isChannel:
                                                                              data.peerKind == 'channel',
                                                                          emojiStatusDocId:
                                                                              data.emojiStatusDocId,
                                                                          color:
                                                                              Colors.white,
                                                                          onTapEmojiStatus: data.isSelf
                                                                              ? handleTapEmojiStatus
                                                                              : null,
                                                                          onTapExteraBadge: () =>
                                                                              showExteraBadgePerksModal(
                                                                                context,
                                                                                store,
                                                                                peerId: pid,
                                                                                peerTitle: data.title,
                                                                                isChannel: data.peerKind == 'channel',
                                                                              ),
                                                                        ),
                                                                      ],
                                                                    ),
                                                                  ),
                                                                  const SizedBox(
                                                                      height:
                                                                          4),
                                                                  if (isGroupOrChannel)
                                                                    Text(
                                                                      data.membersCount >
                                                                              0
                                                                          ? '${_formatCount(data.membersCount)} ${data.peerKind == 'channel' ? 'subscribers' : 'members'}'
                                                                          : (data.subtitle.isNotEmpty
                                                                              ? data.subtitle
                                                                              : (data.peerKind == 'channel' ? 'Channel' : 'Group')),
                                                                      maxLines:
                                                                          1,
                                                                      overflow:
                                                                          TextOverflow
                                                                              .ellipsis,
                                                                      style:
                                                                          TextStyle(
                                                                        color: Colors
                                                                            .white
                                                                            .withValues(alpha: 0.78),
                                                                        fontSize:
                                                                            13.0,
                                                                        fontFamily:
                                                                            fontFamily,
                                                                        fontFamilyFallback:
                                                                            ExteraTypography.fallbackChain,
                                                                      ),
                                                                    )
                                                                  else
                                                                    ValueListenableBuilder<
                                                                        ({
                                                                          bool
                                                                              isOnline,
                                                                          String
                                                                              onlineText,
                                                                        })>(
                                                                      valueListenable:
                                                                          store.onlineNotifier(
                                                                              pid),
                                                                      builder: (context,
                                                                          _,
                                                                          __) {
                                                                        final isOnline = store.isPeerOnline(
                                                                            pid,
                                                                            fallback:
                                                                                info?.isOnline ?? false);
                                                                        final status = store.onlineTextFor(
                                                                            pid,
                                                                            fallback:
                                                                                data.subtitle);
                                                                        if (status.isEmpty &&
                                                                            starLevel ==
                                                                                0) {
                                                                          return const SizedBox.shrink();
                                                                        }
                                                                        final onlineVisual =
                                                                            isOnline ||
                                                                                status == 'online';
                                                                        return Row(
                                                                          mainAxisSize:
                                                                              MainAxisSize.min,
                                                                          children: <Widget>[
                                                                            if (starLevel !=
                                                                                0) ...<Widget>[
                                                                              TelegramStarLevelBadge(
                                                                                level: starLevel,
                                                                                accentColor: p.accent,
                                                                                fontFamily: fontFamily,
                                                                                overColoredCover: true,
                                                                                coverTintColor: heroEdge,
                                                                                onTap: data.info != null
                                                                                    ? () => showStarRatingModal(
                                                                                          context,
                                                                                          palette: p,
                                                                                          peerInfo: data.info!,
                                                                                          fontFamily: fontFamily,
                                                                                          config: config,
                                                                                        )
                                                                                    : null,
                                                                              ),
                                                                              const SizedBox(width: 6),
                                                                            ],
                                                                            if (status.isNotEmpty)
                                                                              Flexible(
                                                                                child: Text(
                                                                                  status,
                                                                                  maxLines: 1,
                                                                                  overflow: TextOverflow.ellipsis,
                                                                                  style: TextStyle(
                                                                                    color: onlineVisual ? Colors.white : Colors.white.withValues(alpha: 0.80),
                                                                                    fontSize: 13.0,
                                                                                    fontWeight: onlineVisual ? FontWeight.w500 : FontWeight.w400,
                                                                                    fontFamily: fontFamily,
                                                                                    fontFamilyFallback: ExteraTypography.fallbackChain,
                                                                                  ),
                                                                                ),
                                                                              ),
                                                                          ],
                                                                        );
                                                                      },
                                                                    ),
                                                                  const SizedBox(
                                                                      height:
                                                                          16),
                                                                  buildActionRow(),
                                                                  if (data
                                                                      .isSelf) ...<Widget>[
                                                                    const SizedBox(
                                                                        height:
                                                                            12),
                                                                    ProfileBalancePill(
                                                                      tonNano: store
                                                                          .walletState
                                                                          .balanceNano,
                                                                      fontFamily:
                                                                          fontFamily,
                                                                      onTap: () =>
                                                                          showWalletModal(
                                                                        context,
                                                                        store,
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ],
                                                              ),
                                                            ),
                                                          ),
                                                  ),
                                                ),
                                              if (!_avatarExpanded &&
                                                  floatingUniqueGifts
                                                      .isNotEmpty)
                                                TelegramOrbitingGiftsLayer(
                                                  gifts: floatingUniqueGifts,
                                                  store: store,
                                                  avatarSize: 88,
                                                  avatarTop: 52,
                                                  centerColor: heroCenter,
                                                  edgeColor: heroEdge,
                                                  scrollProgress: collapseT,
                                                  animate: animateGifts,
                                                  surfaceKey:
                                                      'profile_orbit:$pid',
                                                  onTapGift: (g) =>
                                                      StarGiftDetailModal.show(
                                                    context,
                                                    store,
                                                    g,
                                                    peerId: pid,
                                                    isOwner: data.isSelf,
                                                  ),
                                                ),
                                              if (!_avatarExpanded &&
                                                  badgeGift != null &&
                                                  contentOpacity > 0.01)
                                                Positioned.fill(
                                                  child: LayoutBuilder(
                                                    builder:
                                                        (context, constraints) {
                                                      final w =
                                                          constraints.maxWidth;
                                                      final badgeMaxW =
                                                          math.min(
                                                        190.0,
                                                        math.max(
                                                            96.0, w - 20.0),
                                                      );
                                                      return AnchoredProfileGiftBadge(
                                                        heroKey: _heroStackKey,
                                                        statusIconKey:
                                                            _statusBadgeKey,
                                                        fallbackRowKey:
                                                            _nameBadgesKey,
                                                        gift: badgeGift,
                                                        fontFamily: fontFamily,
                                                        maxWidth: badgeMaxW,
                                                        minTop: 62.0,
                                                        gap: 5.0,
                                                        opacity: contentOpacity,
                                                        syncToken:
                                                            '${pid}_${data.title}_${data.emojiStatusDocId}_${badgeGift.id}_${w.round()}',
                                                        onTap: () =>
                                                            StarGiftDetailModal
                                                                .show(
                                                          context,
                                                          store,
                                                          badgeGift,
                                                          peerId: pid,
                                                          isOwner: data.isSelf,
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                ),
                                              Positioned(
                                                top: 0,
                                                left: 0,
                                                right: 0,
                                                height: 58,
                                                child: ClipRect(
                                                  child: Stack(
                                                    fit: StackFit.expand,
                                                    children: <Widget>[
                                                      if (collapseT > 0.04 &&
                                                          useBlur)
                                                        BackdropFilter(
                                                          filter: ui.ImageFilter
                                                              .blur(
                                                            sigmaX: 18.0 *
                                                                collapseT,
                                                            sigmaY: 18.0 *
                                                                collapseT,
                                                            tileMode:
                                                                TileMode.clamp,
                                                          ),
                                                          child: const SizedBox
                                                              .expand(),
                                                        ),
                                                      DecoratedBox(
                                                        decoration:
                                                            BoxDecoration(
                                                          color: barBg,
                                                          border: showBarTitle
                                                              ? Border(
                                                                  bottom:
                                                                      BorderSide(
                                                                    color: p
                                                                        .divider
                                                                        .withValues(
                                                                      alpha:
                                                                          0.35,
                                                                    ),
                                                                    width: 0.7,
                                                                  ),
                                                                )
                                                              : null,
                                                        ),
                                                      ),
                                                      Positioned.fill(
                                                        child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 102,
                                                          ),
                                                          child: Center(
                                                            child:
                                                                AnimatedOpacity(
                                                              opacity:
                                                                  showBarTitle
                                                                      ? 1.0
                                                                      : 0.0,
                                                              duration:
                                                                  const Duration(
                                                                milliseconds:
                                                                    140,
                                                              ),
                                                              child: Column(
                                                                mainAxisSize:
                                                                    MainAxisSize
                                                                        .min,
                                                                children: <Widget>[
                                                                  Row(
                                                                    mainAxisSize:
                                                                        MainAxisSize
                                                                            .min,
                                                                    mainAxisAlignment:
                                                                        MainAxisAlignment
                                                                            .center,
                                                                    children: <Widget>[
                                                                      Flexible(
                                                                        child:
                                                                            Text.rich(
                                                                          TextSpan(
                                                                            children: buildAppleEmojiSpans(
                                                                              data.title,
                                                                              style: TextStyle(
                                                                                color: barTitleColor,
                                                                                fontSize: 15.5,
                                                                                fontWeight: FontWeight.w600,
                                                                                height: 1.15,
                                                                                fontFamily: fontFamily,
                                                                                fontFamilyFallback: ExteraTypography.fallbackChain,
                                                                              ),
                                                                            ),
                                                                          ),
                                                                          maxLines:
                                                                              1,
                                                                          overflow:
                                                                              TextOverflow.ellipsis,
                                                                        ),
                                                                      ),
                                                                      const SizedBox(
                                                                          width:
                                                                              4),
                                                                      PeerBadgesRow(
                                                                        store:
                                                                            store,
                                                                        peerId:
                                                                            pid,
                                                                        peerTitle:
                                                                            data.title,
                                                                        size:
                                                                            14.5,
                                                                        isVerified:
                                                                            data.isVerified,
                                                                        isPremium:
                                                                            data.isPremium,
                                                                        isScam:
                                                                            data.isScam,
                                                                        isFake:
                                                                            data.isFake,
                                                                        isChannel:
                                                                            data.peerKind == 'channel',
                                                                        emojiStatusDocId:
                                                                            data.emojiStatusDocId,
                                                                        color:
                                                                            barTitleColor,
                                                                        onTapEmojiStatus: data.isSelf
                                                                            ? handleTapEmojiStatus
                                                                            : null,
                                                                        onTapExteraBadge: () =>
                                                                            showExteraBadgePerksModal(
                                                                              context,
                                                                              store,
                                                                              peerId: pid,
                                                                              peerTitle: data.title,
                                                                              isChannel: data.peerKind == 'channel',
                                                                            ),
                                                                      ),
                                                                    ],
                                                                  ),
                                                                  if (useTabSubtitle)
                                                                    Text(
                                                                      _collapsedTabSubtitle(
                                                                        store,
                                                                        pid,
                                                                        isSelf:
                                                                            data.isSelf,
                                                                        membersCount:
                                                                            data.membersCount,
                                                                        giftsCount: math.max(
                                                                          gifts.length,
                                                                          info?.giftsCount ??
                                                                              0,
                                                                        ),
                                                                        commonGroupsCount: math.max(
                                                                          commonGroups
                                                                              .length,
                                                                          info?.commonGroupsCount ??
                                                                              0,
                                                                        ),
                                                                      ),
                                                                      maxLines:
                                                                          1,
                                                                      overflow:
                                                                          TextOverflow
                                                                              .ellipsis,
                                                                      style:
                                                                          TextStyle(
                                                                        color:
                                                                            barSubColor,
                                                                        fontSize:
                                                                            11.2,
                                                                        height:
                                                                            1.15,
                                                                        fontFamily:
                                                                            fontFamily,
                                                                        fontFamilyFallback:
                                                                            ExteraTypography.fallbackChain,
                                                                      ),
                                                                    )
                                                                  else if (isGroupOrChannel)
                                                                    Text(
                                                                      data.membersCount >
                                                                              0
                                                                          ? '${_formatCount(data.membersCount)} ${data.peerKind == 'channel' ? 'subscribers' : 'members'}'
                                                                          : (data.subtitle.isNotEmpty
                                                                              ? data.subtitle
                                                                              : (data.peerKind == 'channel' ? 'Channel' : 'Group')),
                                                                      maxLines:
                                                                          1,
                                                                      overflow:
                                                                          TextOverflow
                                                                              .ellipsis,
                                                                      style:
                                                                          TextStyle(
                                                                        color:
                                                                            barSubColor,
                                                                        fontSize:
                                                                            11.2,
                                                                        height:
                                                                            1.15,
                                                                        fontFamily:
                                                                            fontFamily,
                                                                        fontFamilyFallback:
                                                                            ExteraTypography.fallbackChain,
                                                                      ),
                                                                    )
                                                                  else
                                                                    ValueListenableBuilder<
                                                                        ({
                                                                          bool
                                                                              isOnline,
                                                                          String
                                                                              onlineText,
                                                                        })>(
                                                                      valueListenable:
                                                                          store.onlineNotifier(
                                                                              pid),
                                                                      builder: (context,
                                                                          _,
                                                                          __) {
                                                                        final status = store.onlineTextFor(
                                                                            pid,
                                                                            fallback:
                                                                                data.subtitle);
                                                                        if (status
                                                                            .isEmpty) {
                                                                          return const SizedBox.shrink();
                                                                        }
                                                                        return Text(
                                                                          status,
                                                                          maxLines:
                                                                              1,
                                                                          overflow:
                                                                              TextOverflow.ellipsis,
                                                                          style:
                                                                              TextStyle(
                                                                            color:
                                                                                barSubColor,
                                                                            fontSize:
                                                                                11.2,
                                                                            height:
                                                                                1.15,
                                                                            fontFamily:
                                                                                fontFamily,
                                                                            fontFamilyFallback:
                                                                                ExteraTypography.fallbackChain,
                                                                          ),
                                                                        );
                                                                      },
                                                                    ),
                                                                ],
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 14,
                                                        ),
                                                        child: Row(
                                                          children: <Widget>[
                                                            if (_avatarExpanded)
                                                              _TopBarIconButton(
                                                                icon: 'back',
                                                                tooltip:
                                                                    'Collapse avatar',
                                                                iconColor:
                                                                    iconCol,
                                                                hoverColor:
                                                                    iconHover,
                                                                baseColor:
                                                                    iconBase,
                                                                size: 40,
                                                                onTap: () => setState(
                                                                    () => _avatarExpanded =
                                                                        false),
                                                              )
                                                            else if (showQrButton)
                                                              _TopBarIconButton(
                                                                icon: 'qr',
                                                                tooltip:
                                                                    'QR Code',
                                                                iconColor:
                                                                    iconCol,
                                                                hoverColor:
                                                                    iconHover,
                                                                baseColor:
                                                                    iconBase,
                                                                size: 40,
                                                                onTap: () =>
                                                                    _openQr(
                                                                  data.title,
                                                                  data.username,
                                                                  data
                                                                      .colorIndex,
                                                                  peerKind: data
                                                                      .peerKind,
                                                                  bareId:
                                                                      bareId,
                                                                ),
                                                              ),
                                                            const Spacer(),
                                                            if (isGroupOrChannel &&
                                                                canEditChat)
                                                              ProfileMergedEditMorePill(
                                                                iconColor:
                                                                    iconCol,
                                                                hoverColor:
                                                                    iconHover,
                                                                baseColor:
                                                                    iconBase,
                                                                onTapEdit: () =>
                                                                    showChatAdminModal(
                                                                  context,
                                                                  store,
                                                                  pid,
                                                                ),
                                                                onTapMore: () =>
                                                                    setState(
                                                                  () =>
                                                                      _moreMenuOpen =
                                                                          !_moreMenuOpen,
                                                                ),
                                                              )
                                                            else
                                                              _TopBarIconButton(
                                                                icon: 'more',
                                                                tooltip:
                                                                    'More actions',
                                                                iconColor:
                                                                    iconCol,
                                                                hoverColor:
                                                                    iconHover,
                                                                baseColor:
                                                                    iconBase,
                                                                size: 40,
                                                                onTap: () =>
                                                                    setState(
                                                                  () =>
                                                                      _moreMenuOpen =
                                                                          !_moreMenuOpen,
                                                                ),
                                                              ),
                                                            const SizedBox(
                                                                width: 8),
                                                            _TopBarIconButton(
                                                              icon: 'close',
                                                              tooltip: 'Close',
                                                              iconColor:
                                                                  iconCol,
                                                              hoverColor:
                                                                  iconHover,
                                                              baseColor:
                                                                  iconBase,
                                                              size: 40,
                                                              onTap: () =>
                                                                  Navigator.of(
                                                                          context)
                                                                      .pop(),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  );
                                },
                              ),
                              SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    const SizedBox(height: 6),
                                    if (data.info != null &&
                                        data.info!.savedMusic.isNotEmpty)
                                      ProfileSavedMusicCard(
                                        store: store,
                                        palette: p,
                                        fontFamily: fontFamily,
                                        peerId: pid,
                                        tracks: data.info!.savedMusic,
                                        hasCollectible: hasCollectibleHero,
                                        patternDocId: heroPatternDocId,
                                        patternColor: heroPatternColor != 0
                                            ? _resolveGiftColor(
                                                heroPatternColor)
                                            : Colors.white,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        radius: 20,
                                      ),
                                    if (data.personalChannelId != 0)
                                      PersonalChannelCard(
                                        store: store,
                                        palette: p,
                                        fontFamily: fontFamily,
                                        channelId: data.personalChannelId,
                                        title: data.personalChannelTitle
                                                .isNotEmpty
                                            ? data.personalChannelTitle
                                            : 'Personal Channel',
                                        subscribersCount: data.info
                                                ?.personalChannelSubscribers ??
                                            0,
                                        preview: data
                                                .info?.personalChannelPreview ??
                                            '',
                                        dateUnix:
                                            data.info?.personalChannelDate ?? 0,
                                        photoId:
                                            data.info?.personalChannelPhotoId ??
                                                0,
                                        postMsgId: data.info
                                                ?.personalChannelPostMsgId ??
                                            0,
                                        colorIndex: data.colorIndex,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        radius: 20,
                                        onTap: () {
                                          Navigator.of(context).pop();
                                          store.openChat(
                                              data.personalChannelId);
                                        },
                                      ),
                                    if (infoRows.isNotEmpty)
                                      ExteraSectionCard(
                                        palette: p,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        radius: 20,
                                        showDividers: showLineDivider,
                                        dividerIndent: 16.0,
                                        children: infoRows,
                                      ),
                                    if (admin != null &&
                                        (admin.canEditInfo ||
                                            admin.historyTtl > 0))
                                      ProfileAutoDeleteTtlCard(
                                        palette: p,
                                        fontFamily: fontFamily,
                                        cardRadius: 20,
                                        historyTtl: admin.historyTtl,
                                        canEdit: admin.canEditInfo,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        onChanged: (ttl) {
                                          store.updateChatAdmin(
                                            pid,
                                            'set_history_ttl',
                                            extra: <String, dynamic>{
                                              'period': ttl,
                                            },
                                          );
                                        },
                                      ),
                                    if (isGroupOrChannel &&
                                        ((admin != null &&
                                                (isGroupOrChannelAdmin ||
                                                    admin.canGetStatistics)) ||
                                            data.peerKind == 'channel'))
                                      ExteraSectionCard(
                                        palette: p,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        radius: 20,
                                        showDividers: showLineDivider,
                                        dividerIndent: 16.0,
                                        children: <Widget>[
                                          if (isGroupOrChannelAdmin &&
                                              admin != null &&
                                              (admin.canBanUsers ||
                                                  admin.canManageAdmins ||
                                                  admin.canInvite))
                                            ExteraSettingsRow(
                                              palette: p,
                                              fontFamily: fontFamily,
                                              icon: 'profile',
                                              title: 'Join Requests',
                                              subtitle:
                                                  admin.pendingRequestsCount > 0
                                                      ? '${admin.pendingRequestsCount} pending'
                                                      : 'Review pending requests',
                                              trailing:
                                                  admin.pendingRequestsCount > 0
                                                      ? Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 8,
                                                            vertical: 3,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: p.accent,
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        999),
                                                          ),
                                                          child: Text(
                                                            '${admin.pendingRequestsCount}',
                                                            style: TextStyle(
                                                              color: p.onAccent,
                                                              fontSize: 11.2,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              fontFamily:
                                                                  fontFamily,
                                                            ),
                                                          ),
                                                        )
                                                      : SolarIcon(
                                                          'chevron_right',
                                                          size: 17,
                                                          color:
                                                              p.iconSecondary,
                                                        ),
                                              onTap: () => showChatAdminModal(
                                                context,
                                                store,
                                                pid,
                                                initialTab: 6,
                                              ),
                                            ),
                                          if (isGroupOrChannelAdmin &&
                                              admin != null &&
                                              (admin.isChannel ||
                                                  admin.isMegagroup))
                                            ExteraSettingsRow(
                                              palette: p,
                                              fontFamily: fontFamily,
                                              icon: 'history',
                                              title: 'Admin Log',
                                              subtitle: 'Recent admin actions',
                                              trailing: SolarIcon(
                                                'chevron_right',
                                                size: 17,
                                                color: p.iconSecondary,
                                              ),
                                              onTap: () => showChatAdminModal(
                                                context,
                                                store,
                                                pid,
                                                initialTab: 7,
                                              ),
                                            ),
                                          if (admin != null &&
                                              admin.canGetStatistics)
                                            ExteraSettingsRow(
                                              palette: p,
                                              fontFamily: fontFamily,
                                              icon: 'settings_data',
                                              title: 'Channel Statistics',
                                              subtitle:
                                                  'Growth, views & engagement',
                                              trailing: SolarIcon(
                                                'chevron_right',
                                                size: 17,
                                                color: p.iconSecondary,
                                              ),
                                              onTap: () =>
                                                  ChannelStatsModal.show(
                                                context,
                                                store,
                                                pid,
                                              ),
                                            ),
                                          if (data.peerKind == 'channel' ||
                                              (admin?.isMegagroup ?? false))
                                            ExteraSettingsRow(
                                              palette: p,
                                              fontFamily: fontFamily,
                                              icon: 'settings_premium',
                                              title: 'Boosts',
                                              subtitle:
                                                  'Support channel level & perks',
                                              trailing: SolarIcon(
                                                'chevron_right',
                                                size: 17,
                                                color: p.iconSecondary,
                                              ),
                                              onTap: () => showBoostsModal(
                                                context,
                                                store,
                                                pid,
                                              ),
                                            ),
                                        ],
                                      ),
                                    if (similarChannels.isNotEmpty)
                                      ProfileSimilarChannelsStripCard(
                                        store: store,
                                        palette: p,
                                        fontFamily: fontFamily,
                                        cardRadius: 20,
                                        avatarCorners: config.avatarCorners,
                                        channels: similarChannels,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        onTapChannel: (ch) {
                                          Navigator.of(context).pop();
                                          store.openChat(ch.peerId);
                                        },
                                      ),
                                    if (showAddToContactsCard)
                                      ProfileAddToContactsCard(
                                        palette: p,
                                        fontFamily: fontFamily,
                                        cardRadius: 20,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        onTap: () => showPeerContactEditorDialog(
                                          context,
                                          store,
                                          peerTitle: data.title,
                                          phone: data.phone,
                                          isEdit: false,
                                        ),
                                      ),
                                    if (showInlineMembersCard)
                                      ProfileInlineMembersCard(
                                        store: store,
                                        palette: p,
                                        fontFamily: fontFamily,
                                        cardRadius: 20,
                                        avatarCorners: config.avatarCorners,
                                        members: participants,
                                        canAddMembers: data.peerKind == 'group' ||
                                            (admin?.canInvite ?? false),
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        onAddMembers: () => showChatAdminModal(
                                          context,
                                          store,
                                          pid,
                                          initialTab: 1,
                                        ),
                                        onTapMember: (m) =>
                                            showPeerProfileModal(
                                          context,
                                          store,
                                          peerId: m.peerId,
                                        ),
                                      ),
                                    const SizedBox(height: 4),
                                  ],
                                ),
                              ),
                              if (tabs.isNotEmpty) ...<Widget>[
                                SliverPersistentHeader(
                                  pinned: true,
                                  delegate: _ProfileTabBarHeaderDelegate(
                                    height: 54,
                                    backgroundColor: Colors.transparent,
                                    dividerColor: Colors.transparent,
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          14, 6, 14, 6),
                                      child: ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        child: BackdropFilter(
                                          filter: ui.ImageFilter.blur(
                                            sigmaX: useBlur ? 18 : 0,
                                            sigmaY: useBlur ? 18 : 0,
                                            tileMode: TileMode.clamp,
                                          ),
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: p.settingsCard.withValues(
                                                alpha: p.isDark ? 0.84 : 0.90,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border: Border.all(
                                                color: Colors.white.withValues(
                                                  alpha: p.isDark ? 0.12 : 0.55,
                                                ),
                                                width: 0.8,
                                              ),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 4,
                                            ),
                                            child: _SlidingProfileTabBar(
                                              tabs: tabs,
                                              activeTab: _activeTab,
                                              palette: p,
                                              fontFamily: fontFamily,
                                              store: store,
                                              giftThumbDocIds: giftTabThumbs,
                                              onSelectTab: (tab) => _selectTab(
                                                tab,
                                                tabs: tabs,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.fromLTRB(14, 4, 14, 20),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: <Widget>[
                                        DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: p.settingsCard,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            child: AnimatedSwitcher(
                                              duration: ExteraMotion.duration(
                                                context,
                                                const Duration(
                                                    milliseconds: 200),
                                              ),
                                              switchInCurve:
                                                  Curves.easeOutCubic,
                                              switchOutCurve: Curves.easeIn,
                                              transitionBuilder:
                                                  (child, animation) {
                                                final isIncoming = child.key ==
                                                    ValueKey<_ProfileTab>(
                                                        _activeTab);
                                                final beginOffset = Offset(
                                                  isIncoming
                                                      ? _tabSwitchDir * 0.06
                                                      : -_tabSwitchDir * 0.06,
                                                  0.0,
                                                );
                                                return FadeTransition(
                                                  opacity: animation,
                                                  child: SlideTransition(
                                                    position: Tween<Offset>(
                                                      begin: beginOffset,
                                                      end: Offset.zero,
                                                    ).animate(animation),
                                                    child: child,
                                                  ),
                                                );
                                              },
                                              child: KeyedSubtree(
                                                key: ValueKey<_ProfileTab>(
                                                    _activeTab),
                                                child: _buildTabBody(
                                                  context,
                                                  store,
                                                  pid,
                                                  p,
                                                  config,
                                                  fontFamily,
                                                  gifts,
                                                  commonGroups,
                                                  isSelf: data.isSelf,
                                                  canAddMembers: data.peerKind ==
                                                          'group' ||
                                                      (admin?.canInvite ??
                                                          false),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (canBlockPeer) ...<Widget>[
                                          const SizedBox(height: 12),
                                          ExteraSectionCard(
                                            palette: p,
                                            margin: EdgeInsets.zero,
                                            radius: 20,
                                            showDividers: false,
                                            children: <Widget>[
                                              ExteraDestructiveRow(
                                                palette: p,
                                                fontFamily: fontFamily,
                                                icon: 'block',
                                                title: isBlocked
                                                    ? 'Unblock User'
                                                    : 'Block User',
                                                onTap: () =>
                                                    _togglePeerBlocked(pid),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ] else if (canBlockPeer)
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        14, 8, 14, 20),
                                    child: ExteraSectionCard(
                                      palette: p,
                                      margin: EdgeInsets.zero,
                                      radius: 20,
                                      showDividers: false,
                                      children: <Widget>[
                                        ExteraDestructiveRow(
                                          palette: p,
                                          fontFamily: fontFamily,
                                          icon: 'block',
                                          title: isBlocked
                                              ? 'Unblock User'
                                              : 'Block User',
                                          onTap: () => _togglePeerBlocked(pid),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (_moreMenuOpen)
                          Positioned(
                            top: 58,
                            right: 14,
                            child: GlassSurface(
                              palette: p,
                              baseColor: p.elevatedBg,
                              surfaceStyle: config.glassSurfaceStyle ==
                                      GlassSurfaceStyle.solid
                                  ? GlassSurfaceStyle.frosted
                                  : config.glassSurfaceStyle,
                              outlineStyle: config.glassOutlineStyle,
                              borderRadius: BorderRadius.circular(20),
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: SizedBox(
                                width: 232,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    for (final item in overflowItems)
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () {
                                          setState(() => _moreMenuOpen = false);
                                          item.onTap();
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 10,
                                          ),
                                          child: Row(
                                            children: <Widget>[
                                              SolarIcon(
                                                item.icon,
                                                size: 17,
                                                color: item.destructive
                                                    ? const Color(0xFFEF4444)
                                                    : p.iconPrimary,
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  item.label,
                                                  style: TextStyle(
                                                    color: item.destructive
                                                        ? const Color(0xFFEF4444)
                                                        : p.textPrimary,
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w500,
                                                    fontFamily: fontFamily,
                                                    fontFamilyFallback:
                                                        ExteraTypography
                                                            .fallbackChain,
                                                  ),
                                                ),
                                              ),
                                              if (item.trailingChevron) ...<Widget>[
                                                const SizedBox(width: 6),
                                                SolarIcon(
                                                  'chevron_right',
                                                  size: 14,
                                                  color: p.iconSecondary,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (data.isSelf && _activeTab == _ProfileTab.gifts)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 14,
                            child: Center(
                              child: ProfileSendGiftsCtaPill(
                                palette: p,
                                fontFamily: fontFamily,
                                onTap: () => showSendStarGiftModal(
                                  context,
                                  store,
                                  peerId: 0,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTabBody(
    BuildContext context,
    ChatStore store,
    int peerId,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    List<StarGiftItem> gifts,
    List<CommonGroupItem> commonGroups, {
    required bool isSelf,
    bool canAddMembers = false,
  }) {
    switch (_activeTab) {
      case _ProfileTab.posts:
        final stories = store.peerStoriesFor(peerId).isNotEmpty
            ? store.peerStoriesFor(peerId)
            : (isSelf ? store.storySavedProfile : const <StoryItem>[]);
        if (stories.isEmpty) {
          return _EmptyTabState(
            icon: 'photo',
            title: 'No posts yet...',
            subtitle: isSelf
                ? 'Publish photos and videos to display on your profile page'
                : 'Story posts published to this profile will appear here.',
            palette: p,
            fontFamily: fontFamily,
            actionButton: isSelf
                ? ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'camera',
                    label: 'Add a post',
                    radius: 999,
                    height: 40,
                    onTap: () => StoryComposerModal.show(
                      context,
                      store,
                      targetPeerId: peerId,
                    ),
                  )
                : null,
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
            childAspectRatio: 0.72,
          ),
          itemCount: stories.length,
          itemBuilder: (context, index) {
            final story = stories[index];
            return _ProfileStoryGridTile(
              store: store,
              palette: p,
              peerId: peerId,
              story: story,
              fontFamily: fontFamily,
              onTap: () => showStoryViewerDialog(
                context,
                store,
                peerId,
                initialStoryId: story.id,
                archiveStories: stories,
              ),
            );
          },
        );
      case _ProfileTab.archivedPosts:
        final archived = store.storyArchive;
        if (archived.isEmpty) {
          return _EmptyTabState(
            icon: 'archive',
            title: 'No archived posts yet.',
            subtitle: 'Archived profile story posts will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
            childAspectRatio: 0.72,
          ),
          itemCount: archived.length,
          itemBuilder: (context, index) {
            final story = archived[index];
            return _ProfileStoryGridTile(
              store: store,
              palette: p,
              peerId: peerId,
              story: story,
              fontFamily: fontFamily,
              onTap: () => showStoryViewerDialog(
                context,
                store,
                peerId,
                initialStoryId: story.id,
                archiveStories: archived,
              ),
            );
          },
        );
      case _ProfileTab.members:
        final participants = store.chatParticipantsFor(peerId, 'recent');
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (canAddMembers)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: Row(
                  children: <Widget>[
                    Text(
                      participants.isEmpty
                          ? 'Members'
                          : '${formatGroupedInt(participants.length)} ${participants.length == 1 ? 'member' : 'members'}',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const Spacer(),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => showChatAdminModal(
                          context,
                          store,
                          peerId,
                          initialTab: 1,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              SolarIcon('add', size: 13, color: p.accent),
                              const SizedBox(width: 5),
                              Text(
                                'Add Members',
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 11.6,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (participants.isEmpty)
              _EmptyTabState(
                icon: 'group',
                title: 'No Members Loaded',
                subtitle: 'Group members will appear here.',
                palette: p,
                fontFamily: fontFamily,
              )
            else ...<Widget>[
              for (final member in participants)
                _ProfileMemberRow(
                  store: store,
                  palette: p,
                  member: member,
                  avatarCorners: config.avatarCorners,
                  fontFamily: fontFamily,
                  onTap: () => showPeerProfileModal(
                    context,
                    store,
                    peerId: member.peerId,
                  ),
                ),
              const SizedBox(height: 6),
            ],
          ],
        );
      case _ProfileTab.media:
        final items = store.sharedMediaFor(peerId, 'media');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'photo',
            title: 'No Shared Media',
            subtitle: 'Photos and videos from this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final msg = items[index];
            final isVideo =
                msg.mediaType == 'video' || msg.mediaType == 'round';
            return _MediaThumbTile(
              store: store,
              palette: p,
              message: msg,
              isVideo: isVideo,
              fontFamily: fontFamily,
              onTap: () => showMediaViewerDialog(
                context,
                store,
                initialMessage: msg,
                galleryMessages: items,
              ),
            );
          },
        );
      case _ProfileTab.music:
        final items = store.sharedMediaFor(peerId, 'music');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'settings_sounds',
            title: 'No Music Files',
            subtitle: 'Audio tracks shared in this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return ValueListenableBuilder<VoicePlaybackState?>(
          valueListenable: store.voicePlaybackNotifier,
          builder: (context, vp, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final msg in items)
                _MusicListRow(
                  palette: p,
                  message: msg,
                  voicePlayback: vp,
                  fontFamily: fontFamily,
                  onTap: () => store.playAudioFromPlaylist(msg),
                ),
              const SizedBox(height: 6),
            ],
          ),
        );
      case _ProfileTab.gifs:
        final items = store.sharedMediaFor(peerId, 'gifs');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'gif',
            title: 'No GIFs',
            subtitle: 'GIF animations from this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final msg = items[index];
            return _MediaThumbTile(
              store: store,
              palette: p,
              message: msg,
              isVideo: false,
              isGif: true,
              fontFamily: fontFamily,
              onTap: () => showMediaViewerDialog(
                context,
                store,
                initialMessage: msg,
                galleryMessages: items,
              ),
            );
          },
        );
      case _ProfileTab.files:
        final items = store.sharedMediaFor(peerId, 'files');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'file',
            title: 'No Shared Files',
            subtitle: 'Documents shared in this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final msg in items)
              _FileListRow(
                palette: p,
                message: msg,
                newLoadingStyle: config.newLoadingStyle,
                fontFamily: fontFamily,
                onTap: () {
                  if (msg.localFilePath.isNotEmpty) {
                    store.saveMediaToDownloads(msg);
                  } else if (!msg.isDownloading) {
                    store.downloadMedia(msg);
                  }
                },
              ),
            const SizedBox(height: 6),
          ],
        );
      case _ProfileTab.links:
        final items = store.sharedMediaFor(peerId, 'links');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'link',
            title: 'No Shared Links',
            subtitle: 'Links shared in this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final msg in items)
              _LinkListRow(
                palette: p,
                message: msg,
                fontFamily: fontFamily,
                onOpenUrl: (url) {
                  if (url.isNotEmpty) {
                    unawaited(
                      openExternalUrl(url).then((ok) {
                        if (!ok) {
                          Clipboard.setData(ClipboardData(text: url));
                          store.showToast('Link copied');
                        }
                      }),
                    );
                  }
                },
              ),
            const SizedBox(height: 6),
          ],
        );
      case _ProfileTab.voice:
        final items = store.sharedMediaFor(peerId, 'voice');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'voice',
            title: 'No Voice Messages',
            subtitle: 'Voice messages from this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return ValueListenableBuilder<VoicePlaybackState?>(
          valueListenable: store.voicePlaybackNotifier,
          builder: (context, vp, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final msg in items)
                _VoiceListRow(
                  palette: p,
                  message: msg,
                  voicePlayback: vp,
                  fontFamily: fontFamily,
                  onTap: () => store.toggleVoicePlayPause(msg),
                ),
              const SizedBox(height: 6),
            ],
          ),
        );
      case _ProfileTab.gifts:
        final visibleGifts = isSelf
            ? gifts.where((g) => !g.refunded).toList(growable: false)
            : gifts
                .where((g) => !g.hidden && !g.refunded)
                .toList(growable: false);
        final baseList = visibleGifts.isNotEmpty || isSelf ? visibleGifts : gifts;
        final collections = store.starGiftCollectionsFor(peerId);
        final list = _selectedCollectionId == 0
            ? baseList
            : baseList
                .where((g) => g.collectionIds.contains(_selectedCollectionId))
                .toList(growable: false);
        final showCollectionStrip = collections.isNotEmpty || isSelf;
        final animateGifts = store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersPanel);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showCollectionStrip)
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                  children: <Widget>[
                    ProfileGiftCollectionChip(
                      store: store,
                      label: 'All Gifts',
                      selected: _selectedCollectionId == 0,
                      palette: p,
                      fontFamily: fontFamily,
                      animate: animateGifts,
                      onTap: () => setState(() => _selectedCollectionId = 0),
                    ),
                    for (final col in collections)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: ProfileGiftCollectionChip(
                          store: store,
                          label: col.title,
                          iconDocId: col.iconDocId,
                          selected: _selectedCollectionId == col.collectionId,
                          palette: p,
                          fontFamily: fontFamily,
                          animate: animateGifts,
                          onTap: () => setState(
                            () => _selectedCollectionId = col.collectionId,
                          ),
                        ),
                      ),
                    if (isSelf)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ProfileAddCollectionButton(
                          palette: p,
                          fontFamily: fontFamily,
                          onTap: () => _openManageCollectionsModal(
                            peerId,
                            p,
                            config,
                            fontFamily,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (list.isEmpty)
              _EmptyTabState(
                icon: 'gift',
                title: _selectedCollectionId != 0
                    ? 'No Gifts in Collection'
                    : 'No Star Gifts',
                subtitle: _selectedCollectionId != 0
                    ? 'Assign gifts to this collection from their detail sheet.'
                    : 'Gifts displayed on this profile will appear here.',
                palette: p,
                fontFamily: fontFamily,
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(10, 4, 10, isSelf ? 66 : 12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: 112,
                ),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final gift = list[index];
                  return _GiftGridTile(
                    store: store,
                    palette: p,
                    gift: gift,
                    animate: animateGifts,
                    autoAnimate: index < 12,
                    fontFamily: fontFamily,
                    disableNumberRounding: config.disableNumberRounding,
                    streamKey:
                        'profile_grid:$peerId:${gift.savedId.isNotEmpty ? gift.savedId : '${gift.docId}:$index'}',
                    onTap: () => StarGiftDetailModal.show(
                      context,
                      store,
                      gift,
                      peerId: peerId,
                      isOwner: isSelf,
                    ),
                  );
                },
              ),
            if (store.hasMoreStarGiftsFor(peerId))
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: store.starGiftsLoadingMoreFor(peerId)
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 24,
                            enabled: config.newLoadingStyle,
                          ),
                        ),
                      )
                    : ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Load More Gifts',
                        height: 38,
                        onTap: () => store.loadMoreStarGifts(
                          peerId,
                          collectionId: 0,
                        ),
                      ),
              ),
          ],
        );
      case _ProfileTab.groups:
        if (commonGroups.isEmpty) {
          return _EmptyTabState(
            icon: 'group',
            title: 'No Groups in Common',
            subtitle: 'Groups you share with this user will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final group in commonGroups)
              _CommonGroupRow(
                store: store,
                palette: p,
                group: group,
                avatarCorners: config.avatarCorners,
                fontFamily: fontFamily,
                onTap: () {
                  Navigator.of(context).pop();
                  store.openChat(group.peerId);
                },
              ),
            const SizedBox(height: 6),
          ],
        );
    }
  }
}

Color _resolveGiftColor(int raw) {
  if ((raw & 0xFF000000) == 0) {
    return Color(0xFF000000 | raw);
  }
  return Color(raw);
}

BoxDecoration _giftDecoration(
  StarGiftItem gift,
  ExteraPalette p, {
  double radius = 16.0,
}) {
  if (gift.isUnique && (gift.backdropCenter != 0 || gift.backdropEdge != 0)) {
    final center = _resolveGiftColor(
      gift.backdropCenter != 0 ? gift.backdropCenter : gift.backdropEdge,
    );
    final edge = _resolveGiftColor(
      gift.backdropEdge != 0 ? gift.backdropEdge : gift.backdropCenter,
    );
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: RadialGradient(
        center: Alignment.center,
        radius: 0.9,
        colors: <Color>[center, edge],
      ),
    );
  }
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    color: p.isDark
        ? Color.lerp(p.settingsCard, Colors.white, 0.06)
        : Color.lerp(p.settingsCard, p.accent, 0.05),
  );
}

class _GiftStickerPreview extends StatefulWidget {
  const _GiftStickerPreview({
    required this.store,
    required this.gift,
    required this.size,
    required this.animate,
    required this.palette,
    required this.streamKey,
  });

  final ChatStore store;
  final StarGiftItem gift;
  final double size;
  final bool animate;
  final ExteraPalette palette;
  final String streamKey;

  @override
  State<_GiftStickerPreview> createState() => _GiftStickerPreviewState();
}

class _GiftStickerPreviewState extends State<_GiftStickerPreview> {
  @override
  void initState() {
    super.initState();
    if (widget.gift.docId != 0) {
      widget.store.ensureDocThumbById(widget.gift.docId);
    }
  }

  @override
  void didUpdateWidget(covariant _GiftStickerPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.gift.docId != 0 &&
        (oldWidget.store != widget.store ||
            oldWidget.gift.docId != widget.gift.docId)) {
      widget.store.ensureDocThumbById(widget.gift.docId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.gift.docId == 0) {
      return SolarIcon(
        'gift',
        size: widget.size * 0.48,
        color: widget.gift.isUnique ? Colors.white : const Color(0xFFF5A623),
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: widget.store.docThumbByIdNotifier(widget.gift.docId),
      builder: (context, _, __) {
        final thumb = widget.store.docThumbById(widget.gift.docId);
        final fallback = thumb != null
            ? Image.memory(
                thumb,
                width: widget.size,
                height: widget.size,
                cacheWidth: (widget.size * 2).round(),
                cacheHeight: (widget.size * 2).round(),
                fit: BoxFit.contain,
                gaplessPlayback: true,
              )
            : SolarIcon(
                'gift',
                size: widget.size * 0.46,
                color: widget.gift.isUnique
                    ? Colors.white
                    : const Color(0xFFF5A623),
              );
        if (!widget.animate) {
          return fallback;
        }
        return AnimatedMediaFrame(
          store: widget.store,
          streamKey: widget.streamKey,
          docId: widget.gift.docId,
          targetSize: (widget.size * 2).round(),
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          fallbackBytes: thumb,
          placeholder: fallback,
        );
      },
    );
  }
}

class _GiftGridTile extends StatefulWidget {
  const _GiftGridTile({
    required this.store,
    required this.palette,
    required this.gift,
    required this.animate,
    required this.fontFamily,
    required this.streamKey,
    required this.onTap,
    this.autoAnimate = false,
    this.disableNumberRounding = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem gift;
  final bool animate;
  final String fontFamily;
  final String streamKey;
  final VoidCallback onTap;
  final bool autoAnimate;
  final bool disableNumberRounding;

  @override
  State<_GiftGridTile> createState() => _GiftGridTileState();
}

class _GiftGridTileState extends State<_GiftGridTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final gift = widget.gift;
    final numVal = gift.num > 0 ? gift.num : gift.number;
    final isResale = gift.resaleStars > 0 || gift.resaleNanoTon > 0;
    final edgeColor = gift.isUnique &&
            (gift.backdropEdgeColor != 0 || gift.backdropEdge != 0)
        ? _resolveGiftColor(
            gift.backdropEdgeColor != 0
                ? gift.backdropEdgeColor
                : gift.backdropEdge,
          )
        : p.accent;
    final patternTint = gift.backdropPattern != 0
        ? _resolveGiftColor(gift.backdropPattern)
        : Colors.white;

    final String? ribbonLabel;
    final List<Color> ribbonColors;
    if (gift.isUnique && numVal > 0) {
      ribbonLabel = '#$numVal';
      ribbonColors = <Color>[
        edgeColor,
        Color.lerp(edgeColor, patternTint, 0.35) ?? patternTint,
      ];
    } else if (gift.isUnique && isResale) {
      ribbonLabel = 'resale';
      ribbonColors = const <Color>[Color(0xFF2ECC71), Color(0xFF1F9D55)];
    } else {
      ribbonLabel = null;
      ribbonColors = const <Color>[];
    }

    final showSenderAvatar =
        !gift.isUnique && !gift.anonymous && gift.fromPeerId != 0;
    final showPinBadge = gift.pinned && !gift.hidden;
    final showHiddenBadge = gift.hidden;
    final showWornBadge = gift.worn && !showHiddenBadge;

    final bgDecoration = gift.isUnique &&
            (gift.backdropCenter != 0 ||
                gift.backdropEdge != 0 ||
                gift.backdropCenterColor != 0 ||
                gift.backdropEdgeColor != 0)
        ? _giftDecoration(gift, p, radius: 12)
        : BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: p.isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.04),
          );

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _hovered ? 1.03 : 1.0,
            duration: const Duration(milliseconds: 120),
            child: SizedBox(
              height: 112,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  decoration: bgDecoration,
                  child: Stack(
                    children: <Widget>[
                      if (gift.isUnique && gift.patternDocId != 0)
                        Positioned.fill(
                          child: TelegramGiftPatternOverlay(
                            store: widget.store,
                            patternDocId: gift.patternDocId,
                            patternColor: patternTint,
                            small: true,
                            opacityScale: 0.95,
                          ),
                        ),
                      if (gift.isUnique && _hovered && widget.animate)
                        const Positioned.fill(
                          child: GiftSheenOverlay(
                            enabled: true,
                            opacity: 0.16,
                          ),
                        ),
                      Center(
                        child: TelegramGiftStickerThumb(
                          store: widget.store,
                          docId: gift.docId,
                          size: 86,
                          animate: widget.animate &&
                              (_hovered || widget.autoAnimate),
                          streamKey: widget.streamKey,
                          fallbackColor:
                              gift.isUnique ? Colors.white : const Color(0xFFF5A623),
                        ),
                      ),
                      if (ribbonLabel != null)
                        TelegramDiagonalRibbon(
                          label: ribbonLabel,
                          gradientColors: ribbonColors,
                          topOffset: 10,
                          fontSize: 9.2,
                          fontFamily: widget.fontFamily,
                        ),
                      if (showSenderAvatar)
                        Positioned(
                          left: 5,
                          top: 5,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.black.withValues(alpha: 0.28),
                                width: 1.0,
                              ),
                            ),
                            child: PeerAvatar(
                              size: 22,
                              colorIndex: gift.fromPeerId % 7,
                              initials: gift.fromName.isNotEmpty
                                  ? gift.fromName.characters.first.toUpperCase()
                                  : '?',
                              store: widget.store,
                              peerId: gift.fromPeerId,
                              avatarCorners: 11,
                            ),
                          ),
                        ),
                      if (showHiddenBadge || showPinBadge || showWornBadge)
                        Positioned(
                          left: showSenderAvatar ? 31 : 5,
                          top: 5,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (showHiddenBadge)
                                Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD9383A)
                                        .withValues(alpha: 0.88),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: const SolarIcon(
                                    'eye_off',
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                ),
                              if (showPinBadge)
                                Transform.rotate(
                                  angle: -0.15,
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: <Widget>[
                                        Transform.translate(
                                          offset: const Offset(0.6, 1.0),
                                          child: SolarIcon(
                                            'pin',
                                            size: 14,
                                            color: Colors.black
                                                .withValues(alpha: 0.45),
                                          ),
                                        ),
                                        const SolarIcon(
                                          'pin',
                                          size: 14,
                                          color: Colors.white,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              if (showWornBadge) ...<Widget>[
                                if (showPinBadge) const SizedBox(width: 4),
                                Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: p.accent.withValues(alpha: 0.92),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: const SolarIcon(
                                    'filter_crown',
                                    size: 11,
                                    color: Colors.white,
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
          ),
        ),
      ),
    );
  }
}

class _CommonGroupRow extends StatefulWidget {
  const _CommonGroupRow({
    required this.store,
    required this.palette,
    required this.group,
    required this.avatarCorners,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final CommonGroupItem group;
  final double avatarCorners;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_CommonGroupRow> createState() => _CommonGroupRowState();
}

class _CommonGroupRowState extends State<_CommonGroupRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final g = widget.group;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 40,
                colorIndex: g.colorIndex,
                initials: g.initials,
                store: widget.store,
                peerId: g.peerId,
                hasAvatar: g.hasAvatar,
                avatarCorners: widget.avatarCorners,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      g.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.8,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (g.membersCount > 0) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        '${_PeerProfileModalState._formatCount(g.membersCount)} members',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.0,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SolarIcon('chevron_right', size: 16, color: p.iconSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileActionPill extends StatefulWidget {
  const _ProfileActionPill({
    super.key,
    required this.palette,
    required this.transitionMode,
    required this.icon,
    required this.label,
    required this.active,
    required this.fontFamily,
    required this.onTap,
    this.overHero = false,
  });

  final ExteraPalette palette;
  final TransitionMode transitionMode;
  final String icon;
  final String label;
  final bool active;
  final String fontFamily;
  final VoidCallback onTap;
  final bool overHero;

  @override
  State<_ProfileActionPill> createState() => _ProfileActionPillState();
}

class _ProfileActionPillState extends State<_ProfileActionPill> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final curve = widget.transitionMode == TransitionMode.spring
        ? ExteraSprings.snappy
        : Curves.easeOut;
    final duration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 200),
    );
    final Color bg;
    final Color fg;
    final Color labelColor;
    if (widget.overHero) {
      bg = widget.active
          ? Colors.white.withValues(alpha: 0.28)
          : (_hovered
              ? Colors.white.withValues(alpha: 0.22)
              : Colors.black.withValues(alpha: 0.20));
      fg = Colors.white;
      labelColor = Colors.white;
    } else {
      bg = widget.active
          ? p.accentSoft
          : (_hovered
              ? Color.lerp(p.settingsCard, p.accent, p.isDark ? 0.14 : 0.08)!
              : p.settingsCard);
      fg = widget.active ? p.accent : p.iconPrimary;
      labelColor = widget.active ? p.accent : p.textPrimary;
    }
    final radius = _pressed ? 12.0 : 26.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: ExteraSpringTap(
          pressScale: 0.94,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: duration,
            curve: curve,
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(radius),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                SolarIcon(widget.icon, size: 18, color: fg),
                const SizedBox(height: 4),
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileClassicTile extends StatefulWidget {
  const _ProfileClassicTile({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.fontFamily,
    required this.onTap,
  });

  final String icon;
  final String label;
  final bool active;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_ProfileClassicTile> createState() => _ProfileClassicTileState();
}

class _ProfileClassicTileState extends State<_ProfileClassicTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.active
        ? Colors.white.withValues(alpha: 0.24)
        : (_hovered
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.transparent);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.96,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          height: 52,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SolarIcon(widget.icon, size: 18, color: Colors.white),
              const SizedBox(height: 4),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11.0,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileTabBarHeaderDelegate extends SliverPersistentHeaderDelegate {
  _ProfileTabBarHeaderDelegate({
    required this.height,
    required this.backgroundColor,
    required this.dividerColor,
    required this.child,
  });

  final double height;
  final Color backgroundColor;
  final Color dividerColor;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      height: height,
      color: backgroundColor,
      alignment: Alignment.center,
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _ProfileTabBarHeaderDelegate oldDelegate) {
    return oldDelegate.height != height ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.dividerColor != dividerColor ||
        oldDelegate.child != child;
  }
}

class _SlidingProfileTabBar extends StatefulWidget {
  const _SlidingProfileTabBar({
    required this.tabs,
    required this.activeTab,
    required this.palette,
    required this.fontFamily,
    required this.onSelectTab,
    this.store,
    this.giftThumbDocIds = const <int>[],
  });

  final List<({ _ProfileTab tab, String label })> tabs;
  final _ProfileTab activeTab;
  final ExteraPalette palette;
  final String fontFamily;
  final ValueChanged<_ProfileTab> onSelectTab;
  final ChatStore? store;
  final List<int> giftThumbDocIds;

  @override
  State<_SlidingProfileTabBar> createState() => _SlidingProfileTabBarState();
}

class _SlidingProfileTabBarState extends State<_SlidingProfileTabBar> {
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _rowKey = GlobalKey();
  final Map<_ProfileTab, GlobalKey> _tabKeys = <_ProfileTab, GlobalKey>{};
  double _pillLeft = 0.0;
  double _pillWidth = 0.0;
  bool _fadeLeft = false;
  bool _fadeRight = false;

  GlobalKey _keyFor(_ProfileTab tab) =>
      _tabKeys.putIfAbsent(tab, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_syncFade);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncPill();
      _syncFade();
    });
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_syncFade);
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _SlidingProfileTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTab != widget.activeTab ||
        oldWidget.tabs.length != widget.tabs.length ||
        oldWidget.fontFamily != widget.fontFamily ||
        oldWidget.giftThumbDocIds.length != widget.giftThumbDocIds.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncPill();
        if (_scrollCtrl.hasClients) {
          final rowCtx = _rowKey.currentContext;
          final tabCtx = _keyFor(widget.activeTab).currentContext;
          if (rowCtx != null && tabCtx != null) {
            final rowBox = rowCtx.findRenderObject() as RenderBox?;
            final tabBox = tabCtx.findRenderObject() as RenderBox?;
            if (rowBox != null &&
                tabBox != null &&
                rowBox.hasSize &&
                tabBox.hasSize) {
              final pos = _scrollCtrl.position;
              final dx = tabBox.localToGlobal(Offset.zero, ancestor: rowBox).dx;
              final target = (dx +
                      tabBox.size.width * 0.5 -
                      pos.viewportDimension * 0.5)
                  .clamp(0.0, pos.maxScrollExtent);
              if ((target - pos.pixels).abs() >= 0.5) {
                final dur = ExteraMotion.duration(
                  context,
                  const Duration(milliseconds: 220),
                );
                if (dur == Duration.zero) {
                  _scrollCtrl.jumpTo(target);
                } else {
                  _scrollCtrl.animateTo(
                    target,
                    duration: dur,
                    curve: Curves.easeOutCubic,
                  );
                }
              }
            }
          }
        }
        _syncFade();
      });
    }
  }

  void _syncFade() {
    if (!mounted || !_scrollCtrl.hasClients) {
      return;
    }
    final pos = _scrollCtrl.position;
    final nextLeft = pos.pixels > 2.0;
    final nextRight = pos.pixels < (pos.maxScrollExtent - 2.0);
    if (nextLeft != _fadeLeft || nextRight != _fadeRight) {
      setState(() {
        _fadeLeft = nextLeft;
        _fadeRight = nextRight;
      });
    }
  }

  void _syncPill() {
    if (!mounted) {
      return;
    }
    final rowCtx = _rowKey.currentContext;
    final tabCtx = _keyFor(widget.activeTab).currentContext;
    if (rowCtx == null || tabCtx == null) {
      return;
    }
    final rowBox = rowCtx.findRenderObject() as RenderBox?;
    final tabBox = tabCtx.findRenderObject() as RenderBox?;
    if (rowBox == null || tabBox == null || !rowBox.hasSize || !tabBox.hasSize) {
      return;
    }
    final dx = tabBox.localToGlobal(Offset.zero, ancestor: rowBox).dx;
    final w = tabBox.size.width;
    if ((dx - _pillLeft).abs() > 0.25 || (w - _pillWidth).abs() > 0.25) {
      setState(() {
        _pillLeft = dx;
        _pillWidth = w;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final scrollChild = SingleChildScrollView(
      controller: _scrollCtrl,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Stack(
        children: <Widget>[
          if (_pillWidth > 0.0)
            AnimatedPositioned(
              duration: ExteraMotion.duration(
                context,
                const Duration(milliseconds: 240),
              ),
              curve: ExteraSprings.snappy,
              left: _pillLeft,
              top: 0,
              bottom: 0,
              width: _pillWidth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          Row(
            key: _rowKey,
            children: <Widget>[
              for (var i = 0; i < widget.tabs.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 4),
                _TabPill(
                  key: _keyFor(widget.tabs[i].tab),
                  label: widget.tabs[i].label,
                  selected: widget.activeTab == widget.tabs[i].tab,
                  hasSlidingPill: _pillWidth > 0.0,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  store: widget.tabs[i].tab == _ProfileTab.gifts
                      ? widget.store
                      : null,
                  giftThumbDocIds: widget.tabs[i].tab == _ProfileTab.gifts
                      ? widget.giftThumbDocIds
                      : const <int>[],
                  onTap: () => widget.onSelectTab(widget.tabs[i].tab),
                ),
              ],
            ],
          ),
        ],
      ),
    );
    if (!_fadeLeft && !_fadeRight) {
      return scrollChild;
    }
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: <Color>[
          _fadeLeft ? Colors.transparent : Colors.white,
          Colors.white,
          Colors.white,
          _fadeRight ? Colors.transparent : Colors.white,
        ],
        stops: const <double>[0.0, 0.08, 0.92, 1.0],
      ).createShader(bounds),
      child: scrollChild,
    );
  }
}

class _TabPill extends StatefulWidget {
  const _TabPill({
    super.key,
    required this.label,
    required this.selected,
    this.hasSlidingPill = false,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
    this.store,
    this.giftThumbDocIds = const <int>[],
  });

  final String label;
  final bool selected;
  final bool hasSlidingPill;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;
  final ChatStore? store;
  final List<int> giftThumbDocIds;

  @override
  State<_TabPill> createState() => _TabPillState();
}

class _TabPillState extends State<_TabPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bgColor = widget.selected
        ? (widget.hasSlidingPill ? Colors.transparent : p.accentSoft)
        : (_hovered ? p.hoverRow : Colors.transparent);
    final showGiftThumbs =
        widget.store != null && widget.giftThumbDocIds.isNotEmpty;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.96,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 160),
          ),
          curve: ExteraSprings.snappy,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                widget.label,
                style: TextStyle(
                  color: widget.selected ? p.accent : p.textSecondary,
                  fontSize: 12.5,
                  fontWeight:
                      widget.selected ? FontWeight.w600 : FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (showGiftThumbs) ...<Widget>[
                const SizedBox(width: 5),
                SizedBox(
                  width: 16.0 + (widget.giftThumbDocIds.length - 1) * 10.0,
                  height: 16.0,
                  child: Stack(
                    children: <Widget>[
                      for (var i = 0; i < widget.giftThumbDocIds.length; i++)
                        Positioned(
                          left: i * 10.0,
                          top: 0,
                          child: TelegramGiftStickerThumb(
                            store: widget.store!,
                            docId: widget.giftThumbDocIds[i],
                            size: 16,
                            animate: false,
                            streamKey:
                                'tab_gift:${widget.giftThumbDocIds[i]}:$i',
                            fallbackColor: p.accent,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBarIconButton extends StatefulWidget {
  const _TopBarIconButton({
    required this.icon,
    required this.tooltip,
    required this.iconColor,
    required this.hoverColor,
    required this.onTap,
    this.baseColor = Colors.transparent,
    this.size = 34.0,
  });

  final String icon;
  final String tooltip;
  final Color iconColor;
  final Color hoverColor;
  final VoidCallback onTap;
  final Color baseColor;
  final double size;

  @override
  State<_TopBarIconButton> createState() => _TopBarIconButtonState();
}

class _TopBarIconButtonState extends State<_TopBarIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Tooltip(
          message: widget.tooltip,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _hovered ? widget.hoverColor : widget.baseColor,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: 18, color: widget.iconColor),
          ),
        ),
      ),
    );
  }
}

class _IconActionBtn extends StatelessWidget {
  const _IconActionBtn({
    required this.tooltip,
    required this.palette,
    required this.icon,
    required this.onTap,
    this.iconColor,
  });

  final String tooltip;
  final ExteraPalette palette;
  final String icon;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: SolarIcon(
              icon,
              size: 16,
              color: iconColor ?? palette.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CopiedBadge extends StatelessWidget {
  const _CopiedBadge({
    required this.palette,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.accentSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon('check', size: 13, color: palette.accent),
          const SizedBox(width: 4),
          Text(
            'Copied',
            style: TextStyle(
              color: palette.accent,
              fontSize: 11.2,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyTabState extends StatelessWidget {
  const _EmptyTabState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.palette,
    required this.fontFamily,
    this.actionButton,
  });

  final String icon;
  final String title;
  final String subtitle;
  final ExteraPalette palette;
  final String fontFamily;
  final Widget? actionButton;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: p.accentSoft,
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: SolarIcon(icon, size: 20, color: p.accent),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          if (actionButton != null) ...<Widget>[
            const SizedBox(height: 16),
            SizedBox(width: 196, child: actionButton),
          ],
        ],
      ),
    );
  }
}

class _MediaThumbTile extends StatelessWidget {
  const _MediaThumbTile({
    required this.store,
    required this.palette,
    required this.message,
    required this.isVideo,
    required this.fontFamily,
    required this.onTap,
    this.isGif = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ChatMessage message;
  final bool isVideo;
  final String fontFamily;
  final VoidCallback onTap;
  final bool isGif;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final p = palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ValueListenableBuilder<int>(
                valueListenable: store.photoNotifier(m.peerId, m.msgId),
                builder: (context, _, __) {
                  return ValueListenableBuilder<int>(
                    valueListenable: store.docThumbNotifier(m.peerId, m.msgId),
                    builder: (context, _, __) {
                      final bytes = store.photoFor(m.peerId, m.msgId) ??
                          store.docThumbFor(m.peerId, m.msgId);
                      if (bytes != null) {
                        return Image.memory(
                          bytes,
                          cacheWidth: 192,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                          gaplessPlayback: true,
                        );
                      }
                      return ColoredBox(
                        color: p.hoverRow,
                        child: Center(
                          child: SolarIcon(
                            isGif ? 'gif' : (isVideo ? 'video' : 'photo'),
                            size: 22,
                            color: p.iconSecondary,
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              if (isGif)
                Positioned(
                  left: 5,
                  bottom: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x99000000),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'GIF',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.0,
                        fontWeight: FontWeight.w700,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                )
              else if (isVideo)
                Positioned(
                  left: 5,
                  bottom: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x99000000),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const SolarIcon('play', size: 13, color: Colors.white),
                        if (m.durationMs > 0) ...<Widget>[
                          const SizedBox(width: 3),
                          Text(
                            _formatDuration(m.durationMs),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileListRow extends StatefulWidget {
  const _FileListRow({
    required this.palette,
    required this.message,
    required this.newLoadingStyle,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final bool newLoadingStyle;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_FileListRow> createState() => _FileListRowState();
}

class _FileListRowState extends State<_FileListRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;
    final name = m.fileName.isNotEmpty
        ? m.fileName
        : (m.mediaLabel.isNotEmpty ? m.mediaLabel : 'File');
    final sizeText = _formatFileSize(m.fileSize);
    final subtitle = m.isDownloading
        ? (sizeText.isNotEmpty
            ? '$sizeText · ${(m.downloadProgress * 100).round()}%'
            : '${(m.downloadProgress * 100).round()}%')
        : (sizeText.isNotEmpty
            ? sizeText
            : (m.mimeType.isNotEmpty ? m.mimeType : 'Document'));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: SolarIcon('file', size: 18, color: p.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.5,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (m.isDownloading)
                ExteraM3Loader(
                  color: p.accent,
                  size: 18,
                  enabled: widget.newLoadingStyle,
                )
              else
                SolarIcon(
                  m.localFilePath.isNotEmpty ? 'save' : 'download',
                  size: 16,
                  color: _hovered ? p.accent : p.iconSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinkListRow extends StatefulWidget {
  const _LinkListRow({
    required this.palette,
    required this.message,
    required this.fontFamily,
    required this.onOpenUrl,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final String fontFamily;
  final ValueChanged<String> onOpenUrl;

  @override
  State<_LinkListRow> createState() => _LinkListRowState();
}

class _LinkListRowState extends State<_LinkListRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;
    var url = m.webpageUrl.trim();
    if (url.isEmpty) {
      for (final e in m.entities) {
        if (e.type == 'url' || e.type == 'text_url' || e.type == 'custom_url') {
          if (e.data.isNotEmpty) {
            url = e.data.trim();
            break;
          }
          if (e.offset >= 0 && e.offset + e.length <= m.text.length) {
            url = m.text.substring(e.offset, e.offset + e.length).trim();
            break;
          }
        }
      }
    }
    if (url.isEmpty) {
      url = m.text.trim();
    }
    final title = m.webpageTitle.trim().isNotEmpty
        ? m.webpageTitle.trim()
        : (m.webpageSite.trim().isNotEmpty
            ? m.webpageSite.trim()
            : (url.isNotEmpty ? url : 'Link'));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onOpenUrl(url),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: SolarIcon('link', size: 18, color: p.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (url.isNotEmpty && url != title) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.5,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SolarIcon(
                'external',
                size: 14,
                color: _hovered ? p.accent : p.iconSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VoiceListRow extends StatefulWidget {
  const _VoiceListRow({
    required this.palette,
    required this.message,
    required this.voicePlayback,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final VoicePlaybackState? voicePlayback;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_VoiceListRow> createState() => _VoiceListRowState();
}

class _VoiceListRowState extends State<_VoiceListRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;
    final vp = widget.voicePlayback;
    final isCurrent = vp != null &&
        !vp.stopped &&
        vp.peerId == m.peerId &&
        vp.msgId == m.msgId;
    final isPlaying = isCurrent && vp.playing && !vp.paused;

    final sender = m.fromName.isNotEmpty
        ? m.fromName
        : (m.isOut ? 'You' : 'Voice message');
    final totalMs =
        (isCurrent && vp.durationMs > 0) ? vp.durationMs : m.durationMs;
    final durationLabel = isCurrent
        ? '${_formatDuration(vp.positionMs)} / ${_formatDuration(totalMs)}'
        : _formatDuration(totalMs);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isPlaying ? p.accent : p.accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  isPlaying ? 'pause' : 'play',
                  size: 16,
                  color: isPlaying ? Colors.white : p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      sender,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      durationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isCurrent ? p.accent : p.textSecondary,
                        fontSize: 11.5,
                        fontWeight:
                            isCurrent ? FontWeight.w600 : FontWeight.w400,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatDuration(int durationMs) {
  final totalSec = (durationMs / 1000).floor();
  final mins = totalSec ~/ 60;
  final secs = totalSec % 60;
  return '$mins:${secs.toString().padLeft(2, '0')}';
}

String _formatFileSize(int bytes) {
  if (bytes <= 0) {
    return '';
  }
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

class _ProfileBioRow extends StatefulWidget {
  const _ProfileBioRow({
    required this.palette,
    required this.fontFamily,
    required this.value,
    required this.label,
    required this.copied,
    required this.onTap,
    this.onTapUsername,
    this.onTapUrl,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String value;
  final String label;
  final bool copied;
  final VoidCallback onTap;
  final ValueChanged<String>? onTapUsername;
  final ValueChanged<String>? onTapUrl;

  @override
  State<_ProfileBioRow> createState() => _ProfileBioRowState();
}

class _ProfileBioRowState extends State<_ProfileBioRow> {
  static final RegExp _kEntityRegex = RegExp(
    r'(https?:\/\/[^\s]+|t\.me\/[^\s]+|@[A-Za-z0-9_]{3,})',
    caseSensitive: false,
  );

  bool _hovered = false;
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  List<InlineSpan> _buildRichBioSpans(TextStyle baseStyle, Color linkColor) {
    _disposeRecognizers();
    final raw = widget.value;
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _kEntityRegex.allMatches(raw)) {
      if (match.start > cursor) {
        spans.addAll(
          buildAppleEmojiSpans(
            raw.substring(cursor, match.start),
            style: baseStyle,
          ),
        );
      }
      var token = match.group(0)!;
      var trailing = '';
      while (token.isNotEmpty &&
          RegExp(r'[.,;:!?\)\]]').hasMatch(token[token.length - 1])) {
        trailing = token[token.length - 1] + trailing;
        token = token.substring(0, token.length - 1);
      }
      if (token.isNotEmpty) {
        final isMention = token.startsWith('@');
        final recognizer = TapGestureRecognizer()
          ..onTap = () {
            if (isMention) {
              if (widget.onTapUsername != null) {
                widget.onTapUsername!(token);
              }
            } else {
              final url =
                  token.toLowerCase().startsWith('http') ? token : 'https://$token';
              if (widget.onTapUrl != null) {
                widget.onTapUrl!(url);
              }
            }
          };
        _recognizers.add(recognizer);
        spans.add(
          TextSpan(
            text: token,
            style: baseStyle.copyWith(color: linkColor),
            recognizer: recognizer,
          ),
        );
      }
      if (trailing.isNotEmpty) {
        spans.add(TextSpan(text: trailing, style: baseStyle));
      }
      cursor = match.end;
    }
    if (cursor < raw.length) {
      spans.addAll(
        buildAppleEmojiSpans(raw.substring(cursor), style: baseStyle),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final baseStyle = TextStyle(
      color: p.textPrimary,
      fontSize: 14.0,
      fontWeight: FontWeight.w400,
      height: 1.32,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: _buildRichBioSpans(baseStyle, p.accent),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (widget.copied)
                _CopiedBadge(palette: p, fontFamily: widget.fontFamily)
              else
                AnimatedOpacity(
                  opacity: _hovered ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 120),
                  child: SolarIcon('copy', size: 15, color: p.iconSecondary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileMemberRow extends StatefulWidget {
  const _ProfileMemberRow({
    required this.store,
    required this.palette,
    required this.member,
    required this.avatarCorners,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ChatParticipantItem member;
  final double avatarCorners;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_ProfileMemberRow> createState() => _ProfileMemberRowState();
}

class _ProfileMemberRowState extends State<_ProfileMemberRow> {
  bool _hovered = false;

  String? _badgeLabel(ChatParticipantItem m) {
    if (m.role == 'creator') {
      return m.rank.isNotEmpty ? m.rank : 'Owner';
    }
    if (m.role == 'admin') {
      return m.rank.isNotEmpty ? m.rank : 'Admin';
    }
    if (m.rank.isNotEmpty) {
      return m.rank;
    }
    return null;
  }

  Color _badgeColor(ChatParticipantItem m, ExteraPalette p) {
    if (m.role == 'creator') {
      return const Color(0xFF8E6CEF);
    }
    if (m.role == 'admin') {
      return const Color(0xFF2A82F0);
    }
    return p.accent;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.member;
    final displayName = m.name.trim().isNotEmpty ? m.name.trim() : 'User';
    final badge = _badgeLabel(m);
    final fallbackSub = m.username.isNotEmpty
        ? '@${m.username}'
        : (m.role == 'creator'
            ? 'Owner'
            : (m.role == 'admin' ? 'Admin' : 'Member'));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 40,
                colorIndex: m.colorIndex,
                initials: m.initials,
                store: widget.store,
                peerId: m.peerId,
                hasAvatar: m.hasAvatar,
                avatarCorners: widget.avatarCorners,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          displayName,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    ValueListenableBuilder<({bool isOnline, String onlineText})>(
                      valueListenable: widget.store.onlineNotifier(m.peerId),
                      builder: (context, _, __) {
                        final isOnline = widget.store.isPeerOnline(m.peerId);
                        final onlineText = widget.store.onlineTextFor(m.peerId);
                        final subtitle = onlineText.isNotEmpty
                            ? onlineText
                            : (isOnline ? 'online' : fallbackSub);
                        final onlineVisual =
                            isOnline || subtitle == 'online';
                        return Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color:
                                onlineVisual ? p.onlineDot : p.textSecondary,
                            fontSize: 12.0,
                            fontWeight: onlineVisual
                                ? FontWeight.w500
                                : FontWeight.w400,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              if (badge != null) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _badgeColor(m, p).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _badgeColor(m, p),
                      fontSize: 10.8,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileBalancePill extends StatefulWidget {
  const ProfileBalancePill({
    super.key,
    required this.tonNano,
    required this.fontFamily,
    required this.onTap,
  });

  final int tonNano;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<ProfileBalancePill> createState() => _ProfileBalancePillState();
}

class _ProfileBalancePillState extends State<ProfileBalancePill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered
                ? Colors.black.withValues(alpha: 0.34)
                : Colors.black.withValues(alpha: 0.24),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Balance:',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                ),
              ),
              const SizedBox(width: 5),
              const SizedBox(
                width: 12,
                height: 12,
                child: CustomPaint(painter: _ProfileTonPainter()),
              ),
              const SizedBox(width: 4),
              Text(
                formatTonCompact(widget.tonNano),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.4,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                ),
              ),
              const SizedBox(width: 3),
              SolarIcon(
                'chevron_right',
                size: 13,
                color: Colors.white.withValues(alpha: 0.80),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileTonPainter extends CustomPainter {
  const _ProfileTonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.22, h * 0.14)
      ..lineTo(w * 0.78, h * 0.14)
      ..lineTo(w * 0.96, h * 0.42)
      ..lineTo(w * 0.50, h * 0.92)
      ..lineTo(w * 0.04, h * 0.42)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF9CD4FF)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _ProfileTonPainter oldDelegate) => false;
}

class ProfileBackgroundEmojiLayer extends StatelessWidget {
  const ProfileBackgroundEmojiLayer({
    super.key,
    required this.store,
    required this.emojiId,
    required this.heroCenter,
    required this.heroEdge,
  });

  final ChatStore store;
  final int emojiId;
  final Color heroCenter;
  final Color heroEdge;

  static const List<({double fx, double fy, double size, double alpha, double angle})>
      _slots = <({double fx, double fy, double size, double alpha, double angle})>[
    (fx: 0.08, fy: 0.18, size: 22, alpha: 0.24, angle: -0.25),
    (fx: 0.23, fy: 0.10, size: 18, alpha: 0.18, angle: 0.18),
    (fx: 0.36, fy: 0.14, size: 20, alpha: 0.20, angle: -0.14),
    (fx: 0.64, fy: 0.12, size: 20, alpha: 0.20, angle: 0.22),
    (fx: 0.78, fy: 0.10, size: 18, alpha: 0.18, angle: -0.18),
    (fx: 0.91, fy: 0.22, size: 22, alpha: 0.24, angle: 0.28),
    (fx: 0.14, fy: 0.44, size: 20, alpha: 0.22, angle: 0.16),
    (fx: 0.28, fy: 0.34, size: 18, alpha: 0.16, angle: -0.22),
    (fx: 0.72, fy: 0.34, size: 18, alpha: 0.16, angle: 0.20),
    (fx: 0.86, fy: 0.44, size: 20, alpha: 0.22, angle: -0.16),
    (fx: 0.06, fy: 0.68, size: 18, alpha: 0.18, angle: 0.26),
    (fx: 0.22, fy: 0.62, size: 16, alpha: 0.15, angle: -0.15),
    (fx: 0.78, fy: 0.62, size: 16, alpha: 0.15, angle: 0.14),
    (fx: 0.93, fy: 0.70, size: 18, alpha: 0.18, angle: -0.24),
  ];

  @override
  Widget build(BuildContext context) {
    if (emojiId == 0) {
      return CustomPaint(
        painter: _ProfileBackdropPatternPainter(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      );
    }
    final isVeryDark =
        heroCenter.computeLuminance() < 0.08 && heroEdge.computeLuminance() < 0.06;
    final tint = isVeryDark
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.black.withValues(alpha: 0.85);
    return ValueListenableBuilder<int>(
      valueListenable: store.docThumbByIdNotifier(emojiId),
      builder: (context, _, __) {
        store.ensureDocThumbById(emojiId);
        final thumb = store.docThumbById(emojiId);
        return LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
              return const SizedBox.shrink();
            }
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                for (final slot in _slots)
                  Positioned(
                    left: (w * slot.fx) - (slot.size / 2),
                    top: (h * slot.fy) - (slot.size / 2),
                    child: IgnorePointer(
                      child: Transform.rotate(
                        angle: slot.angle,
                        child: Opacity(
                          opacity: slot.alpha,
                          child: ColorFiltered(
                            colorFilter: ColorFilter.mode(
                              tint,
                              BlendMode.srcIn,
                            ),
                            child: thumb != null
                                ? Image.memory(
                                    thumb,
                                    width: slot.size,
                                    height: slot.size,
                                    cacheWidth: 64,
                                    cacheHeight: 64,
                                    fit: BoxFit.contain,
                                    gaplessPlayback: true,
                                  )
                                : AnimatedCustomEmoji(
                                    store: store,
                                    docId: emojiId,
                                    size: slot.size,
                                    animate: false,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ProfileBackdropPatternPainter extends CustomPainter {
  const _ProfileBackdropPatternPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.30;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    const rings = <({double rx, double ry, int count, double base, double r})>[
      (rx: 74, ry: 52, count: 6, base: 0.3, r: 6.5),
      (rx: 126, ry: 88, count: 10, base: 0.6, r: 7.5),
      (rx: 184, ry: 122, count: 12, base: 0.15, r: 6.0),
    ];
    for (final ring in rings) {
      for (var i = 0; i < ring.count; i++) {
        final angle = ring.base + (i * math.pi * 2 / ring.count);
        final x = cx + math.cos(angle) * ring.rx;
        final y = cy + math.sin(angle) * ring.ry;
        if (y < 8 || y > size.height - 20) continue;
        final r = ring.r;
        final path = Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x + r * 0.2, y - r * 0.2, x + r, y)
          ..quadraticBezierTo(x + r * 0.2, y + r * 0.2, x, y + r)
          ..quadraticBezierTo(x - r * 0.2, y + r * 0.2, x - r, y)
          ..quadraticBezierTo(x - r * 0.2, y - r * 0.2, x, y - r)
          ..close();
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ProfileBackdropPatternPainter oldDelegate) =>
      oldDelegate.color != color;
}

({
  StarGiftItem? backdropGift,
  StarGiftItem? badgeGift,
  List<StarGiftItem> orbitingGifts,
}) prioritizeProfileGifts(List<StarGiftItem> gifts) {
  StarGiftItem? wornBackdrop;
  StarGiftItem? pinnedBackdrop;
  StarGiftItem? anyBackdrop;
  StarGiftItem? wornInStatusGift;

  for (final g in gifts) {
    final hasBackdrop = g.isUnique &&
        (g.backdropCenterColor != 0 ||
            g.backdropEdgeColor != 0 ||
            g.backdropCenter != 0 ||
            g.backdropEdge != 0);
    if (hasBackdrop) {
      if (g.worn && wornBackdrop == null) wornBackdrop = g;
      if (g.pinned && pinnedBackdrop == null) pinnedBackdrop = g;
      anyBackdrop ??= g;
    }
    if (g.wornInStatus && wornInStatusGift == null) {
      wornInStatusGift = g;
    }
  }

  int priority(StarGiftItem g) {
    if (g.worn && g.isUnique) return 0;
    if (g.pinned && g.isUnique) return 1;
    if (g.worn) return 2;
    if (g.pinned) return 3;
    return 4;
  }

  final orbiting = gifts
      .where((g) => g.docId != 0 && (g.pinned || g.worn || g.isUnique))
      .toList(growable: false)
    ..sort((a, b) => priority(a).compareTo(priority(b)));

  return (
    backdropGift: wornBackdrop ?? pinnedBackdrop ?? anyBackdrop,
    badgeGift: wornInStatusGift,
    orbitingGifts: orbiting.take(6).toList(growable: false),
  );
}

class ProfileFloatingGiftsOverlay extends StatelessWidget {
  const ProfileFloatingGiftsOverlay({
    super.key,
    required this.store,
    required this.gifts,
    required this.animate,
    required this.palette,
    this.peerId = 0,
    this.isOwner = false,
    this.surfaceKey = 'orbit',
    this.onTapGift,
  });

  final ChatStore store;
  final List<StarGiftItem> gifts;
  final bool animate;
  final ExteraPalette palette;
  final int peerId;
  final bool isOwner;
  final String surfaceKey;
  final ValueChanged<StarGiftItem>? onTapGift;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cx = w * 0.5;
        final compact = w < 300;
        final r1 = compact ? 74.0 : 94.0;
        final r2 = compact ? 98.0 : 138.0;
        final size = compact ? 24.0 : 28.0;
        final slots = <Offset>[
          Offset(cx - r2, 10),
          Offset(cx + r1, 2),
          Offset(cx - r1 + 6, 52),
          Offset(cx + r2, 34),
          Offset(cx - r2 - 6, 50),
          Offset(cx + r1 - 2, 58),
        ];
        return Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            for (var i = 0; i < gifts.length && i < slots.length; i++)
              Positioned(
                left: (slots[i].dx - size / 2)
                    .clamp(4.0, math.max(4.0, w - size - 4.0)),
                top: slots[i].dy,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      final g = gifts[i];
                      if (onTapGift != null) {
                        onTapGift!(g);
                      } else if (peerId != 0) {
                        StarGiftDetailModal.show(
                          context,
                          store,
                          g,
                          peerId: peerId,
                          isOwner: isOwner,
                        );
                      }
                    },
                    child: Opacity(
                      opacity: 0.94,
                      child: _GiftStickerPreview(
                        store: store,
                        gift: gifts[i],
                        size: size,
                        animate: animate,
                        palette: palette,
                        streamKey:
                            '$surfaceKey:$i:${gifts[i].savedId.isNotEmpty ? gifts[i].savedId : gifts[i].docId}',
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class ProfilePinnedGiftBadge extends StatelessWidget {
  const ProfilePinnedGiftBadge({
    super.key,
    required this.gift,
    required this.fontFamily,
    this.onTap,
    this.maxWidth = 190,
  });

  final StarGiftItem gift;
  final String? fontFamily;
  final VoidCallback? onTap;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final number = gift.num > 0 ? gift.num : gift.number;
    final label = number > 0 ? '${gift.title} #$number' : gift.title;
    final chip = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Colors.white.withValues(alpha: 0.16),
              Colors.black.withValues(alpha: 0.28),
            ],
          ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.28),
            width: 0.85,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: 11.2,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      ),
    );
    if (onTap == null) {
      return chip;
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: chip,
      ),
    );
  }
}

/// Positions [ProfilePinnedGiftBadge] directly centered over the worn gift /
/// emoji-status icon so the caption tracks the gift regardless of name length.
class AnchoredProfileGiftBadge extends StatefulWidget {
  const AnchoredProfileGiftBadge({
    super.key,
    required this.heroKey,
    required this.statusIconKey,
    required this.fallbackRowKey,
    required this.gift,
    required this.fontFamily,
    required this.syncToken,
    this.maxWidth = 190.0,
    this.minTop = 12.0,
    this.gap = 5.0,
    this.opacity = 1.0,
    this.onTap,
  });

  final GlobalKey heroKey;
  final GlobalKey statusIconKey;
  final GlobalKey fallbackRowKey;
  final StarGiftItem gift;
  final String? fontFamily;
  final String syncToken;
  final double maxWidth;
  final double minTop;
  final double gap;
  final double opacity;
  final VoidCallback? onTap;

  @override
  State<AnchoredProfileGiftBadge> createState() =>
      _AnchoredProfileGiftBadgeState();
}

class _AnchoredProfileGiftBadgeState extends State<AnchoredProfileGiftBadge> {
  final GlobalKey _pillKey = GlobalKey();
  double? _left;
  double? _top;
  bool _syncScheduled = false;
  int _retryCount = 0;

  @override
  void initState() {
    super.initState();
    _scheduleSync();
  }

  @override
  void didUpdateWidget(covariant AnchoredProfileGiftBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.syncToken != widget.syncToken ||
        oldWidget.maxWidth != widget.maxWidth ||
        oldWidget.minTop != widget.minTop ||
        oldWidget.gap != widget.gap ||
        oldWidget.gift.id != widget.gift.id) {
      _retryCount = 0;
      _scheduleSync();
    }
  }

  void _scheduleSync() {
    if (_syncScheduled) {
      return;
    }
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (mounted) {
        _measure();
      }
    });
  }

  void _measure() {
    final heroBox =
        widget.heroKey.currentContext?.findRenderObject() as RenderBox?;
    final pillBox = _pillKey.currentContext?.findRenderObject() as RenderBox?;
    final statusBox =
        widget.statusIconKey.currentContext?.findRenderObject() as RenderBox?;
    final fallbackBox =
        widget.fallbackRowKey.currentContext?.findRenderObject() as RenderBox?;
    final useStatus =
        statusBox != null && statusBox.attached && statusBox.hasSize;
    final targetBox = useStatus ? statusBox : fallbackBox;

    if (heroBox == null ||
        !heroBox.attached ||
        !heroBox.hasSize ||
        pillBox == null ||
        !pillBox.attached ||
        !pillBox.hasSize ||
        targetBox == null ||
        !targetBox.attached ||
        !targetBox.hasSize) {
      if (_retryCount < 12) {
        _retryCount++;
        _scheduleSync();
      }
      return;
    }

    final heroW = heroBox.size.width;
    final heroH = heroBox.size.height;
    final pillW = pillBox.size.width;
    final pillH = pillBox.size.height;
    final targetOrigin =
        targetBox.localToGlobal(Offset.zero, ancestor: heroBox);
    final fallbackOrigin =
        (fallbackBox != null && fallbackBox.attached && fallbackBox.hasSize)
            ? fallbackBox.localToGlobal(Offset.zero, ancestor: heroBox)
            : targetOrigin;
    final anchorTopY = math.min(targetOrigin.dy, fallbackOrigin.dy);
    final centerX = useStatus
        ? targetOrigin.dx + targetBox.size.width * 0.5
        : targetOrigin.dx + math.max(0.0, targetBox.size.width - 10.0);
    final nextLeft = (centerX - pillW * 0.5)
        .clamp(10.0, math.max(10.0, heroW - pillW - 10.0))
        .toDouble();
    final nextTop = (anchorTopY - pillH - widget.gap)
        .clamp(widget.minTop, math.max(widget.minTop, heroH - pillH - 6.0))
        .toDouble();

    if (_left == null ||
        _top == null ||
        (_left! - nextLeft).abs() > 0.5 ||
        (_top! - nextTop).abs() > 0.5) {
      setState(() {
        _left = nextLeft;
        _top = nextTop;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _scheduleSync();
    final pill = Opacity(
      opacity: _left == null ? 0.0 : widget.opacity,
      child: KeyedSubtree(
        key: _pillKey,
        child: ProfilePinnedGiftBadge(
          gift: widget.gift,
          fontFamily: widget.fontFamily,
          maxWidth: widget.maxWidth,
          onTap: widget.onTap,
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned(
          left: _left ?? 10.0,
          top: _top ?? widget.minTop,
          child: pill,
        ),
      ],
    );
  }
}

/// Reusable NFT gift tile for profile side panels (e.g. PeerInfoPanel).
class ProfileGiftGridTile extends StatelessWidget {
  const ProfileGiftGridTile({
    super.key,
    required this.store,
    required this.palette,
    required this.gift,
    required this.animate,
    required this.fontFamily,
    required this.streamKey,
    required this.onTap,
    this.autoAnimate = false,
    this.disableNumberRounding = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem gift;
  final bool animate;
  final String fontFamily;
  final String streamKey;
  final VoidCallback onTap;
  final bool autoAnimate;
  final bool disableNumberRounding;

  @override
  Widget build(BuildContext context) {
    return _GiftGridTile(
      store: store,
      palette: palette,
      gift: gift,
      animate: animate,
      fontFamily: fontFamily,
      streamKey: streamKey,
      onTap: onTap,
      autoAnimate: autoAnimate,
      disableNumberRounding: disableNumberRounding,
    );
  }
}

/// Helper to build a synthetic StarGiftItem from PeerInfo.wornCollectible* fields.
StarGiftItem? wornCollectibleGiftFor(PeerInfo? info) {
  if (info == null || info.wornCollectibleId == 0) {
    return null;
  }
  return StarGiftItem(
    id: info.wornCollectibleId,
    uniqueId: info.wornCollectibleId,
    docId: info.wornCollectibleDocId,
    patternDocId: info.wornCollectiblePatternDocId,
    stars: 0,
    message: '',
    date: 0,
    anonymous: false,
    pinned: false,
    upgradable: false,
    limitedCount: 0,
    limitedLeft: 0,
    title: info.wornCollectibleTitle.isNotEmpty
        ? info.wornCollectibleTitle
        : 'Collectible',
    number: 0,
    slug: info.wornCollectibleSlug,
    fromName: '',
    isUnique: true,
    worn: true,
    backdropCenter: info.wornCollectibleCenterColor,
    backdropCenterColor: info.wornCollectibleCenterColor,
    backdropEdge: info.wornCollectibleEdgeColor,
    backdropEdgeColor: info.wornCollectibleEdgeColor,
    backdropPattern: info.wornCollectiblePatternColor,
    backdropText: info.wornCollectibleTextColor,
    ownerPeerId: info.peerId,
  );
}

List<String> secondaryUsernamesFor(PeerInfo? info, String primaryUsername) {
  if (info == null || info.usernames.isEmpty) {
    return const <String>[];
  }
  final primary = primaryUsername.trim().replaceFirst(RegExp(r'^@+'), '').toLowerCase();
  final seen = <String>{if (primary.isNotEmpty) primary};
  final result = <String>[];
  for (final raw in info.usernames) {
    final clean = raw.trim().replaceFirst(RegExp(r'^@+'), '');
    if (clean.isEmpty) {
      continue;
    }
    final key = clean.toLowerCase();
    if (seen.add(key)) {
      result.add('@$clean');
    }
  }
  return result;
}

class ProfileUsernameRow extends StatefulWidget {
  const ProfileUsernameRow({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.primaryUsername,
    required this.secondaryUsernames,
    required this.onTap,
    this.onTapSecondaryUsername,
    this.onTapQr,
    this.copied = false,
    this.trailing,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String primaryUsername;
  final List<String> secondaryUsernames;
  final VoidCallback onTap;
  final ValueChanged<String>? onTapSecondaryUsername;
  final VoidCallback? onTapQr;
  final bool copied;
  final Widget? trailing;

  @override
  State<ProfileUsernameRow> createState() => _ProfileUsernameRowState();
}

class _ProfileUsernameRowState extends State<ProfileUsernameRow> {
  bool _hovered = false;
  final List<TapGestureRecognizer> _secondaryRecognizers =
      <TapGestureRecognizer>[];

  void _disposeSecondaryRecognizers() {
    for (final r in _secondaryRecognizers) {
      r.dispose();
    }
    _secondaryRecognizers.clear();
  }

  @override
  void dispose() {
    _disposeSecondaryRecognizers();
    super.dispose();
  }

  List<InlineSpan> _buildSecondarySpans(ExteraPalette p) {
    _disposeSecondaryRecognizers();
    final spans = <InlineSpan>[
      TextSpan(
        text: 'also ',
        style: TextStyle(
          color: p.textSecondary,
          fontSize: 12.2,
          fontFamily: widget.fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      ),
    ];
    for (var i = 0; i < widget.secondaryUsernames.length; i++) {
      if (i > 0) {
        spans.add(
          TextSpan(
            text: ', ',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.2,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        );
      }
      final u = widget.secondaryUsernames[i];
      TapGestureRecognizer? rec;
      if (widget.onTapSecondaryUsername != null) {
        rec = TapGestureRecognizer()
          ..onTap = () => widget.onTapSecondaryUsername!(u);
        _secondaryRecognizers.add(rec);
      }
      spans.add(
        TextSpan(
          text: u,
          style: TextStyle(
            color: p.accent,
            fontSize: 12.2,
            fontWeight: FontWeight.w500,
            fontFamily: widget.fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
          recognizer: rec,
        ),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final hasSecondary = widget.secondaryUsernames.isNotEmpty;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          color: _hovered ? p.hoverRow : Colors.transparent,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      widget.primaryUsername,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (hasSecondary)
                      Text.rich(
                        TextSpan(children: _buildSecondarySpans(p)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      )
                    else
                      Text(
                        'Username',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.2,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.trailing != null) ...<Widget>[
                const SizedBox(width: 8),
                widget.trailing!,
              ] else ...<Widget>[
                if (widget.copied) ...<Widget>[
                  const SizedBox(width: 8),
                  _CopiedBadge(
                    palette: p,
                    fontFamily: widget.fontFamily ?? '',
                  ),
                ] else ...<Widget>[
                  const SizedBox(width: 8),
                  AnimatedOpacity(
                    opacity: _hovered ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 120),
                    child: SolarIcon('copy', size: 15, color: p.iconSecondary),
                  ),
                ],
                if (widget.onTapQr != null) ...<Widget>[
                  const SizedBox(width: 6),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Tooltip(
                      message: 'QR Code',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onTapQr,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: SolarIcon('qr', size: 22, color: p.accent),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileBusinessHoursRow extends StatefulWidget {
  const ProfileBusinessHoursRow({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.summary,
    this.isOpen,
    this.weekLines = const <String>[],
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String summary;
  final bool? isOpen;
  final List<String> weekLines;

  @override
  State<ProfileBusinessHoursRow> createState() =>
      _ProfileBusinessHoursRowState();
}

class _ProfileBusinessHoursRowState extends State<ProfileBusinessHoursRow> {
  bool _expanded = false;
  bool _hovered = false;

  List<String> _scheduleLines() {
    if (widget.weekLines.isNotEmpty) {
      return widget.weekLines
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
    }
    final raw = widget.summary.trim();
    if (raw.isEmpty) {
      return const <String>[];
    }
    return raw
        .split(RegExp(r'[\n;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }

  ({String day, String hours}) _splitDayLine(String line) {
    final tabIdx = line.indexOf('\t');
    if (tabIdx > 0) {
      return (
        day: line.substring(0, tabIdx).trim(),
        hours: line.substring(tabIdx + 1).trim(),
      );
    }
    final colonMatch = RegExp(r'^([A-Za-z]+)\s*[:\-–]\s*(.+)$').firstMatch(line);
    if (colonMatch != null) {
      return (
        day: colonMatch.group(1)!.trim(),
        hours: colonMatch.group(2)!.trim(),
      );
    }
    return (day: line, hours: '');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final lines = _scheduleLines();
    final hasSchedule = lines.isNotEmpty;
    final statusText = widget.isOpen == null
        ? 'Business Hours'
        : (widget.isOpen! ? 'Open' : 'Closed');
    final statusColor = widget.isOpen == null
        ? p.textPrimary
        : (widget.isOpen! ? const Color(0xFF34C759) : const Color(0xFFEF4444));
    final todaySummary =
        widget.summary.trim().isNotEmpty ? widget.summary.trim() : (lines.isNotEmpty ? lines.first : '');

    return MouseRegion(
      cursor: hasSchedule ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: hasSchedule
            ? () => setState(() => _expanded = !_expanded)
            : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          color: _hovered && hasSchedule ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          statusText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 14.2,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Business hours',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.2,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (todaySummary.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 168),
                      child: Text(
                        todaySummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.2,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ],
                  if (hasSchedule) ...<Widget>[
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _expanded ? 0.75 : 0.25,
                      duration: const Duration(milliseconds: 160),
                      child: SolarIcon(
                        'chevron_right',
                        size: 14,
                        color: p.iconSecondary,
                      ),
                    ),
                  ],
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: (_expanded && lines.isNotEmpty)
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: p.isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : Colors.black.withValues(alpha: 0.03),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              for (var i = 0; i < lines.length; i++) ...<Widget>[
                                if (i > 0) const SizedBox(height: 5),
                                Builder(
                                  builder: (context) {
                                    final parsed = _splitDayLine(lines[i]);
                                    if (parsed.hours.isEmpty) {
                                      return Text(
                                        parsed.day,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 12.2,
                                          fontFamily: widget.fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      );
                                    }
                                    return Row(
                                      children: <Widget>[
                                        Text(
                                          parsed.day,
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 12.2,
                                            fontWeight: FontWeight.w500,
                                            fontFamily: widget.fontFamily,
                                            fontFamilyFallback:
                                                ExteraTypography.fallbackChain,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            parsed.hours,
                                            textAlign: TextAlign.right,
                                            style: TextStyle(
                                              color: p.textSecondary,
                                              fontSize: 12.2,
                                              fontFamily: widget.fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography.fallbackChain,
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PersonalChannelCard extends StatefulWidget {
  const PersonalChannelCard({
    super.key,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.channelId,
    required this.title,
    required this.subscribersCount,
    required this.preview,
    required this.dateUnix,
    required this.colorIndex,
    required this.onTap,
    this.photoId = 0,
    this.postMsgId = 0,
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    this.radius = 20.0,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final int channelId;
  final String title;
  final int subscribersCount;
  final String preview;
  final int dateUnix;
  final int photoId;
  final int postMsgId;
  final int colorIndex;
  final VoidCallback onTap;
  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  State<PersonalChannelCard> createState() => _PersonalChannelCardState();
}

class _PersonalChannelCardState extends State<PersonalChannelCard> {
  static final RegExp _kMediaPrefixRegex = RegExp(
    r'^(Photo|Video|GIF|Sticker|Voice message|Video message|Document|Audio)\b',
  );

  bool _hovered = false;

  String _initials(String name) {
    final t = name.trim();
    if (t.isEmpty) return '#';
    return t.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final subLabel = widget.subscribersCount > 0
        ? '${formatGroupedInt(widget.subscribersCount)} ${widget.subscribersCount == 1 ? 'subscriber' : 'subscribers'}'
        : '';
    final dateLabel = formatChannelPostDate(widget.dateUnix);
    final previewText =
        widget.preview.trim().isNotEmpty ? widget.preview.trim() : 'Open channel';
    final mediaMatch = _kMediaPrefixRegex.firstMatch(previewText);
    final mediaPrefix = mediaMatch?.group(0) ?? '';
    final mediaRest = mediaPrefix.isNotEmpty
        ? previewText.substring(mediaPrefix.length)
        : previewText;
    final hasPostMedia = widget.photoId != 0 || mediaPrefix.isNotEmpty;

    return ExteraSectionCard(
      palette: p,
      margin: widget.margin,
      radius: widget.radius,
      showDividers: false,
      children: <Widget>[
        MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 13),
              color: _hovered ? p.hoverRow : Colors.transparent,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        'Channel',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 13.0,
                          fontWeight: FontWeight.w600,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      if (subLabel.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: p.accent.withValues(alpha: p.isDark ? 0.18 : 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            subLabel,
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 10.8,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      PeerAvatar(
                        size: 44,
                        colorIndex: widget.colorIndex,
                        initials: _initials(widget.title),
                        store: widget.store,
                        peerId: widget.channelId,
                        avatarCorners: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: buildAppleEmojiSpans(
                                        widget.title,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 14.2,
                                          fontWeight: FontWeight.w600,
                                          fontFamily: widget.fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (dateLabel.isNotEmpty) ...<Widget>[
                                  const SizedBox(width: 6),
                                  SolarIcon(
                                    'check_double',
                                    size: 13,
                                    color: p.accent,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    dateLabel,
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 11.4,
                                      fontFamily: widget.fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: <Widget>[
                                if (hasPostMedia) ...<Widget>[
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: widget.postMsgId != 0
                                        ? ValueListenableBuilder<int>(
                                            valueListenable: widget.store
                                                .photoNotifier(
                                                    widget.channelId,
                                                    widget.postMsgId),
                                            builder: (context, _, __) {
                                              return ValueListenableBuilder<int>(
                                                valueListenable: widget.store
                                                    .docThumbNotifier(
                                                        widget.channelId,
                                                        widget.postMsgId),
                                                builder: (context, _, __) {
                                                  final bytes = widget.store
                                                          .photoFor(
                                                              widget.channelId,
                                                              widget
                                                                  .postMsgId) ??
                                                      widget.store.docThumbFor(
                                                          widget.channelId,
                                                          widget.postMsgId);
                                                  if (bytes != null) {
                                                    return Image.memory(
                                                      bytes,
                                                      width: 16,
                                                      height: 16,
                                                      fit: BoxFit.cover,
                                                      gaplessPlayback: true,
                                                    );
                                                  }
                                                  return PeerAvatar(
                                                    size: 16,
                                                    colorIndex:
                                                        widget.colorIndex,
                                                    initials: _initials(
                                                        widget.title),
                                                    store: widget.store,
                                                    peerId: widget.channelId,
                                                    avatarCorners: 4,
                                                  );
                                                },
                                              );
                                            },
                                          )
                                        : PeerAvatar(
                                            size: 16,
                                            colorIndex: widget.colorIndex,
                                            initials: _initials(widget.title),
                                            store: widget.store,
                                            peerId: widget.channelId,
                                            avatarCorners: 4,
                                          ),
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: <InlineSpan>[
                                        if (mediaPrefix.isNotEmpty)
                                          TextSpan(
                                            text: mediaPrefix,
                                            style: TextStyle(
                                              color: p.accent,
                                              fontSize: 12.8,
                                              fontWeight: FontWeight.w500,
                                              fontFamily: widget.fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                        if (mediaRest.isNotEmpty)
                                          ...buildAppleEmojiSpans(
                                            mediaRest,
                                            style: TextStyle(
                                              color: p.textSecondary,
                                              fontSize: 12.8,
                                              fontFamily: widget.fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                      ],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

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

class ProfileHoverCopyRow extends StatefulWidget {
  const ProfileHoverCopyRow({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.copied = false,
    this.showCopyOnHover = true,
    this.persistentTrailing,
    this.icon,
    this.leading,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool copied;
  final bool showCopyOnHover;
  final Widget? persistentTrailing;
  final String? icon;
  final Widget? leading;

  @override
  State<ProfileHoverCopyRow> createState() => _ProfileHoverCopyRowState();
}

class _ProfileHoverCopyRowState extends State<ProfileHoverCopyRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final Widget? trailing;
    if (widget.copied) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (widget.persistentTrailing != null) ...<Widget>[
            widget.persistentTrailing!,
            const SizedBox(width: 6),
          ],
          _CopiedBadge(palette: p, fontFamily: widget.fontFamily),
        ],
      );
    } else if (widget.persistentTrailing != null) {
      trailing = widget.persistentTrailing!;
    } else if (widget.showCopyOnHover) {
      trailing = IgnorePointer(
        child: AnimatedOpacity(
          opacity: _hovered ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 120),
          child: SolarIcon('copy', size: 15, color: p.iconSecondary),
        ),
      );
    } else {
      trailing = null;
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSettingsRow(
        palette: p,
        fontFamily: widget.fontFamily,
        icon: widget.icon,
        leading: widget.leading,
        title: widget.title,
        subtitle: widget.subtitle,
        onTap: widget.onTap,
        trailing: trailing,
      ),
    );
  }
}

Future<void> showRegistrationDateModal(
  BuildContext context, {
  required ExteraPalette palette,
  required ExteraConfig config,
  required int userId,
  String? fontFamily,
}) {
  final est = estimateTelegramRegDate(userId);
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black54,
    builder: (dlgCtx) => ExteraDialogShell(
      palette: palette,
      config: config,
      title: 'Registration Date',
      width: 340,
      maxHeight: 320,
      fontFamily: fontFamily,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                CalendarOutlineIcon(size: 20, color: palette.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    est.label,
                    style: TextStyle(
                      color: palette.accent,
                      fontSize: 18.0,
                      fontWeight: FontWeight.w700,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              est.detail,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 12.6,
                height: 1.4,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 16),
            ExteraPrimaryButton(
              palette: palette,
              fontFamily: fontFamily,
              radius: 12,
              label: 'OK',
              onTap: () => Navigator.of(dlgCtx).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showPeerContactEditorDialog(
  BuildContext context,
  ChatStore store, {
  required String peerTitle,
  required String phone,
  required bool isEdit,
}) async {
  final parts = peerTitle.trim().split(RegExp(r'\s+'));
  final initialFirst = parts.isNotEmpty ? parts.first : '';
  final initialLast = parts.length > 1 ? parts.sublist(1).join(' ') : '';
  final firstCtrl = TextEditingController(text: initialFirst);
  final lastCtrl = TextEditingController(text: initialLast);
  final phoneCtrl = TextEditingController(text: phone);
  String? errorText;

  await showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final p = store.palette;
        final cfg = store.config;
        final ff = ExteraTypography.fontFamily(cfg.fontMode);
        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: isEdit ? 'Edit Contact' : 'Add to Contacts',
          width: 390,
          maxHeight: 460,
          fontFamily: ff,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraTextField(
                  controller: firstCtrl,
                  palette: p,
                  fontFamily: ff,
                  labelText: 'First Name',
                  prefixIcon: 'profile',
                ),
                const SizedBox(height: 10),
                ExteraTextField(
                  controller: lastCtrl,
                  palette: p,
                  fontFamily: ff,
                  labelText: 'Last Name (optional)',
                  prefixIcon: 'profile',
                ),
                const SizedBox(height: 10),
                ExteraTextField(
                  controller: phoneCtrl,
                  palette: p,
                  fontFamily: ff,
                  labelText: 'Phone Number',
                  hintText: '+1234567890',
                  prefixIcon: 'calls',
                ),
                if (errorText != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    errorText!,
                    style: TextStyle(
                      color: p.danger,
                      fontSize: 12.2,
                      fontFamily: ff,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: ff,
                        label: 'Cancel',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: ff,
                        icon: 'check',
                        label: isEdit ? 'Save' : 'Add Contact',
                        onTap: () {
                          final first = firstCtrl.text.trim();
                          final phoneVal = phoneCtrl.text.trim();
                          if (first.isEmpty) {
                            setDialogState(
                              () => errorText = 'First name is required.',
                            );
                            return;
                          }
                          if (phoneVal.isEmpty) {
                            setDialogState(
                              () => errorText =
                                  'Phone number with country code is required.',
                            );
                            return;
                          }
                          store.addContact(
                            phone: phoneVal,
                            firstName: first,
                            lastName: lastCtrl.text.trim(),
                          );
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  firstCtrl.dispose();
  lastCtrl.dispose();
  phoneCtrl.dispose();
}

Future<void> showShareContactModal(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
  required String phone,
  required String username,
  required int colorIndex,
  required String initials,
  required bool hasAvatar,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final formattedPhone = phone.isNotEmpty ? formatPhoneNumber(phone) : '';
  final handle = username.isNotEmpty ? '@${username.replaceFirst(RegExp(r'^@+'), '')}' : '';
  final link = handle.isNotEmpty
      ? 'https://t.me/${handle.substring(1)}'
      : 'tg://user?id=$peerId';

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Share Contact',
      width: 370,
      maxHeight: 380,
      fontFamily: ff,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.settingsCard,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: <Widget>[
                  PeerAvatar(
                    size: 48,
                    colorIndex: colorIndex,
                    initials: initials,
                    store: store,
                    peerId: peerId,
                    hasAvatar: hasAvatar,
                    avatarCorners: cfg.avatarCorners,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text.rich(
                          TextSpan(
                            children: buildAppleEmojiSpans(
                              title,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 15.0,
                                fontWeight: FontWeight.w600,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (formattedPhone.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 2),
                          Text(
                            formattedPhone,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.6,
                              fontFamily: ff,
                            ),
                          ),
                        ],
                        if (handle.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 1),
                          Text(
                            handle,
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 12.4,
                              fontFamily: ff,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'qr',
                    label: 'QR Code',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      showProfileQrModal(
                        context,
                        store,
                        title: title,
                        url: link,
                        subtitle: handle.isNotEmpty ? handle : formattedPhone,
                        peerId: peerId,
                        colorIndex: colorIndex,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'copy',
                    label: 'Copy Info',
                    onTap: () {
                      final lines = <String>[
                        title,
                        if (formattedPhone.isNotEmpty) formattedPhone,
                        if (handle.isNotEmpty) handle,
                        link,
                      ];
                      Clipboard.setData(ClipboardData(text: lines.join('\n')));
                      store.showToast('Contact copied');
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
  );
}

Future<void> showPeerAvatarGallery(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
  required int colorIndex,
  required String initials,
  required bool hasAvatar,
  required bool isSelf,
  required double avatarCorners,
  int dcId = 0,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close avatar gallery',
    barrierColor: const Color(0xE605070B),
    builder: (_) => _PeerAvatarGalleryDialog(
      store: store,
      peerId: peerId,
      title: title,
      colorIndex: colorIndex,
      initials: initials,
      hasAvatar: hasAvatar,
      isSelf: isSelf,
      avatarCorners: avatarCorners,
      dcId: dcId,
    ),
  );
}

class _PeerAvatarGalleryDialog extends StatefulWidget {
  const _PeerAvatarGalleryDialog({
    required this.store,
    required this.peerId,
    required this.title,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.isSelf,
    required this.avatarCorners,
    this.dcId = 0,
  });

  final ChatStore store;
  final int peerId;
  final String title;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isSelf;
  final double avatarCorners;
  final int dcId;

  @override
  State<_PeerAvatarGalleryDialog> createState() =>
      _PeerAvatarGalleryDialogState();
}

class _PeerAvatarGalleryDialogState extends State<_PeerAvatarGalleryDialog> {
  final PageController _pageCtrl = PageController();
  final ScrollController _stripCtrl = ScrollController();
  final GlobalKey _menuKey = GlobalKey();
  int _index = 0;
  int _pickSeq = 0;
  StreamSubscription<BridgeJsonEvent>? _pickSub;

  @override
  void initState() {
    super.initState();
    widget.store.loadPeerPhotos(widget.peerId);
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  @override
  void dispose() {
    _pickSub?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleKey);
    _pageCtrl.dispose();
    _stripCtrl.dispose();
    super.dispose();
  }

  bool _handleKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) {
      return false;
    }
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) {
      return false;
    }
    final photos = widget.store.peerPhotosFor(widget.peerId);
    final total = photos.isEmpty ? 1 : photos.length;
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft && _index > 0) {
      _goToPage(_index - 1);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight &&
        _index < total - 1) {
      _goToPage(_index + 1);
      return true;
    }
    return false;
  }

  void _goToPage(int page) {
    if (!_pageCtrl.hasClients) {
      return;
    }
    _pageCtrl.animateToPage(
      page,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
    _syncStripToIndex(page);
  }

  void _syncStripToIndex(int idx) {
    if (!_stripCtrl.hasClients) {
      return;
    }
    final itemExtent = 50.0;
    final viewportW = _stripCtrl.position.viewportDimension;
    final target = (idx * itemExtent - (viewportW - 44.0) * 0.5)
        .clamp(0.0, _stripCtrl.position.maxScrollExtent);
    _stripCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  String _formatPhotoDate(int unixSec) {
    if (unixSec <= 0) {
      return 'Profile photo';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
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
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$m ${dt.day}, ${dt.year} at $hh:$mm';
  }

  Future<Uint8List?> _encodePng(Uint8List raw) async {
    try {
      final codec = await ui.instantiateImageCodec(raw);
      final frame = await codec.getNextFrame();
      final bd =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      return bd?.buffer.asUint8List();
    } on Object {
      return null;
    }
  }

  Future<bool> _pipeBytesToCommand(
    String cmd,
    List<String> args,
    Uint8List bytes,
  ) async {
    try {
      final proc = await Process.start(cmd, args);
      proc.stdin.add(bytes);
      await proc.stdin.close();
      return (await proc.exitCode) == 0;
    } on Object {
      return false;
    }
  }

  Future<void> _copyPhotoBytes(Uint8List? raw) async {
    if (raw == null || raw.isEmpty) {
      widget.store.showToast('Photo not loaded yet');
      return;
    }
    final pngBytes = await _encodePng(raw);
    if (!mounted) {
      return;
    }
    final bytesToCopy = pngBytes ?? raw;
    var ok = false;
    if (Platform.isLinux) {
      final isWayland =
          (Platform.environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty;
      if (isWayland) {
        ok = await _pipeBytesToCommand(
          'wl-copy',
          const <String>['--type', 'image/png'],
          bytesToCopy,
        );
      }
      if (!ok) {
        ok = await _pipeBytesToCommand(
          'xclip',
          const <String>['-selection', 'clipboard', '-t', 'image/png', '-i'],
          bytesToCopy,
        );
      }
    } else if (Platform.isWindows || Platform.isMacOS) {
      File? tmp;
      try {
        tmp = File(
          '${Directory.systemTemp.path}${Platform.pathSeparator}'
          'extera_avatar_${DateTime.now().microsecondsSinceEpoch}.png',
        );
        await tmp.writeAsBytes(bytesToCopy, flush: true);
        if (Platform.isWindows) {
          final escaped = tmp.path.replaceAll("'", "''");
          final res = await Process.run('powershell', <String>[
            '-NoProfile',
            '-Command',
            "Add-Type -AssemblyName System.Windows.Forms; "
                "[System.Windows.Forms.Clipboard]::SetImage("
                "[System.Drawing.Image]::FromFile('$escaped'))",
          ]);
          ok = res.exitCode == 0;
        } else {
          final escaped = tmp.path.replaceAll('"', '\\"');
          final res = await Process.run('osascript', <String>[
            '-e',
            'set the clipboard to (read (POSIX file "$escaped") as «class PNGf»)',
          ]);
          ok = res.exitCode == 0;
        }
      } on Object {
        ok = false;
      } finally {
        if (tmp != null && tmp.existsSync()) {
          unawaited(tmp.delete().catchError((_) => tmp!));
        }
      }
    }
    widget.store.showToast(
      ok ? 'Photo copied to clipboard' : 'Failed to copy photo',
    );
  }

  Future<void> _saveCurrentBytes(Uint8List? bytes, int photoId) async {
    if (bytes == null || bytes.isEmpty) {
      widget.store.showToast('Photo not loaded yet');
      return;
    }
    final suggested = 'avatar_${widget.peerId}_$photoId.jpg';
    if (!widget.store.coreSettings.askDownloadPath) {
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          '';
      if (home.isNotEmpty) {
        final dlDir = Directory('$home${Platform.pathSeparator}Downloads');
        if (dlDir.existsSync()) {
          final file = File('${dlDir.path}${Platform.pathSeparator}$suggested');
          await file.writeAsBytes(bytes, flush: true);
          widget.store.showToast('Saved to Downloads');
          return;
        }
      }
    }
    final reqId = DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;
    late final VoidCallback listener;
    Timer? timeout;
    listener = () async {
      final payload = widget.store.savePathPickedNotifier.value;
      if (payload == null) {
        return;
      }
      final pickedId = (payload['requestId'] as num?)?.toInt() ?? -1;
      if (pickedId != reqId) {
        return;
      }
      widget.store.savePathPickedNotifier.removeListener(listener);
      timeout?.cancel();
      final destPath = (payload['path'] as String? ?? '').trim();
      if (destPath.isNotEmpty) {
        await File(destPath).writeAsBytes(bytes, flush: true);
        widget.store.showToast('Photo saved');
      }
    };
    timeout = Timer(const Duration(minutes: 5), () {
      widget.store.savePathPickedNotifier.removeListener(listener);
    });
    widget.store.savePathPickedNotifier.addListener(listener);
    widget.store.pickSavePath(reqId, suggestedName: suggested);
  }

  void _shareProfile() {
    final store = widget.store;
    final info = store.profileFor(widget.peerId) ??
        (store.peerInfo?.peerId == widget.peerId ? store.peerInfo : null);
    final rawU = info?.username.trim() ?? '';
    final cleanU = rawU.replaceFirst(RegExp(r'^@+'), '');
    final url = cleanU.isNotEmpty
        ? 'https://t.me/$cleanU'
        : 'tg://user?id=${info?.bareId.isNotEmpty == true ? info!.bareId : widget.peerId}';
    showProfileQrModal(
      context,
      store,
      title: widget.title,
      url: url,
      subtitle: cleanU.isNotEmpty ? '@$cleanU' : null,
      peerId: widget.peerId,
      colorIndex: widget.colorIndex,
    );
  }

  void _uploadNewPhoto() {
    _pickSub?.cancel();
    final reqId = ++_pickSeq;
    _pickSub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'file_picked') {
        return;
      }
      final payloadReqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
      if (payloadReqId != reqId) {
        return;
      }
      _pickSub?.cancel();
      _pickSub = null;
      final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
      final paths = rawPaths.whereType<String>().toList(growable: false);
      if (paths.isNotEmpty) {
        widget.store.uploadProfilePhoto(paths.first);
      }
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: true);
  }

  Future<void> _deletePhoto(PeerPhotoItem photo, int total) async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      title: 'Delete Profile Photo',
      message: 'Remove this profile photo?',
      confirmLabel: 'Delete',
      destructive: true,
      fontFamily: ff,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.deleteProfilePhoto(photo.photoId);
    widget.store.showToast('Profile photo deleted');
    if (total <= 1) {
      Navigator.of(context).pop();
    } else if (_index >= total - 1) {
      setState(() => _index = math.max(0, total - 2));
    }
  }

  void _openGalleryMenu(
    PeerPhotoItem? activePhoto,
    Uint8List? activeBytes,
    int safeIdx,
    int count,
  ) {
    final store = widget.store;
    showAnchoredGlassPopup(
      context,
      store,
      anchorKey: _menuKey,
      width: 214,
      items: <({
        String icon,
        String label,
        bool destructive,
        bool trailingChevron,
        VoidCallback onTap,
      })>[
        (
          icon: 'save',
          label: 'Save to Gallery',
          destructive: false,
          trailingChevron: false,
          onTap: () => _saveCurrentBytes(
            activeBytes,
            activePhoto?.photoId ?? 0,
          ),
        ),
        (
          icon: 'copy',
          label: 'Copy Photo',
          destructive: false,
          trailingChevron: false,
          onTap: () => _copyPhotoBytes(activeBytes),
        ),
        (
          icon: 'share',
          label: 'Share',
          destructive: false,
          trailingChevron: false,
          onTap: _shareProfile,
        ),
        if (widget.isSelf) ...<({
          String icon,
          String label,
          bool destructive,
          bool trailingChevron,
          VoidCallback onTap,
        })>[
          if (activePhoto != null &&
              safeIdx > 0 &&
              !activePhoto.isCurrent &&
              activePhoto.photoId != 0)
            (
              icon: 'check_circle',
              label: 'Set as Main',
              destructive: false,
              trailingChevron: false,
              onTap: () {
                store.setMainProfilePhoto(activePhoto.photoId);
                store.showToast('Main photo updated');
              },
            ),
          (
            icon: 'camera',
            label: 'Upload Photo',
            destructive: false,
            trailingChevron: false,
            onTap: _uploadNewPhoto,
          ),
          if (activePhoto != null && activePhoto.photoId != 0)
            (
              icon: 'delete',
              label: 'Delete',
              destructive: true,
              trailingChevron: false,
              onTap: () => _deletePhoto(activePhoto, count),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.store.peerInfoTick,
        widget.store.peerPhotosTick,
        widget.store.shellTick,
      ]),
      builder: (context, _) {
        final store = widget.store;
        final cfg = store.config;
        final ff = ExteraTypography.fontFamily(cfg.fontMode);
        final photos = store.peerPhotosFor(widget.peerId);
        final count = photos.isEmpty ? 1 : photos.length;
        final safeIdx = _index.clamp(0, count - 1);
        final activePhoto = photos.isNotEmpty ? photos[safeIdx] : null;
        final activeBytes = activePhoto != null
            ? (store.peerPhotoBytesFor(widget.peerId, activePhoto.photoId) ??
                (activePhoto.isCurrent
                    ? store.avatarFor(
                        widget.peerId,
                        hasAvatar: widget.hasAvatar,
                      )
                    : null))
            : store.avatarFor(widget.peerId, hasAvatar: widget.hasAvatar);
        final resolvedInfo = store.profileFor(widget.peerId) ??
            (store.peerInfo?.peerId == widget.peerId ? store.peerInfo : null);
        final resolvedDcId =
            widget.dcId > 0 ? widget.dcId : (resolvedInfo?.dcId ?? 0);
        final dateLabel = activePhoto != null
            ? _formatPhotoDate(activePhoto.date)
            : 'Profile photo';
        final subtitle = resolvedDcId > 0
            ? '$dateLabel, DC$resolvedDcId'
            : dateLabel;

        return Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).pop(),
                  child: const SizedBox.expand(),
                ),
                PageView.builder(
                  controller: _pageCtrl,
                  itemCount: count,
                  onPageChanged: (i) {
                    setState(() => _index = i);
                    _syncStripToIndex(i);
                  },
                  itemBuilder: (context, idx) {
                    final item = photos.isNotEmpty ? photos[idx] : null;
                    return Center(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          68,
                          84,
                          68,
                          photos.length > 1 ? 94 : 64,
                        ),
                        child: InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 4.0,
                          child: item != null
                              ? ValueListenableBuilder<int>(
                                  valueListenable: store.peerPhotoNotifier(
                                    widget.peerId,
                                    item.photoId,
                                  ),
                                  builder: (context, _, __) {
                                    final bytes = store.peerPhotoBytesFor(
                                          widget.peerId,
                                          item.photoId,
                                        ) ??
                                        (item.isCurrent
                                            ? store.avatarFor(
                                                widget.peerId,
                                                hasAvatar: widget.hasAvatar,
                                              )
                                            : null);
                                    if (bytes != null) {
                                      return ClipRRect(
                                        borderRadius: BorderRadius.circular(18),
                                        child: Image.memory(
                                          bytes,
                                          fit: BoxFit.contain,
                                          filterQuality: FilterQuality.high,
                                          gaplessPlayback: true,
                                        ),
                                      );
                                    }
                                    return PeerAvatar(
                                      size: 280,
                                      colorIndex: widget.colorIndex,
                                      initials: widget.initials,
                                      avatarCorners: widget.avatarCorners,
                                    );
                                  },
                                )
                              : ValueListenableBuilder<int>(
                                  valueListenable:
                                      store.avatarNotifier(widget.peerId),
                                  builder: (context, _, __) {
                                    final bytes = store.avatarFor(
                                      widget.peerId,
                                      hasAvatar: widget.hasAvatar,
                                    );
                                    if (bytes != null) {
                                      return ClipRRect(
                                        borderRadius: BorderRadius.circular(18),
                                        child: Image.memory(
                                          bytes,
                                          fit: BoxFit.contain,
                                          filterQuality: FilterQuality.high,
                                          gaplessPlayback: true,
                                        ),
                                      );
                                    }
                                    return PeerAvatar(
                                      size: 280,
                                      colorIndex: widget.colorIndex,
                                      initials: widget.initials,
                                      avatarCorners: widget.avatarCorners,
                                    );
                                  },
                                ),
                        ),
                      ),
                    );
                  },
                ),
                Positioned(
                  top: 14,
                  left: 20,
                  right: 20,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (count > 1) ...<Widget>[
                        Row(
                          children: <Widget>[
                            for (var i = 0; i < count; i++) ...<Widget>[
                              if (i > 0) const SizedBox(width: 4),
                              Expanded(
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _goToPage(i),
                                    child: Container(
                                      height: 3.0,
                                      decoration: BoxDecoration(
                                        color: i == safeIdx
                                            ? Colors.white
                                            : Colors.white
                                                .withValues(alpha: 0.30),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text.rich(
                                  TextSpan(
                                    children: buildAppleEmojiSpans(
                                      widget.title,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 16.0,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: ff,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  count > 1
                                      ? '$subtitle · ${safeIdx + 1} of $count'
                                      : subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color:
                                        Colors.white.withValues(alpha: 0.72),
                                    fontSize: 12.2,
                                    fontFamily: ff,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          KeyedSubtree(
                            key: _menuKey,
                            child: _TopBarIconButton(
                              icon: 'more',
                              tooltip: 'Photo options',
                              iconColor: Colors.white,
                              hoverColor: Colors.white.withValues(alpha: 0.16),
                              baseColor: Colors.black.withValues(alpha: 0.35),
                              size: 38,
                              onTap: () => _openGalleryMenu(
                                activePhoto,
                                activeBytes,
                                safeIdx,
                                count,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _TopBarIconButton(
                            icon: 'close',
                            tooltip: 'Close',
                            iconColor: Colors.white,
                            hoverColor: Colors.white.withValues(alpha: 0.16),
                            baseColor: Colors.black.withValues(alpha: 0.35),
                            size: 38,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (count > 1 && safeIdx > 0)
                  Positioned(
                    left: 16,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _TopBarIconButton(
                        icon: 'back',
                        tooltip: 'Previous',
                        iconColor: Colors.white,
                        hoverColor: Colors.white.withValues(alpha: 0.18),
                        baseColor: Colors.black.withValues(alpha: 0.38),
                        size: 42,
                        onTap: () => _goToPage(safeIdx - 1),
                      ),
                    ),
                  ),
                if (count > 1 && safeIdx < count - 1)
                  Positioned(
                    right: 16,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _TopBarIconButton(
                        icon: 'chevron_right',
                        tooltip: 'Next',
                        iconColor: Colors.white,
                        hoverColor: Colors.white.withValues(alpha: 0.18),
                        baseColor: Colors.black.withValues(alpha: 0.38),
                        size: 42,
                        onTap: () => _goToPage(safeIdx + 1),
                      ),
                    ),
                  ),
                if (photos.length > 1)
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 18,
                    height: 52,
                    child: Center(
                      child: SizedBox(
                        height: 52,
                        child: ListView.separated(
                          controller: _stripCtrl,
                          shrinkWrap: true,
                          scrollDirection: Axis.horizontal,
                          itemCount: photos.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (context, idx) {
                            final item = photos[idx];
                            final selected = idx == safeIdx;
                            return MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _goToPage(idx),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 140),
                                  width: 44,
                                  height: 44,
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: selected
                                          ? Colors.white
                                          : Colors.white.withValues(alpha: 0.22),
                                      width: selected ? 2.0 : 0.8,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: ValueListenableBuilder<int>(
                                    valueListenable: store.peerPhotoNotifier(
                                      widget.peerId,
                                      item.photoId,
                                    ),
                                    builder: (context, _, __) {
                                      final bytes = store.peerPhotoBytesFor(
                                            widget.peerId,
                                            item.photoId,
                                          ) ??
                                          (item.isCurrent
                                              ? store.avatarFor(
                                                  widget.peerId,
                                                  hasAvatar: widget.hasAvatar,
                                                )
                                              : null);
                                      if (bytes == null) {
                                        return ColoredBox(
                                          color: Colors.white
                                              .withValues(alpha: 0.12),
                                        );
                                      }
                                      return Opacity(
                                        opacity: selected ? 1.0 : 0.62,
                                        child: Image.memory(
                                          bytes,
                                          fit: BoxFit.cover,
                                          cacheWidth: 96,
                                          cacheHeight: 96,
                                          gaplessPlayback: true,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class ProfileAutoDeleteTtlCard extends StatelessWidget {
  const ProfileAutoDeleteTtlCard({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.historyTtl,
    required this.canEdit,
    required this.onChanged,
    this.margin = const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
  });

  static const List<({int value, String label})> _ttlOptions =
      <({int value, String label})>[
    (value: 0, label: 'Off'),
    (value: 86400, label: '1d'),
    (value: 604800, label: '1w'),
    (value: 2592000, label: '1m'),
  ];

  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final int historyTtl;
  final bool canEdit;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry margin;

  String _formatTtl(int sec) {
    if (sec <= 0) return 'Off';
    if (sec < 3600) return '${(sec / 60).round()}m';
    if (sec < 86400) return '${(sec / 3600).round()}h';
    final days = (sec / 86400).round();
    if (days == 7) return '1 week';
    if (days == 30 || days == 31) return '1 month';
    return '$days ${days == 1 ? 'day' : 'days'}';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final activeVal =
        _ttlOptions.any((o) => o.value == historyTtl) ? historyTtl : 0;
    return ExteraSectionCard(
      palette: p,
      margin: margin,
      radius: cardRadius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      children: <Widget>[
        Row(
          children: <Widget>[
            SolarIcon('autodelete', size: 17, color: p.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Auto-Delete Messages',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.4,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: historyTtl > 0 ? p.accentSoft : p.hoverRow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _formatTtl(historyTtl),
                style: TextStyle(
                  color: historyTtl > 0 ? p.accent : p.textSecondary,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ],
        ),
        if (canEdit) ...<Widget>[
          const SizedBox(height: 10),
          ExteraPillSelector<int>(
            palette: p,
            fontFamily: fontFamily,
            options: _ttlOptions,
            value: activeVal,
            onChanged: onChanged,
          ),
        ],
      ],
    );
  }
}

class ProfileSimilarChannelsStripCard extends StatelessWidget {
  const ProfileSimilarChannelsStripCard({
    super.key,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.avatarCorners,
    required this.channels,
    required this.onTapChannel,
    this.margin = const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final double avatarCorners;
  final List<SimilarChannelItem> channels;
  final ValueChanged<SimilarChannelItem> onTapChannel;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ExteraSectionCard(
      palette: p,
      margin: margin,
      radius: cardRadius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 9),
          child: Row(
            children: <Widget>[
              SolarIcon('channel', size: 15.5, color: p.accent),
              const SizedBox(width: 7),
              Text(
                'Similar Channels',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.4,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: channels.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final ch = channels[idx];
              return _SimilarChannelStripTile(
                store: store,
                palette: p,
                fontFamily: fontFamily,
                avatarCorners: avatarCorners,
                channel: ch,
                onTap: () => onTapChannel(ch),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SimilarChannelStripTile extends StatefulWidget {
  const _SimilarChannelStripTile({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.avatarCorners,
    required this.channel,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final double avatarCorners;
  final SimilarChannelItem channel;
  final VoidCallback onTap;

  @override
  State<_SimilarChannelStripTile> createState() =>
      _SimilarChannelStripTileState();
}

class _SimilarChannelStripTileState extends State<_SimilarChannelStripTile> {
  bool _hovered = false;

  String _formatSubs(int count) {
    if (count <= 0) return '';
    if (!widget.store.config.disableNumberRounding) {
      if (count >= 1000000) {
        final m = (count / 1000000.0).toStringAsFixed(1);
        return '${m.endsWith('.0') ? m.substring(0, m.length - 2) : m}M subs';
      }
      if (count >= 1000) {
        final k = (count / 1000.0).toStringAsFixed(1);
        return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k}K subs';
      }
    }
    return '${formatGroupedInt(count)} subs';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ch = widget.channel;
    final subsText = _formatSubs(ch.subscribersCount);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 102,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : (p.isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.035)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              PeerAvatar(
                size: 40,
                colorIndex: ch.colorIndex,
                initials: ch.initials,
                avatarCorners: widget.avatarCorners,
                store: widget.store,
                peerId: ch.peerId,
                hasAvatar: ch.hasAvatar,
              ),
              const SizedBox(height: 7),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      ch.title.isNotEmpty ? ch.title : 'Channel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 11.8,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  if (ch.isVerified) ...<Widget>[
                    const SizedBox(width: 3),
                    SolarIcon('verified', size: 12, color: p.accent),
                  ],
                ],
              ),
              if (subsText.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  subsText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 10.4,
                    fontFamily: widget.fontFamily,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileStoryGridTile extends StatelessWidget {
  const _ProfileStoryGridTile({
    required this.store,
    required this.palette,
    required this.peerId,
    required this.story,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final int peerId;
  final StoryItem story;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: p.isDark
                  ? const Color(0xFF0E131B)
                  : Colors.black.withValues(alpha: 0.08),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ValueListenableBuilder<int>(
                  valueListenable: store.storyMediaNotifier(peerId, story.id),
                  builder: (context, _, __) {
                    final bytes = store.storyMediaFor(peerId, story.id);
                    if (bytes != null) {
                      return Image.memory(
                        bytes,
                        cacheWidth: 240,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      );
                    }
                    return Center(
                      child: SolarIcon(
                        story.isVideo ? 'video' : 'photo',
                        size: 24,
                        color: p.iconSecondary,
                      ),
                    );
                  },
                ),
                if (story.pinned || story.isVideo)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (story.pinned)
                          Container(
                            padding: const EdgeInsets.all(4),
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xA6070A10),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: SolarIcon('pin', size: 11, color: p.accent),
                          ),
                        if (story.isVideo)
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: const Color(0xA6070A10),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const SolarIcon(
                              'video',
                              size: 11,
                              color: Colors.white,
                            ),
                          ),
                      ],
                    ),
                  ),
                if (story.views > 0)
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x99000000),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const SolarIcon(
                            'eye',
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${story.views}',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.2,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MusicListRow extends StatefulWidget {
  const _MusicListRow({
    required this.palette,
    required this.message,
    required this.voicePlayback,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final VoicePlaybackState? voicePlayback;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_MusicListRow> createState() => _MusicListRowState();
}

class _MusicListRowState extends State<_MusicListRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;
    final vp = widget.voicePlayback;
    final isCurrent = vp != null &&
        !vp.stopped &&
        vp.peerId == m.peerId &&
        vp.msgId == m.msgId;
    final isPlaying = isCurrent && vp.playing && !vp.paused;

    final title = m.audioTitle.trim().isNotEmpty
        ? m.audioTitle.trim()
        : (m.fileName.trim().isNotEmpty ? m.fileName.trim() : 'Audio Track');
    final performer = m.audioPerformer.trim().isNotEmpty
        ? m.audioPerformer.trim()
        : (m.fromName.trim().isNotEmpty ? m.fromName.trim() : 'Unknown Artist');
    final totalMs =
        (isCurrent && vp.durationMs > 0) ? vp.durationMs : m.durationMs;
    final durLabel = totalMs > 0 ? _formatDuration(totalMs) : '';
    final subtitle = durLabel.isNotEmpty ? '$performer · $durLabel' : performer;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isPlaying ? p.accent : p.accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  isPlaying ? 'pause' : 'play',
                  size: 16,
                  color: isPlaying ? Colors.white : p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isCurrent ? p.accent : p.textSecondary,
                        fontSize: 11.5,
                        fontWeight:
                            isCurrent ? FontWeight.w600 : FontWeight.w400,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

({bool hasCollectible, int patternDocId, Color patternColor})
    resolvePeerCollectiblePattern(PeerInfo? info, List<StarGiftItem> gifts) {
  if (info == null) {
    return (
      hasCollectible: false,
      patternDocId: 0,
      patternColor: Colors.white,
    );
  }
  final giftPriority = prioritizeProfileGifts(gifts);
  final backdropGift = giftPriority.backdropGift;
  final hasWornBackdrop = info.wornCollectibleId != 0 &&
      (info.wornCollectibleCenterColor != 0 ||
          info.wornCollectibleEdgeColor != 0);
  final hasCollectible = hasWornBackdrop || backdropGift != null;
  final patternDocId = info.wornCollectiblePatternDocId != 0
      ? info.wornCollectiblePatternDocId
      : (backdropGift?.patternDocId ?? 0);
  final rawColor = info.wornCollectiblePatternColor != 0
      ? info.wornCollectiblePatternColor
      : (backdropGift?.backdropPattern ?? 0);
  final patternColor = rawColor != 0 ? _resolveGiftColor(rawColor) : Colors.white;
  return (
    hasCollectible: hasCollectible,
    patternDocId: patternDocId,
    patternColor: patternColor,
  );
}

class ProfileGiftCollectionChip extends StatelessWidget {
  const ProfileGiftCollectionChip({
    super.key,
    required this.store,
    required this.label,
    required this.selected,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
    this.iconDocId = 0,
    this.animate = false,
  });

  final ChatStore store;
  final String label;
  final bool selected;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;
  final int iconDocId;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final bg = selected
        ? (p.isDark ? Colors.white.withValues(alpha: 0.12) : p.accent)
        : Colors.transparent;
    final textColor = selected
        ? (p.isDark ? Colors.white : p.onAccent)
        : p.textSecondary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (iconDocId != 0) ...<Widget>[
                TelegramGiftStickerThumb(
                  store: store,
                  docId: iconDocId,
                  size: 16,
                  animate: animate,
                  streamKey: 'gift_col_chip:$iconDocId',
                  fallbackColor: textColor,
                ),
                const SizedBox(width: 5),
              ],
              Text.rich(
                TextSpan(
                  children: buildAppleEmojiSpans(
                    label,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 12.2,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileAddCollectionButton extends StatefulWidget {
  const ProfileAddCollectionButton({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<ProfileAddCollectionButton> createState() =>
      _ProfileAddCollectionButtonState();
}

class _ProfileAddCollectionButtonState extends State<ProfileAddCollectionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = _hovered ? p.textPrimary : p.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('add', size: 13, color: fg),
              const SizedBox(width: 4),
              Text(
                'Add Collection',
                style: TextStyle(
                  color: fg,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileSendGiftsCtaPill extends StatefulWidget {
  const ProfileSendGiftsCtaPill({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<ProfileSendGiftsCtaPill> createState() =>
      _ProfileSendGiftsCtaPillState();
}

class _ProfileSendGiftsCtaPillState extends State<ProfileSendGiftsCtaPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = _hovered
        ? (Color.lerp(p.accent, Colors.white, 0.08) ?? p.accent)
        : p.accent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('gift', size: 17, color: p.onAccent),
              const SizedBox(width: 8),
              Text(
                'Send Gifts to Friends',
                style: TextStyle(
                  color: p.onAccent,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileSavedMusicCard extends StatefulWidget {
  const ProfileSavedMusicCard({
    super.key,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.peerId,
    required this.tracks,
    this.hasCollectible = false,
    this.patternDocId = 0,
    this.patternColor = Colors.white,
    this.compact = false,
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    this.radius = 20.0,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final int peerId;
  final List<SavedMusicTrack> tracks;
  final bool hasCollectible;
  final int patternDocId;
  final Color patternColor;
  final bool compact;
  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  State<ProfileSavedMusicCard> createState() => _ProfileSavedMusicCardState();
}

class _ProfileSavedMusicCardState extends State<ProfileSavedMusicCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (widget.tracks.isEmpty) {
      return const SizedBox.shrink();
    }
    final p = widget.palette;
    final lead = widget.tracks.first;
    final title = lead.title.trim().isNotEmpty
        ? lead.title.trim()
        : (lead.fileName.trim().isNotEmpty ? lead.fileName.trim() : 'Audio Track');
    final performer = lead.performer.trim().isNotEmpty
        ? lead.performer.trim()
        : (lead.durationSec > 0
            ? _formatSavedMusicDuration(lead.durationSec)
            : 'Saved Music');
    final artSize = widget.compact ? 38.0 : 46.0;
    final artRadius = widget.compact ? 10.0 : 12.0;

    return ExteraSectionCard(
      palette: p,
      margin: widget.margin,
      radius: widget.radius,
      showDividers: false,
      children: <Widget>[
        MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showSavedMusicPlaylistDialog(
              context,
              widget.store,
              peerId: widget.peerId,
              tracks: widget.tracks,
            ),
            child: Stack(
              children: <Widget>[
                if (widget.hasCollectible && widget.patternDocId != 0)
                  Positioned(
                    right: -10,
                    top: -12,
                    bottom: -12,
                    width: 170,
                    child: IgnorePointer(
                      child: TelegramGiftPatternOverlay(
                        store: widget.store,
                        patternDocId: widget.patternDocId,
                        patternColor: widget.patternColor,
                        small: true,
                        opacityScale: 0.42,
                      ),
                    ),
                  ),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 12 : 16,
                    vertical: widget.compact ? 10 : 12,
                  ),
                  color: _hovered ? p.hoverRow : Colors.transparent,
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: artSize,
                        height: artSize,
                        decoration: BoxDecoration(
                          color: p.isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(artRadius),
                        ),
                        alignment: Alignment.center,
                        child: CustomPaint(
                          size: Size.square(artSize * 0.56),
                          painter: _SavedMusicDiscPainter(
                            color: p.isDark
                                ? Colors.white.withValues(alpha: 0.28)
                                : p.textSecondary.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text.rich(
                              TextSpan(
                                children: buildAppleEmojiSpans(
                                  title,
                                  style: TextStyle(
                                    color: p.isDark ? Colors.white : p.textPrimary,
                                    fontSize: widget.compact ? 13.4 : 14.5,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text.rich(
                              TextSpan(
                                children: buildAppleEmojiSpans(
                                  performer,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: widget.compact ? 12.0 : 13.0,
                                    fontWeight: FontWeight.w400,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SavedMusicDiscPainter extends CustomPainter {
  const _SavedMusicDiscPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2;
    final outerPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, outerPaint);

    final innerRingPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.34, innerRingPaint);

    final centerDotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.14, centerDotPaint);
  }

  @override
  bool shouldRepaint(covariant _SavedMusicDiscPainter oldDelegate) =>
      oldDelegate.color != color;
}

String _formatSavedMusicDuration(int durationSec) {
  if (durationSec <= 0) {
    return '';
  }
  final mins = durationSec ~/ 60;
  final secs = (durationSec % 60).toString().padLeft(2, '0');
  return '$mins:$secs';
}

ChatMessage? _findMatchingMusicMessage(
  ChatStore store,
  int peerId,
  int docId,
) {
  if (docId == 0) {
    return null;
  }
  for (final m in store.sharedMediaFor(peerId, 'music')) {
    if (m.docId == docId) {
      return m;
    }
  }
  final selfId = store.session.selfId;
  if (selfId != 0 && selfId != peerId) {
    for (final m in store.sharedMediaFor(selfId, 'music')) {
      if (m.docId == docId) {
        return m;
      }
    }
  }
  for (final m in store.messages) {
    if (m.docId == docId) {
      return m;
    }
  }
  return null;
}

Future<void> showSavedMusicPlaylistDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required List<SavedMusicTrack> tracks,
}) {
  final p = store.palette;
  final config = store.config;
  final fontFamily = ExteraTypography.fontFamily(config.fontMode);

  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => ExteraDialogShell(
      palette: p,
      config: config,
      title: 'Your Playlist',
      width: 420,
      maxHeight: 540,
      fontFamily: fontFamily,
      child: ListenableBuilder(
        listenable: store.voicePlaybackNotifier,
        builder: (ctx, _) {
          final vp = store.voicePlaybackNotifier.value;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
            child: ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: 18,
              showDividers: true,
              dividerIndent: 68,
              children: <Widget>[
                for (final track in tracks)
                  _SavedPlaylistTrackRow(
                    store: store,
                    palette: p,
                    fontFamily: fontFamily,
                    peerId: peerId,
                    track: track,
                    voicePlayback: vp,
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _SavedPlaylistTrackRow extends StatefulWidget {
  const _SavedPlaylistTrackRow({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.peerId,
    required this.track,
    required this.voicePlayback,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final int peerId;
  final SavedMusicTrack track;
  final VoicePlaybackState? voicePlayback;

  @override
  State<_SavedPlaylistTrackRow> createState() => _SavedPlaylistTrackRowState();
}

class _SavedPlaylistTrackRowState extends State<_SavedPlaylistTrackRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final t = widget.track;
    final match = _findMatchingMusicMessage(
      widget.store,
      widget.peerId,
      t.docId,
    );
    final vp = widget.voicePlayback;
    final isCurrent = match != null &&
        vp != null &&
        !vp.stopped &&
        vp.peerId == match.peerId &&
        vp.msgId == match.msgId;
    final isPlaying = isCurrent && vp.playing && !vp.paused;

    final title = t.title.trim().isNotEmpty
        ? t.title.trim()
        : (t.fileName.trim().isNotEmpty ? t.fileName.trim() : 'Audio Track');
    final performer =
        t.performer.trim().isNotEmpty ? t.performer.trim() : 'Unknown Artist';
    final durLabel = _formatSavedMusicDuration(t.durationSec);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (match != null) {
            widget.store.playAudioFromPlaylist(match);
          } else {
            if (widget.peerId != 0) {
              widget.store.loadSharedMedia(widget.peerId, 'music');
            }
            widget.store.showToast('Open track in chat to play audio');
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: p.accent,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  isPlaying ? 'pause' : 'play',
                  size: 18,
                  color: p.onAccent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          title,
                          style: TextStyle(
                            color: p.isDark ? Colors.white : p.textPrimary,
                            fontSize: 14.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          performer,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w400,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (durLabel.isNotEmpty) ...<Widget>[
                const SizedBox(width: 10),
                Text(
                  durLabel,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showStarGiftCollectionsDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String fontFamily,
  int selectedCollectionId = 0,
  VoidCallback? onCollectionDeleted,
}) async {
  final p = store.palette;
  final config = store.config;
  final titleCtrl = TextEditingController();
  final selectedSavedIds = <String>{};
  int? editingCollectionId;

  await showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        return ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final collections = store.starGiftCollectionsFor(peerId);
            final gifts = store
                .starGiftsFor(peerId)
                .where((g) => g.savedId.isNotEmpty && !g.refunded)
                .toList(growable: false);

            return ExteraDialogShell(
              palette: p,
              config: config,
              title: editingCollectionId != null
                  ? 'Edit Collection'
                  : 'Manage Collections',
              width: 410,
              maxHeight: 580,
              fontFamily: fontFamily,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    ExteraTextField(
                      controller: titleCtrl,
                      palette: p,
                      fontFamily: fontFamily,
                      labelText: editingCollectionId != null
                          ? 'Collection Name'
                          : 'New Collection Name',
                      hintText: 'e.g. Favorites',
                      prefixIcon: 'folder',
                    ),
                    const SizedBox(height: 10),
                    if (gifts.isNotEmpty &&
                        editingCollectionId == null) ...<Widget>[
                      ExteraSectionHeader(
                        title: 'Include Gifts (${selectedSavedIds.length})',
                        palette: p,
                        fontFamily: fontFamily,
                      ),
                      SizedBox(
                        height: 42,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: gifts.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (_, idx) {
                            final g = gifts[idx];
                            final picked =
                                selectedSavedIds.contains(g.savedId);
                            final numVal = g.num > 0 ? g.num : g.number;
                            return GestureDetector(
                              onTap: () => setDialogState(() {
                                if (picked) {
                                  selectedSavedIds.remove(g.savedId);
                                } else {
                                  selectedSavedIds.add(g.savedId);
                                }
                              }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: picked
                                      ? p.accent.withValues(alpha: 0.18)
                                      : (p.isDark
                                          ? Colors.white.withValues(alpha: 0.06)
                                          : Colors.black
                                              .withValues(alpha: 0.05)),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: picked
                                        ? p.accent
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Text(
                                  numVal > 0
                                      ? '${g.title} #$numVal'
                                      : g.title,
                                  style: TextStyle(
                                    color: picked ? p.accent : p.textPrimary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: <Widget>[
                        if (editingCollectionId != null) ...<Widget>[
                          Expanded(
                            child: ExteraTonalButton(
                              palette: p,
                              fontFamily: fontFamily,
                              label: 'Cancel',
                              onTap: () => setDialogState(() {
                                editingCollectionId = null;
                                titleCtrl.clear();
                              }),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: ExteraPrimaryButton(
                            palette: p,
                            fontFamily: fontFamily,
                            icon: editingCollectionId != null ? 'check' : 'add',
                            label: editingCollectionId != null
                                ? 'Rename Collection'
                                : 'Create Collection',
                            onTap: () {
                              final title = titleCtrl.text.trim();
                              if (title.isEmpty) {
                                return;
                              }
                              if (editingCollectionId != null) {
                                store.starGiftCollectionsAction(
                                  <String, dynamic>{
                                    'action': 'update',
                                    'peerId': peerId.toString(),
                                    'collectionId': editingCollectionId,
                                    'title': title,
                                  },
                                );
                                setDialogState(() {
                                  editingCollectionId = null;
                                  titleCtrl.clear();
                                });
                              } else {
                                store.starGiftCollectionsAction(
                                  <String, dynamic>{
                                    'action': 'create',
                                    'peerId': peerId.toString(),
                                    'title': title,
                                    'savedIds': selectedSavedIds.toList(),
                                  },
                                );
                                setDialogState(() {
                                  titleCtrl.clear();
                                  selectedSavedIds.clear();
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    if (collections.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 14),
                      ExteraSectionHeader(
                        title: 'Existing Collections',
                        palette: p,
                        fontFamily: fontFamily,
                      ),
                      ExteraSectionCard(
                        palette: p,
                        margin: EdgeInsets.zero,
                        radius: config.sectionRadius,
                        showDividers: config.dividerStyle == DividerStyle.line,
                        children: List<Widget>.generate(collections.length, (i) {
                          final col = collections[i];
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              children: <Widget>[
                                SolarIcon('folder', size: 17, color: p.accent),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        col.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 13.2,
                                          fontWeight: FontWeight.w500,
                                          fontFamily: fontFamily,
                                        ),
                                      ),
                                      Text(
                                        '${formatGroupedInt(col.giftsCount)} gifts',
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 11.2,
                                          fontFamily: fontFamily,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (i > 0)
                                  _IconActionBtn(
                                    tooltip: 'Move up',
                                    palette: p,
                                    icon: 'back',
                                    onTap: () {
                                      final order = collections
                                          .map((c) => c.collectionId)
                                          .toList();
                                      final tmp = order[i - 1];
                                      order[i - 1] = order[i];
                                      order[i] = tmp;
                                      store.starGiftCollectionsAction(
                                        <String, dynamic>{
                                          'action': 'reorder',
                                          'peerId': peerId.toString(),
                                          'order': order,
                                        },
                                      );
                                    },
                                  ),
                                _IconActionBtn(
                                  tooltip: 'Rename',
                                  palette: p,
                                  icon: 'edit',
                                  onTap: () => setDialogState(() {
                                    editingCollectionId = col.collectionId;
                                    titleCtrl.text = col.title;
                                  }),
                                ),
                                _IconActionBtn(
                                  tooltip: 'Delete',
                                  palette: p,
                                  icon: 'delete',
                                  iconColor: p.danger,
                                  onTap: () {
                                    if (selectedCollectionId ==
                                        col.collectionId) {
                                      onCollectionDeleted?.call();
                                    }
                                    store.starGiftCollectionsAction(
                                      <String, dynamic>{
                                        'action': 'delete',
                                        'peerId': peerId.toString(),
                                        'collectionId': col.collectionId,
                                      },
                                    );
                                  },
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    ),
  );
  titleCtrl.dispose();
}

Widget _buildExpandedAvatarHero(
  BuildContext context, {
  required ChatStore store,
  required int pid,
  required String title,
  required String subtitle,
  required String peerKind,
  required int colorIndex,
  required String initials,
  required bool hasAvatar,
  required bool isVerified,
  required bool isPremium,
  required bool isScam,
  required bool isFake,
  required int emojiStatusDocId,
  required bool isSelf,
  required int membersCount,
  required PeerInfo? info,
  required ExteraPalette p,
  required ExteraConfig config,
  required String fontFamily,
  required Color heroEdge,
  required int starLevel,
  required bool isGroupOrChannel,
  required GlobalKey nameBadgesKey,
  required VoidCallback? onTapEmojiStatus,
  required VoidCallback onTapExteraBadge,
  required VoidCallback onTapPhoto,
  required Widget actionRow,
}) {
  return Stack(
    key: const ValueKey<String>('expanded_hero'),
    fit: StackFit.expand,
    children: <Widget>[
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTapPhoto,
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[
              store.peerPhotosTick,
              store.avatarNotifier(pid),
            ]),
            builder: (context, _) {
              final photos = store.peerPhotosFor(pid);
              Uint8List? bytes;
              if (photos.isNotEmpty) {
                final cur = photos.first;
                bytes = store.peerPhotoBytesFor(pid, cur.photoId);
              }
              bytes ??= store.avatarFor(pid, hasAvatar: hasAvatar);
              if (bytes != null) {
                return Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.high,
                  gaplessPlayback: true,
                );
              }
              return Center(
                child: Text(
                  initials,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.90),
                    fontSize: 64.0,
                    fontWeight: FontWeight.w700,
                    fontFamily: fontFamily,
                  ),
                ),
              );
            },
          ),
        ),
      ),
      IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const <double>[0.0, 0.36, 0.72, 1.0],
              colors: <Color>[
                Colors.black.withValues(alpha: 0.24),
                Colors.transparent,
                Colors.black.withValues(alpha: 0.56),
                Colors.black.withValues(alpha: 0.84),
              ],
            ),
          ),
        ),
      ),
      Positioned(
        left: 16,
        right: 16,
        bottom: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            KeyedSubtree(
              key: nameBadgesKey,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          title,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22.0,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  PeerBadgesRow(
                    store: store,
                    peerId: pid,
                    peerTitle: title,
                    size: 17.0,
                    isVerified: isVerified,
                    isPremium: isPremium,
                    isScam: isScam,
                    isFake: isFake,
                    isChannel: peerKind == 'channel',
                    emojiStatusDocId: emojiStatusDocId,
                    color: Colors.white,
                    onTapEmojiStatus: onTapEmojiStatus,
                    onTapExteraBadge: onTapExteraBadge,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            if (isGroupOrChannel)
              Text(
                membersCount > 0
                    ? '${_PeerProfileModalState._formatCount(membersCount)} ${peerKind == 'channel' ? 'subscribers' : 'members'}'
                    : (subtitle.isNotEmpty
                        ? subtitle
                        : (peerKind == 'channel' ? 'Channel' : 'Group')),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 13.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              )
            else
              ValueListenableBuilder<({bool isOnline, String onlineText})>(
                valueListenable: store.onlineNotifier(pid),
                builder: (context, _, __) {
                  final isOnline = store.isPeerOnline(
                    pid,
                    fallback: info?.isOnline ?? false,
                  );
                  final status = store.onlineTextFor(pid, fallback: subtitle);
                  if (status.isEmpty && starLevel == 0) {
                    return const SizedBox.shrink();
                  }
                  final onlineVisual = isOnline || status == 'online';
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (starLevel != 0) ...<Widget>[
                        TelegramStarLevelBadge(
                          level: starLevel,
                          accentColor: p.accent,
                          fontFamily: fontFamily,
                          overColoredCover: true,
                          coverTintColor: heroEdge,
                          onTap: info != null
                              ? () => showStarRatingModal(
                                    context,
                                    palette: p,
                                    peerInfo: info,
                                    fontFamily: fontFamily,
                                    config: config,
                                  )
                              : null,
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (status.isNotEmpty)
                        Flexible(
                          child: Text(
                            status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: onlineVisual
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.82),
                              fontSize: 13.0,
                              fontWeight: onlineVisual
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 12),
            actionRow,
            if (isSelf) ...<Widget>[
              const SizedBox(height: 10),
              ProfileBalancePill(
                tonNano: store.walletState.balanceNano,
                fontFamily: fontFamily,
                onTap: () => showWalletModal(context, store),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

class ProfileMergedEditMorePill extends StatefulWidget {
  const ProfileMergedEditMorePill({
    super.key,
    required this.iconColor,
    required this.hoverColor,
    required this.baseColor,
    required this.onTapEdit,
    required this.onTapMore,
    this.moreKey,
    this.height = 40.0,
  });

  final Color iconColor;
  final Color hoverColor;
  final Color baseColor;
  final VoidCallback onTapEdit;
  final VoidCallback onTapMore;
  final Key? moreKey;
  final double height;

  @override
  State<ProfileMergedEditMorePill> createState() =>
      _ProfileMergedEditMorePillState();
}

class _ProfileMergedEditMorePillState extends State<ProfileMergedEditMorePill> {
  bool _hoverEdit = false;
  bool _hoverMore = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: widget.baseColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: widget.iconColor.withValues(alpha: 0.14),
          width: 0.75,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hoverEdit = true),
            onExit: (_) => setState(() => _hoverEdit = false),
            child: Tooltip(
              message: 'Edit',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTapEdit,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: widget.height,
                  height: widget.height,
                  color: _hoverEdit ? widget.hoverColor : Colors.transparent,
                  alignment: Alignment.center,
                  child: SolarIcon(
                    'edit',
                    size: 17,
                    color: widget.iconColor,
                  ),
                ),
              ),
            ),
          ),
          Container(
            width: 0.75,
            height: widget.height * 0.44,
            color: widget.iconColor.withValues(alpha: 0.24),
          ),
          MouseRegion(
            key: widget.moreKey,
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hoverMore = true),
            onExit: (_) => setState(() => _hoverMore = false),
            child: Tooltip(
              message: 'More actions',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTapMore,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: widget.height,
                  height: widget.height,
                  color: _hoverMore ? widget.hoverColor : Colors.transparent,
                  alignment: Alignment.center,
                  child: SolarIcon(
                    'more',
                    size: 17,
                    color: widget.iconColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileAddToContactsCard extends StatelessWidget {
  const ProfileAddToContactsCard({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.onTap,
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  });

  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final VoidCallback onTap;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return ExteraSectionCard(
      palette: palette,
      margin: margin,
      radius: cardRadius,
      showDividers: false,
      children: <Widget>[
        ExteraSettingsRow(
          palette: palette,
          fontFamily: fontFamily,
          icon: 'contacts',
          iconColor: palette.accent,
          title: 'Add to contacts',
          titleColor: palette.accent,
          onTap: onTap,
        ),
      ],
    );
  }
}

class ProfileInlineMembersCard extends StatelessWidget {
  const ProfileInlineMembersCard({
    super.key,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.avatarCorners,
    required this.members,
    required this.canAddMembers,
    required this.onAddMembers,
    required this.onTapMember,
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final double avatarCorners;
  final List<ChatParticipantItem> members;
  final bool canAddMembers;
  final VoidCallback onAddMembers;
  final ValueChanged<ChatParticipantItem> onTapMember;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ExteraSectionCard(
      palette: p,
      margin: margin,
      radius: cardRadius,
      showDividers: store.config.dividerStyle == DividerStyle.line,
      dividerIndent: 62.0,
      children: <Widget>[
        if (canAddMembers)
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'add',
            iconColor: p.accent,
            title: 'Add Members',
            titleColor: p.accent,
            trailing: Text(
              '${members.length}',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
            onTap: onAddMembers,
          ),
        for (final m in members)
          _ProfileMemberRow(
            store: store,
            palette: p,
            member: m,
            avatarCorners: avatarCorners,
            fontFamily: fontFamily,
            onTap: () => onTapMember(m),
          ),
      ],
    );
  }
}

Future<void> showAnchoredGlassPopup(
  BuildContext context,
  ChatStore store, {
  GlobalKey? anchorKey,
  Offset? anchorGlobal,
  double width = 216.0,
  bool alignLeft = false,
  required List<
      ({
        String icon,
        String label,
        bool destructive,
        bool trailingChevron,
        VoidCallback onTap,
      })> items,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final box = anchorKey?.currentContext?.findRenderObject() as RenderBox?;
  final resolvedAnchor = anchorGlobal ??
      (box != null
          ? box.localToGlobal(
              Offset(alignLeft ? 0.0 : box.size.width, box.size.height + 6.0),
            )
          : const Offset(280, 180));
  final effectiveStyle = cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
      ? GlassSurfaceStyle.frosted
      : cfg.glassSurfaceStyle;

  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close popup',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 170),
    reverseTransitionDuration: const Duration(milliseconds: 130),
    builder: (dlgCtx) {
      final screen = MediaQuery.sizeOf(dlgCtx);
      final estH = items.length * 40.0 + 16.0;
      final rawLeft =
          alignLeft ? resolvedAnchor.dx : (resolvedAnchor.dx - width);
      final left = rawLeft
          .clamp(12.0, math.max(12.0, screen.width - width - 12.0))
          .toDouble();
      final top = resolvedAnchor.dy
          .clamp(12.0, math.max(12.0, screen.height - estH - 12.0))
          .toDouble();

      return Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(dlgCtx).pop(),
                onSecondaryTap: () => Navigator.of(dlgCtx).pop(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: width,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.92, end: 1.0),
                duration: ExteraMotion.duration(
                  dlgCtx,
                  const Duration(milliseconds: 180),
                ),
                curve: ExteraMotion.curve(dlgCtx),
                builder: (_, s, child) => Transform.scale(
                  scale: s,
                  alignment: alignLeft ? Alignment.topLeft : Alignment.topRight,
                  child: child,
                ),
                child: GlassSurface(
                  palette: p,
                  baseColor: p.elevatedBg,
                  surfaceStyle: effectiveStyle,
                  outlineStyle: cfg.glassOutlineStyle,
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final item in items)
                        _AnchoredPopupRow(
                          palette: p,
                          fontFamily: ff,
                          icon: item.icon,
                          label: item.label,
                          destructive: item.destructive,
                          trailingChevron: item.trailingChevron,
                          onTap: () {
                            Navigator.of(dlgCtx).pop();
                            item.onTap();
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
    transitionBuilder: (dlgCtx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(
        parent: anim,
        curve: ExteraMotion.curve(dlgCtx, smooth: true),
      ),
      child: child,
    ),
  );
}

class _AnchoredPopupRow extends StatefulWidget {
  const _AnchoredPopupRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.destructive,
    required this.trailingChevron,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final bool destructive;
  final bool trailingChevron;
  final VoidCallback onTap;

  @override
  State<_AnchoredPopupRow> createState() => _AnchoredPopupRowState();
}

class _AnchoredPopupRowState extends State<_AnchoredPopupRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = widget.destructive ? const Color(0xFFEF4444) : p.textPrimary;
    final iconCol =
        widget.destructive ? const Color(0xFFEF4444) : p.iconPrimary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              SolarIcon(widget.icon, size: 17, color: iconCol),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              if (widget.trailingChevron) ...<Widget>[
                const SizedBox(width: 6),
                SolarIcon('chevron_right', size: 14, color: p.iconSecondary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showPeerCustomSoundDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  int currentSoundId = 0,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _PeerCustomSoundDialog(
      store: store,
      peerId: peerId,
      currentSoundId: currentSoundId,
    ),
  );
}

Future<void> showAnchoredMutePopup(
  BuildContext context,
  ChatStore store, {
  required GlobalKey anchorKey,
  required int peerId,
  required String peerTitle,
  required bool isMuted,
  required int muteUntil,
  required bool silentPosts,
  required int soundId,
}) {
  final box = anchorKey.currentContext?.findRenderObject() as RenderBox?;
  final anchor = box != null
      ? box.localToGlobal(Offset(box.size.width * 0.5 + 96.0, box.size.height + 6.0))
      : null;
  return showAnchoredGlassPopup(
    context,
    store,
    anchorKey: anchorKey,
    anchorGlobal: anchor,
    width: 196,
    items: <({
      String icon,
      String label,
      bool destructive,
      bool trailingChevron,
      VoidCallback onTap,
    })>[
      (
        icon: 'settings_sounds',
        label: 'Disable sound',
        destructive: false,
        trailingChevron: false,
        onTap: () {
          store.setPeerCustomSound(peerId, soundType: 'none');
          store.showToast('Sound disabled');
        },
      ),
      (
        icon: 'history',
        label: 'Mute for...',
        destructive: false,
        trailingChevron: false,
        onTap: () => showPeerMuteDurationDialog(
          context,
          store,
          peerId: peerId,
          peerTitle: peerTitle,
          isMuted: isMuted,
          muteUntil: muteUntil,
          silentPosts: silentPosts,
          soundId: soundId,
        ),
      ),
      (
        icon: 'notifications',
        label: 'Customize',
        destructive: false,
        trailingChevron: false,
        onTap: () => showPeerCustomSoundDialog(
          context,
          store,
          peerId: peerId,
          currentSoundId: soundId,
        ),
      ),
      (
        icon: 'mute',
        label: 'Mute Forever',
        destructive: true,
        trailingChevron: false,
        onTap: () {
          store.setPeerMuteDuration(peerId, mode: 'forever');
          store.showToast('Muted forever');
        },
      ),
    ],
  );
}

Future<void> showAnchoredBioPopup(
  BuildContext context,
  ChatStore store, {
  required GlobalKey anchorKey,
  required String bio,
  required bool isSelf,
  required VoidCallback onCopy,
}) {
  return showAnchoredGlassPopup(
    context,
    store,
    anchorKey: anchorKey,
    alignLeft: true,
    width: 176,
    items: <({
      String icon,
      String label,
      bool destructive,
      bool trailingChevron,
      VoidCallback onTap,
    })>[
      (
        icon: 'copy',
        label: 'Copy',
        destructive: false,
        trailingChevron: false,
        onTap: onCopy,
      ),
      if (isSelf)
        (
          icon: 'edit',
          label: 'Edit bio',
          destructive: false,
          trailingChevron: false,
          onTap: () => showEditBioDialog(context, store, currentBio: bio),
        ),
    ],
  );
}

Future<void> showEditBioDialog(
  BuildContext context,
  ChatStore store, {
  required String currentBio,
}) async {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final ctrl = TextEditingController(text: currentBio);

  await showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Edit Bio',
      width: 390,
      maxHeight: 320,
      fontFamily: ff,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: ctrl,
              palette: p,
              fontFamily: ff,
              labelText: 'Bio',
              hintText: 'Add a few words about yourself',
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Cancel',
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'check',
                    label: 'Save',
                    onTap: () {
                      final s = store.session;
                      final firstName = s.selfFirstName.isNotEmpty
                          ? s.selfFirstName
                          : s.selfName;
                      final username =
                          s.selfUsername.replaceFirst(RegExp(r'^@+'), '');
                      store.updateProfile(
                        firstName: firstName,
                        lastName: s.selfLastName,
                        bio: ctrl.text.trim(),
                        username: username,
                      );
                      store.showToast('Bio updated');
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
  );
  ctrl.dispose();
}

Future<void> showAnchoredPhonePopup(
  BuildContext context,
  ChatStore store, {
  required GlobalKey anchorKey,
  required String phone,
  required bool isSelf,
  required VoidCallback onCopy,
}) {
  return showAnchoredGlassPopup(
    context,
    store,
    anchorKey: anchorKey,
    alignLeft: true,
    width: 192,
    items: <({
      String icon,
      String label,
      bool destructive,
      bool trailingChevron,
      VoidCallback onTap,
    })>[
      (
        icon: 'copy',
        label: 'Copy',
        destructive: false,
        trailingChevron: false,
        onTap: onCopy,
      ),
      if (isSelf)
        (
          icon: 'calls',
          label: 'Replace number',
          destructive: false,
          trailingChevron: false,
          onTap: () => showReplacePhoneDialog(context, store, currentPhone: phone),
        ),
    ],
  );
}

Future<void> showReplacePhoneDialog(
  BuildContext context,
  ChatStore store, {
  required String currentPhone,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ReplacePhoneDialog(
      store: store,
      currentPhone: currentPhone,
    ),
  );
}

class _ReplacePhoneDialog extends StatefulWidget {
  const _ReplacePhoneDialog({
    required this.store,
    required this.currentPhone,
  });

  final ChatStore store;
  final String currentPhone;

  @override
  State<_ReplacePhoneDialog> createState() => _ReplacePhoneDialogState();
}

class _ReplacePhoneDialogState extends State<_ReplacePhoneDialog> {
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();
  bool _codeRequested = false;
  bool _confirmSubmitted = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final state = widget.store.changePhoneState;
    if (_confirmSubmitted &&
        state.error.isEmpty &&
        (state.step == 'done' || state.step == 'idle')) {
      widget.store.showToast('Phone number updated');
      Navigator.of(context).pop();
      return;
    }
    if (state.error.isNotEmpty) {
      _confirmSubmitted = false;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final state = widget.store.changePhoneState;
    final showCodeStep =
        _codeRequested && state.step == 'code' && state.phoneCodeHash.isNotEmpty;
    final err = _localError ?? (state.error.isNotEmpty ? state.error : null);

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Replace Number',
      width: 390,
      maxHeight: 380,
      fontFamily: ff,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              showCodeStep
                  ? 'Enter the verification code sent to ${state.phone}.'
                  : 'Current number: ${widget.currentPhone}',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.6,
                fontFamily: ff,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 12),
            if (!showCodeStep)
              ExteraTextField(
                controller: _phoneCtrl,
                palette: p,
                fontFamily: ff,
                labelText: 'New Phone Number',
                hintText: '+1234567890',
                prefixIcon: 'calls',
              )
            else
              ExteraTextField(
                controller: _codeCtrl,
                palette: p,
                fontFamily: ff,
                labelText: 'Verification Code',
                hintText: '12345',
                prefixIcon: 'check_circle',
              ),
            if (err != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                err,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.2,
                  fontFamily: ff,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'check',
                    label: showCodeStep ? 'Confirm' : 'Send Code',
                    onTap: () {
                      if (!showCodeStep) {
                        final phone = _phoneCtrl.text.trim();
                        if (phone.isEmpty) {
                          setState(() => _localError =
                              'Enter a valid phone number with country code.');
                          return;
                        }
                        setState(() {
                          _localError = null;
                          _codeRequested = true;
                        });
                        widget.store.sendChangePhoneCode(phone);
                      } else {
                        final code = _codeCtrl.text.trim();
                        if (code.isEmpty) {
                          setState(() =>
                              _localError = 'Enter the verification code.');
                          return;
                        }
                        setState(() {
                          _localError = null;
                          _confirmSubmitted = true;
                        });
                        widget.store.confirmChangePhone(
                          code,
                          phoneCodeHash: state.phoneCodeHash,
                          phone: state.phone.isNotEmpty
                              ? state.phone
                              : _phoneCtrl.text.trim(),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

void showAnchoredRegDateTooltip(
  BuildContext context,
  ChatStore store, {
  required GlobalKey anchorKey,
  required int userId,
  required bool isSelf,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) {
    return;
  }
  final est = estimateTelegramRegDate(userId);
  final message = isSelf
      ? 'You created your account approximately on ${est.label}.'
      : 'This account was created approximately on ${est.label}.';
  final box = anchorKey.currentContext?.findRenderObject() as RenderBox?;
  final anchor = box != null
      ? box.localToGlobal(Offset(box.size.width, box.size.height + 6.0))
      : const Offset(280, 280);
  final ff = ExteraTypography.fontFamily(store.config.fontMode);

  late final OverlayEntry entry;
  Timer? autoDismissTimer;
  var removed = false;

  void removeEntry() {
    if (removed) {
      return;
    }
    removed = true;
    autoDismissTimer?.cancel();
    entry.remove();
  }

  entry = OverlayEntry(
    builder: (ctx) {
      final screen = MediaQuery.sizeOf(ctx);
      const tooltipW = 258.0;
      final left = (anchor.dx - tooltipW)
          .clamp(12.0, math.max(12.0, screen.width - tooltipW - 12.0))
          .toDouble();
      final top = anchor.dy
          .clamp(12.0, math.max(12.0, screen.height - 96.0))
          .toDouble();

      return Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: removeEntry,
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: tooltipW,
            child: Material(
              type: MaterialType.transparency,
              child: DefaultTextStyle(
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.2,
                  height: 1.35,
                  decoration: TextDecoration.none,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: removeEntry,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    builder: (_, opacity, child) => Opacity(
                      opacity: opacity,
                      child: child,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(
                          sigmaX: 18,
                          sigmaY: 18,
                          tileMode: TileMode.clamp,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xE6141820),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                              width: 0.8,
                            ),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.32),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: CalendarOutlineIcon(
                                  size: 16,
                                  color: store.palette.accent,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  message,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.2,
                                    height: 1.35,
                                    decoration: TextDecoration.none,
                                    fontFamily: ff,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  overlay.insert(entry);
  autoDismissTimer = Timer(const Duration(seconds: 4), removeEntry);
}

Future<void> showFragmentCollectibleUsernameSheet(
  BuildContext context,
  ChatStore store, {
  required String username,
  required int peerId,
  required String peerTitle,
  required int colorIndex,
  required String initials,
  required bool hasAvatar,
}) {
  final clean = username.trim().replaceFirst(RegExp(r'^@+'), '');
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  String formatPurchaseDate(int unixSec) {
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    const months = <String>[
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[(dt.month - 1).clamp(0, 11)]} ${dt.day}, ${dt.year}';
  }

  String formatCrypto(int amount, String currency) {
    if (currency.toUpperCase() == 'TON') {
      return '${_PeerProfileModalState._formatTon(amount)} TON';
    }
    return '$amount $currency';
  }

  String formatFiat(int amount, String currency) {
    if (amount <= 0 || currency.isEmpty) {
      return '';
    }
    final upper = currency.toUpperCase();
    final major = (amount / 100.0).toStringAsFixed(amount % 100 == 0 ? 0 : 2);
    if (upper == 'USD') {
      return '\$$major';
    }
    if (upper == 'EUR') {
      return '€$major';
    }
    return '$major $upper';
  }

  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black54,
    builder: (dlgCtx) => ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Collectible Username',
      width: 376,
      maxHeight: 460,
      fontFamily: ff,
      child: ListenableBuilder(
        listenable: store.collectibleInfoTick,
        builder: (context, _) {
          final info = store.collectibleInfoFor(clean) ??
              store.collectibleInfoFor('@$clean');
          final learnMoreUrl = (info != null && info.url.trim().isNotEmpty)
              ? info.url.trim()
              : 'https://fragment.com/username/$clean';
          final linkUrl = 'https://t.me/$clean';

          Widget detailsWidget;
          if (info == null) {
            detailsWidget = Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                ExteraM3Loader(
                  color: p.accent,
                  size: 16,
                  enabled: cfg.newLoadingStyle,
                ),
                const SizedBox(width: 8),
                Text(
                  'Loading Fragment info...',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.6,
                    fontFamily: ff,
                  ),
                ),
              ],
            );
          } else if (info.hasError || info.purchaseDate <= 0) {
            detailsWidget = Text(
              'Collectible username on Fragment.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.8,
                height: 1.38,
                fontFamily: ff,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            );
          } else {
            final dateStr = formatPurchaseDate(info.purchaseDate);
            final cryptoStr = formatCrypto(info.cryptoAmount, info.cryptoCurrency);
            final fiatStr = formatFiat(info.amount, info.currency);
            final priceText =
                fiatStr.isNotEmpty ? '$cryptoStr ($fiatStr)' : cryptoStr;
            detailsWidget = Text(
              'This username was bought on Fragment on $dateStr for $priceText.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.8,
                height: 1.38,
                fontFamily: ff,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: Color(0xFF2A82F0),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '@',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                        fontFamily: ff,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '@$clean is a collectible username that belongs to',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(5, 4, 12, 4),
                    decoration: BoxDecoration(
                      color: p.settingsCard,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        PeerAvatar(
                          size: 22,
                          colorIndex: colorIndex,
                          initials: initials,
                          store: store,
                          peerId: peerId,
                          hasAvatar: hasAvatar,
                          avatarCorners: 11,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                peerTitle,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                detailsWidget,
                const SizedBox(height: 18),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: ff,
                  label: 'Learn More',
                  radius: 999,
                  height: 42,
                  onTap: () {
                    Navigator.of(dlgCtx).pop();
                    unawaited(
                      openExternalUrl(learnMoreUrl).then((ok) {
                        if (!ok) {
                          Clipboard.setData(ClipboardData(text: learnMoreUrl));
                          store.showToast('Fragment link copied');
                        }
                      }),
                    );
                  },
                ),
                const SizedBox(height: 8),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: ff,
                  label: 'Copy Link',
                  radius: 999,
                  height: 40,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: linkUrl));
                    store.showToast('Link copied');
                    Navigator.of(dlgCtx).pop();
                  },
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

Future<void> showEmojiStatusPopover(
  BuildContext context,
  ChatStore store, {
  required Offset anchorGlobal,
  required int peerId,
  int currentDocId = 0,
}) {
  if (store.customEmojiSets.isEmpty) {
    store.loadStickers();
  }
  store.loadStarGifts(peerId: peerId);
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close emoji status picker',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 180),
    reverseTransitionDuration: const Duration(milliseconds: 130),
    builder: (dlgCtx) => _EmojiStatusPopoverDialog(
      store: store,
      anchorGlobal: anchorGlobal,
      peerId: peerId,
      currentDocId: currentDocId,
    ),
    transitionBuilder: (dlgCtx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(
        parent: anim,
        curve: ExteraMotion.curve(dlgCtx, smooth: true),
      ),
      child: child,
    ),
  );
}

class _EmojiStatusPopoverDialog extends StatefulWidget {
  const _EmojiStatusPopoverDialog({
    required this.store,
    required this.anchorGlobal,
    required this.peerId,
    required this.currentDocId,
  });

  final ChatStore store;
  final Offset anchorGlobal;
  final int peerId;
  final int currentDocId;

  @override
  State<_EmojiStatusPopoverDialog> createState() =>
      _EmojiStatusPopoverDialogState();
}

class _EmojiStatusPopoverDialogState extends State<_EmojiStatusPopoverDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  int _tabIndex = 0; // 0 = Recent, 1 = Collectibles
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _applyStatus({
    required int docId,
    int until = 0,
    int collectibleId = 0,
  }) {
    widget.store.updateEmojiStatus(
      documentId: docId != 0 ? formatUint64Id(docId) : '0',
      until: until,
      collectibleId:
          collectibleId != 0 ? formatUint64Id(collectibleId) : null,
    );
    widget.store.showToast(
      docId == 0 && collectibleId == 0
          ? 'Emoji status cleared'
          : 'Emoji status updated',
    );
    Navigator.of(context).pop();
  }

  void _openDurationMenu(
    Offset globalPos, {
    required int docId,
    int collectibleId = 0,
  }) {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    showAnchoredGlassPopup(
      context,
      widget.store,
      anchorGlobal: globalPos,
      width: 170,
      items: <({
        String icon,
        String label,
        bool destructive,
        bool trailingChevron,
        VoidCallback onTap,
      })>[
        (
          icon: 'history',
          label: '1 hour',
          destructive: false,
          trailingChevron: false,
          onTap: () => _applyStatus(
            docId: docId,
            until: nowSec + 3600,
            collectibleId: collectibleId,
          ),
        ),
        (
          icon: 'history',
          label: '2 hours',
          destructive: false,
          trailingChevron: false,
          onTap: () => _applyStatus(
            docId: docId,
            until: nowSec + 7200,
            collectibleId: collectibleId,
          ),
        ),
        (
          icon: 'history',
          label: '8 hours',
          destructive: false,
          trailingChevron: false,
          onTap: () => _applyStatus(
            docId: docId,
            until: nowSec + 28800,
            collectibleId: collectibleId,
          ),
        ),
        (
          icon: 'history',
          label: '1 day',
          destructive: false,
          trailingChevron: false,
          onTap: () => _applyStatus(
            docId: docId,
            until: nowSec + 86400,
            collectibleId: collectibleId,
          ),
        ),
        (
          icon: 'history',
          label: '2 days',
          destructive: false,
          trailingChevron: false,
          onTap: () => _applyStatus(
            docId: docId,
            until: nowSec + 172800,
            collectibleId: collectibleId,
          ),
        ),
        (
          icon: 'check_circle',
          label: 'Forever',
          destructive: false,
          trailingChevron: false,
          onTap: () => _applyStatus(
            docId: docId,
            until: 0,
            collectibleId: collectibleId,
          ),
        ),
        (
          icon: 'close',
          label: 'Reset Status',
          destructive: true,
          trailingChevron: false,
          onTap: () => _applyStatus(docId: 0, until: 0),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final screen = MediaQuery.sizeOf(context);
    const popW = 304.0;
    const popH = 344.0;
    final left = (widget.anchorGlobal.dx - popW * 0.5)
        .clamp(12.0, math.max(12.0, screen.width - popW - 12.0))
        .toDouble();
    final top = (widget.anchorGlobal.dy + 6.0)
        .clamp(12.0, math.max(12.0, screen.height - popH - 12.0))
        .toDouble();
    final effectiveStyle = cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : cfg.glassSurfaceStyle;

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              onSecondaryTap: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: popW,
            height: popH,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.94, end: 1.0),
              duration: ExteraMotion.duration(
                context,
                const Duration(milliseconds: 180),
              ),
              curve: ExteraMotion.curve(context),
              builder: (_, s, child) => Transform.scale(
                scale: s,
                alignment: Alignment.topCenter,
                child: child,
              ),
              child: GlassSurface(
                palette: p,
                baseColor: p.elevatedBg,
                surfaceStyle: effectiveStyle,
                outlineStyle: cfg.glassOutlineStyle,
                borderRadius: BorderRadius.circular(22),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: AnimatedBuilder(
                  animation: store,
                  builder: (context, _) {
                    final q = _query.trim().toLowerCase();
                    final recentEntries = <CustomEmojiEntryItem>[];
                    final seenDocs = <int>{};
                    if (widget.currentDocId != 0 &&
                        seenDocs.add(widget.currentDocId)) {
                      recentEntries.add(
                        CustomEmojiEntryItem(
                          docId: widget.currentDocId,
                          emoji: '',
                        ),
                      );
                    }
                    for (final set in store.customEmojiSets) {
                      final setMatches = q.isEmpty ||
                          set.title.toLowerCase().contains(q) ||
                          set.shortName.toLowerCase().contains(q);
                      for (final item in set.items) {
                        if (item.docId == 0 || !seenDocs.add(item.docId)) {
                          continue;
                        }
                        if (setMatches ||
                            item.emoji.toLowerCase().contains(q)) {
                          recentEntries.add(item);
                          if (recentEntries.length >= 96) {
                            break;
                          }
                        }
                      }
                      if (recentEntries.length >= 96) {
                        break;
                      }
                    }

                    final collectibles = store
                        .starGiftsFor(widget.peerId)
                        .where((g) =>
                            g.isUnique &&
                            !g.refunded &&
                            g.docId != 0 &&
                            (q.isEmpty ||
                                g.title.toLowerCase().contains(q) ||
                                g.modelName.toLowerCase().contains(q) ||
                                g.slug.toLowerCase().contains(q)))
                        .toList(growable: false);

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: _PopoverTabChip(
                                label: 'Recent',
                                icon: 'emoji_recent',
                                selected: _tabIndex == 0,
                                palette: p,
                                fontFamily: ff,
                                onTap: () => setState(() => _tabIndex = 0),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _PopoverTabChip(
                                label: 'Collectibles',
                                icon: 'star',
                                selected: _tabIndex == 1,
                                palette: p,
                                fontFamily: ff,
                                onTap: () => setState(() => _tabIndex = 1),
                              ),
                            ),
                            if (widget.currentDocId != 0) ...<Widget>[
                              const SizedBox(width: 6),
                              _IconActionBtn(
                                tooltip: 'Reset Status',
                                palette: p,
                                icon: 'close',
                                iconColor: const Color(0xFFEF4444),
                                onTap: () => _applyStatus(docId: 0, until: 0),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: p.isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            children: <Widget>[
                              SolarIcon(
                                'search',
                                size: 15,
                                color: p.iconSecondary,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: TextField(
                                  controller: _searchCtrl,
                                  onChanged: (v) =>
                                      setState(() => _query = v),
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12.6,
                                    fontFamily: ff,
                                  ),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    border: InputBorder.none,
                                    hintText: 'Search',
                                    hintStyle: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 12.6,
                                      fontFamily: ff,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Right-click an emoji to set a timer',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 11.2,
                            fontFamily: ff,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: _tabIndex == 0
                              ? (recentEntries.isEmpty
                                  ? Center(
                                      child: Text(
                                        'No custom emojis found',
                                        style: TextStyle(
                                          color: p.textMuted,
                                          fontSize: 12.2,
                                          fontFamily: ff,
                                        ),
                                      ),
                                    )
                                  : GridView.builder(
                                      padding: EdgeInsets.zero,
                                      gridDelegate:
                                          const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 6,
                                        crossAxisSpacing: 4,
                                        mainAxisSpacing: 4,
                                      ),
                                      itemCount: recentEntries.length,
                                      itemBuilder: (context, idx) {
                                        final item = recentEntries[idx];
                                        final isSelected =
                                            item.docId == widget.currentDocId;
                                        return RepaintBoundary(
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () => _applyStatus(
                                              docId: item.docId,
                                              until: 0,
                                            ),
                                            onSecondaryTapUp: (d) =>
                                                _openDurationMenu(
                                              d.globalPosition,
                                              docId: item.docId,
                                            ),
                                            onLongPressStart: (d) =>
                                                _openDurationMenu(
                                              d.globalPosition,
                                              docId: item.docId,
                                            ),
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? p.accentSoft
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              alignment: Alignment.center,
                                              child: AnimatedCustomEmoji(
                                                store: store,
                                                docId: item.docId,
                                                size: 30,
                                                color: p.accent,
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ))
                              : (collectibles.isEmpty
                                  ? Center(
                                      child: Text(
                                        'No collectible gifts yet',
                                        style: TextStyle(
                                          color: p.textMuted,
                                          fontSize: 12.2,
                                          fontFamily: ff,
                                        ),
                                      ),
                                    )
                                  : GridView.builder(
                                      gridDelegate:
                                          const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 4,
                                        crossAxisSpacing: 6,
                                        mainAxisSpacing: 6,
                                      ),
                                      itemCount: collectibles.length,
                                      itemBuilder: (context, idx) {
                                        final g = collectibles[idx];
                                        final cid = g.uniqueId != 0
                                            ? g.uniqueId
                                            : g.id;
                                        return RepaintBoundary(
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () => _applyStatus(
                                              docId: g.docId,
                                              until: 0,
                                              collectibleId: cid,
                                            ),
                                            onSecondaryTapUp: (d) =>
                                                _openDurationMenu(
                                              d.globalPosition,
                                              docId: g.docId,
                                              collectibleId: cid,
                                            ),
                                            onLongPressStart: (d) =>
                                                _openDurationMenu(
                                              d.globalPosition,
                                              docId: g.docId,
                                              collectibleId: cid,
                                            ),
                                            child: Container(
                                              decoration: _giftDecoration(
                                                g,
                                                p,
                                                radius: 12,
                                              ),
                                              alignment: Alignment.center,
                                              child: TelegramGiftStickerThumb(
                                                store: store,
                                                docId: g.docId,
                                                size: 40,
                                                animate: true,
                                                streamKey:
                                                    'status_col:${g.docId}:$idx',
                                                fallbackColor: Colors.white,
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    )),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PopoverTabChip extends StatelessWidget {
  const _PopoverTabChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final String icon;
  final bool selected;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected
                ? p.accentSoft
                : (p.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04)),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SolarIcon(
                icon,
                size: 14,
                color: selected ? p.accent : p.iconSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? p.accent : p.textSecondary,
                  fontSize: 12.0,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showAutoDeleteTtlDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required int currentTtl,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  const options = <({int value, String label})>[
    (value: 0, label: 'Off'),
    (value: 86400, label: '1 day'),
    (value: 604800, label: '1 week'),
    (value: 2592000, label: '1 month'),
    (value: 7776000, label: '3 months'),
    (value: 15552000, label: '6 months'),
    (value: 31536000, label: '1 year'),
  ];
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Auto-Delete Messages',
      width: 350,
      maxHeight: 440,
      fontFamily: ff,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
        child: ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: cfg.sectionRadius,
          dividerIndent: 48,
          children: <Widget>[
            for (final opt in options)
              ExteraSettingsRow(
                palette: p,
                fontFamily: ff,
                icon: 'autodelete',
                iconColor: opt.value == currentTtl ? p.accent : p.iconSecondary,
                title: opt.label,
                trailing: opt.value == currentTtl
                    ? SolarIcon('check', size: 17, color: p.accent)
                    : null,
                onTap: () {
                  store.updateChatAdmin(
                    peerId,
                    'set_history_ttl',
                    extra: <String, dynamic>{'period': opt.value},
                  );
                  store.showToast(
                    opt.value == 0
                        ? 'Auto-delete disabled'
                        : 'Auto-delete set to ${opt.label}',
                  );
                  Navigator.of(ctx).pop();
                },
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showAddPeerToFolderDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
}) {
  store.loadFoldersDetail();
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final folders = store.foldersDetail;
        return ExteraDialogShell(
          palette: p,
          config: cfg,
          fontFamily: ff,
          title: 'Add to Folder',
          width: 360,
          maxHeight: 460,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 10),
                if (folders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SolarIcon('folder', size: 32, color: p.iconSecondary),
                        const SizedBox(height: 8),
                        Text(
                          'No custom folders yet',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.0,
                            fontFamily: ff,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Manage Folders',
                          onTap: () {
                            Navigator.of(dialogCtx).pop();
                            showExteraSettingsModal(
                              context,
                              store,
                              initialPage: 'folders',
                            );
                          },
                        ),
                      ],
                    ),
                  )
                else
                  Flexible(
                    child: SingleChildScrollView(
                      child: ExteraSectionCard(
                        palette: p,
                        radius: cfg.sectionRadius,
                        dividerIndent: 48.0,
                        children: <Widget>[
                          for (final f in folders)
                            Builder(
                              builder: (_) {
                                final included =
                                    f.includePeerIds.contains(peerId);
                                return ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: ff,
                                  icon: f.icon.startsWith('filter_')
                                      ? f.icon
                                      : 'folder',
                                  iconColor:
                                      included ? p.accent : p.iconSecondary,
                                  title: f.title,
                                  trailing: SolarIcon(
                                    included ? 'check_circle' : 'add',
                                    size: 18,
                                    color:
                                        included ? p.accent : p.iconSecondary,
                                  ),
                                  onTap: () {
                                    final nextInc =
                                        List<int>.from(f.includePeerIds);
                                    final nextExc =
                                        List<int>.from(f.excludePeerIds);
                                    if (included) {
                                      nextInc.remove(peerId);
                                    } else {
                                      if (!nextInc.contains(peerId)) {
                                        nextInc.add(peerId);
                                      }
                                      nextExc.remove(peerId);
                                    }
                                    store.bridge.saveFolder(<String, dynamic>{
                                      'id': f.id,
                                      'title': f.title,
                                      'icon': f.iconEmoji.isNotEmpty
                                          ? f.iconEmoji
                                          : f.icon,
                                      'contacts': f.contacts,
                                      'nonContacts': f.nonContacts,
                                      'groups': f.groups,
                                      'channels': f.channels,
                                      'bots': f.bots,
                                      'excludeMuted': f.excludeMuted,
                                      'excludeRead': f.excludeRead,
                                      'excludeArchived': f.excludeArchived,
                                      'includePeerIds': nextInc
                                          .map((id) => '$id')
                                          .toList(growable: false),
                                      'excludePeerIds': nextExc
                                          .map((id) => '$id')
                                          .toList(growable: false),
                                    });
                                    store.loadFoldersDetail();
                                    store.showToast(
                                      included
                                          ? 'Removed from "${f.title}"'
                                          : 'Added to "${f.title}"',
                                    );
                                  },
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: ff,
                  label: 'Done',
                  onTap: () => Navigator.of(dialogCtx).pop(),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Future<void> showReportPeerDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  const reasons = <String>[
    'Spam',
    'Violence',
    'Pornography',
    'Child Abuse',
    'Copyright',
    'Fake',
    'Other',
  ];
  var selectedReason = reasons.first;
  final noteCtrl = TextEditingController();

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => StatefulBuilder(
      builder: (_, setModalState) => ExteraDialogShell(
        palette: p,
        config: cfg,
        fontFamily: ff,
        title: 'Report $title',
        width: 390,
        maxHeight: 540,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraSectionCard(
                palette: p,
                radius: cfg.sectionRadius,
                dividerIndent: 16.0,
                children: <Widget>[
                  for (final reason in reasons)
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: ff,
                      title: reason,
                      trailing: selectedReason == reason
                          ? SolarIcon(
                              'check_circle',
                              size: 18,
                              color: p.accent,
                            )
                          : null,
                      onTap: () =>
                          setModalState(() => selectedReason = reason),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ExteraTextField(
                controller: noteCtrl,
                palette: p,
                fontFamily: ff,
                labelText: 'Additional details (optional)',
                hintText: 'Describe the issue...',
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Cancel',
                      onTap: () => Navigator.of(dialogCtx).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Report',
                      danger: true,
                      onTap: () {
                        Navigator.of(dialogCtx).pop();
                        store.showToast('Report submitted ($selectedReason)');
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
  ).whenComplete(noteCtrl.dispose);
}

Future<void> showSearchMembersDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final searchCtrl = TextEditingController();
  var query = '';
  store.loadChatParticipants(peerId, 'recent');

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dlgCtx) => StatefulBuilder(
      builder: (ctx, setModalState) => ExteraDialogShell(
        palette: p,
        config: cfg,
        title: 'Search Members',
        width: 410,
        maxHeight: 540,
        fontFamily: ff,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: ExteraTextField(
                controller: searchCtrl,
                palette: p,
                fontFamily: ff,
                labelText: 'Search in $title',
                prefixIcon: 'search',
                onChanged: (v) {
                  setModalState(() => query = v);
                  store.loadChatParticipants(peerId, 'recent', query: v.trim());
                },
              ),
            ),
            Expanded(
              child: AnimatedBuilder(
                animation: store,
                builder: (context, _) {
                  final q = query.trim().toLowerCase();
                  final all = store.chatParticipantsFor(peerId, 'recent');
                  final filtered = q.isEmpty
                      ? all
                      : all
                          .where((m) =>
                              m.name.toLowerCase().contains(q) ||
                              m.username.toLowerCase().contains(q))
                          .toList(growable: false);
                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        'No matching members',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.0,
                          fontFamily: ff,
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final member = filtered[i];
                      return _ProfileMemberRow(
                        store: store,
                        palette: p,
                        member: member,
                        avatarCorners: cfg.avatarCorners,
                        fontFamily: ff,
                        onTap: () {
                          Navigator.of(dlgCtx).pop();
                          showPeerProfileModal(
                            context,
                            store,
                            peerId: member.peerId,
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  ).whenComplete(searchCtrl.dispose);
}

Future<void> showChangeUsernameDialog(
  BuildContext context,
  ChatStore store,
) async {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final current = store.session.selfUsername.replaceFirst(RegExp(r'^@+'), '');
  final ctrl = TextEditingController(text: current);

  await showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final clean = ctrl.text.trim().replaceFirst(RegExp(r'^@+'), '');
        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Change Username',
          width: 390,
          maxHeight: 330,
          fontFamily: ff,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraTextField(
                  controller: ctrl,
                  palette: p,
                  fontFamily: ff,
                  labelText: 'Username',
                  hintText: 'username',
                  prefixIcon: 'profile',
                  onChanged: (_) => setModalState(() {}),
                ),
                const SizedBox(height: 8),
                Text(
                  clean.isEmpty
                      ? 'Leave empty to remove your public username.'
                      : 'Public link: https://t.me/$clean',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.2,
                    fontFamily: ff,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: ff,
                        label: 'Cancel',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: ff,
                        icon: 'check',
                        label: 'Save',
                        onTap: () {
                          final s = store.session;
                          final firstName = s.selfFirstName.isNotEmpty
                              ? s.selfFirstName
                              : s.selfName;
                          store.updateProfile(
                            firstName: firstName,
                            lastName: s.selfLastName,
                            bio: s.selfBio,
                            username: clean,
                          );
                          store.showToast('Username updated');
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  ctrl.dispose();
}

Future<void> showChangeProfileColorDialog(
  BuildContext context,
  ChatStore store,
) {
  store.loadPeerColors();
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final selfProf = store.selfProfile;
  var selectedIdx = selfProf != null && selfProf.profileColorIndex >= 0
      ? selfProf.profileColorIndex
      : store.peerColorsPalette.selfProfileColorIndex;

  Color entryColor(PeerColorEntry e) {
    final list = p.isDark && e.darkColors.isNotEmpty
        ? e.darkColors
        : (e.colors.isNotEmpty
            ? e.colors
            : (e.bgColors.isNotEmpty ? e.bgColors : e.palette));
    final rgb = list.isNotEmpty ? list.first : null;
    return rgb != null && rgb != 0
        ? (rgb <= 0xFFFFFF ? Color(0xFF000000 | rgb) : Color(rgb))
        : ExteraTokens.peerColor(e.index);
  }

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final entries = store.peerColorsPalette.profileColors;
          final swatches = entries.isNotEmpty
              ? entries
                  .map((e) => (index: e.index, color: entryColor(e)))
                  .toList(growable: false)
              : List<({int index, Color color})>.generate(
                  ExteraTokens.peerColors.length,
                  (i) => (index: i, color: ExteraTokens.peerColor(i)),
                );
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            title: 'Profile Color',
            width: 380,
            maxHeight: 420,
            fontFamily: ff,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      for (final sw in swatches)
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () =>
                                setModalState(() => selectedIdx = sw.index),
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: sw.color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selectedIdx == sw.index
                                      ? Colors.white
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: selectedIdx == sw.index
                                  ? const SolarIcon(
                                      'check',
                                      size: 18,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Reset',
                          onTap: () {
                            store.updatePeerColor(-1, isProfile: true);
                            store.showToast('Profile color reset');
                            Navigator.of(ctx).pop();
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ExteraPrimaryButton(
                          palette: p,
                          fontFamily: ff,
                          icon: 'check',
                          label: 'Apply',
                          onTap: () {
                            store.updatePeerColor(selectedIdx, isProfile: true);
                            store.showToast('Profile color updated');
                            Navigator.of(ctx).pop();
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

Future<void> confirmAndDeleteMyMessages(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
}) async {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final ok = await showExteraConfirmDialog(
    context,
    palette: p,
    config: cfg,
    title: 'Delete My Messages',
    message: 'Delete all messages you sent in "$title"?',
    confirmLabel: 'Delete',
    destructive: true,
    fontFamily: ff,
  );
  if (!ok) {
    return;
  }
  store.clearChatHistory(peerId, revoke: true);
  store.showToast('Messages deleted');
}
