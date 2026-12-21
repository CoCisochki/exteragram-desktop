import 'dart:async';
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
import 'chat_admin_modal.dart';
import 'extera_m3_controls.dart';
import 'extera_settings_modal.dart';
import 'gift_visual_helpers.dart';
import 'glass_surface.dart';
import 'media_viewer_dialog.dart';
import 'peer_avatar.dart';
import 'peer_badges_row.dart';
import 'qr_code_modal.dart';
import 'solar_icon.dart';
import 'star_gift_detail_modal.dart';
import 'star_gift_shop_modal.dart';
import 'wallet_modal.dart';

Future<void> showPeerProfileModal(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  String? initialTab,
}) {
  final duration = ExteraMotion.duration(
    context,
    const Duration(milliseconds: 240),
  );
  final curve = ExteraSprings.smooth;

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close profile',
    barrierColor: Colors.black.withValues(alpha: 0.54),
    transitionDuration: duration,
    pageBuilder: (dialogCtx, _, __) {
      return _PeerProfileModal(
        store: store,
        peerId: peerId,
        initialTab: initialTab,
      );
    },
    transitionBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(parent: animation, curve: curve);
      final fadeCurved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: fadeCurved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

enum _ProfileTab { posts, archivedPosts, members, media, files, links, voice, gifts, groups }

enum _CopyField { username, phone, bio, peerId }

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
  final Set<String> _requestedMedia = <String>{};
  final Map<int, bool> _blockedOverrides = <int, bool>{};

  _ProfileTab _activeTab = _ProfileTab.media;
  int _selectedCollectionId = 0;
  _CopyField? _copiedField;
  Timer? _copyTimer;
  Timer? _muteTickTimer;
  bool _scrolled = false;
  bool _revealPhone = false;
  bool _revealId = false;
  bool _commonGroupsLoaded = false;
  bool _adminLoaded = false;
  bool _participantsLoaded = false;
  bool _userPickedTab = false;
  bool _moreMenuOpen = false;
  int _avatarPickSeq = 0;
  StreamSubscription<BridgeJsonEvent>? _avatarPickSub;
  VoidCallback? _previousBackHandler;

  int get _targetPeerId =>
      widget.peerId != 0 ? widget.peerId : widget.store.session.selfId;

  @override
  void initState() {
    super.initState();
    switch (widget.initialTab) {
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
    _requestedMedia.add('photos');
    widget.store.loadSharedMedia(pid, 'photos');

    final resolved = _resolveProfileData();
    final info = resolved.info;
    final isSelf = pid == widget.store.session.selfId || (info?.isSelf ?? false);
    if (isSelf) {
      widget.store.loadWalletState();
    }
    final kind = resolved.peerKind;
    if (kind == 'group' || kind == 'channel') {
      _adminLoaded = true;
      widget.store.loadChatAdmin(pid);
      if (kind == 'group') {
        _activeTab = _ProfileTab.members;
        _participantsLoaded = true;
        widget.store.loadChatParticipants(pid, 'recent');
      }
    }
    if (!isSelf && kind != 'channel' && kind != 'group') {
      _commonGroupsLoaded = true;
      widget.store.loadCommonGroups(pid);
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
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) {
      return;
    }
    final next = _scrollCtrl.offset > 120.0;
    if (next != _scrolled) {
      setState(() => _scrolled = next);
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
    final membersCount = info?.membersCount ?? 0;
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

  static String _formatCount(int count) {
    final s = count.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(s[i]);
    }
    return buf.toString();
  }

  static String _tabKey(_ProfileTab tab) => switch (tab) {
        _ProfileTab.posts => 'posts',
        _ProfileTab.archivedPosts => 'archived_posts',
        _ProfileTab.members => 'members',
        _ProfileTab.media => 'photos',
        _ProfileTab.files => 'files',
        _ProfileTab.links => 'links',
        _ProfileTab.voice => 'voice',
        _ProfileTab.gifts => 'gifts',
        _ProfileTab.groups => 'groups',
      };

  void _selectTab(_ProfileTab tab) {
    setState(() {
      _activeTab = tab;
      _userPickedTab = true;
    });
    final pid = _targetPeerId;
    if (pid == 0) {
      return;
    }
    if (tab == _ProfileTab.posts || tab == _ProfileTab.archivedPosts) {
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

  Future<void> _openAvatarPreview(
    String title,
    int colorIndex,
    String initials,
    Uint8List? avatarBytes,
    double avatarCorners,
    String fontFamily,
  ) async {
    await showExteraDialog<void>(
      context: context,
      barrierColor: const Color(0xDC000000),
      builder: (ctx) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(ctx).pop(),
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(
                        avatarCorners >= 28 ? 160 : avatarCorners * 2.5,
                      ),
                      child: SizedBox(
                        width: 300,
                        height: 300,
                        child: avatarBytes != null
                            ? Image.memory(
                                avatarBytes,
                                fit: BoxFit.cover,
                                filterQuality: FilterQuality.high,
                              )
                            : PeerAvatar(
                                size: 300,
                                colorIndex: colorIndex,
                                initials: initials,
                                avatarCorners: avatarCorners,
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          title,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 20,
                right: 20,
                child: _TopBarIconButton(
                  icon: 'close',
                  tooltip: 'Close',
                  iconColor: Colors.white,
                  hoverColor: Colors.white.withValues(alpha: 0.14),
                  onTap: () => Navigator.of(ctx).pop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openManageCollectionsModal(
    int pid,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) async {
    final titleCtrl = TextEditingController();
    final selectedSavedIds = <String>{};
    int? editingCollectionId;

    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return ListenableBuilder(
            listenable: widget.store,
            builder: (context, _) {
              final collections = widget.store.starGiftCollectionsFor(pid);
              final gifts = widget.store
                  .starGiftsFor(pid)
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
                      if (gifts.isNotEmpty && editingCollectionId == null) ...<Widget>[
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
                                            : Colors.black.withValues(alpha: 0.05)),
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
                                  widget.store.starGiftCollectionsAction(
                                    <String, dynamic>{
                                      'action': 'update',
                                      'peerId': pid.toString(),
                                      'collectionId': editingCollectionId,
                                      'title': title,
                                    },
                                  );
                                  setDialogState(() {
                                    editingCollectionId = null;
                                    titleCtrl.clear();
                                  });
                                } else {
                                  widget.store.starGiftCollectionsAction(
                                    <String, dynamic>{
                                      'action': 'create',
                                      'peerId': pid.toString(),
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
                                          '${col.giftsCount} gifts',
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
                                        widget.store.starGiftCollectionsAction(
                                          <String, dynamic>{
                                            'action': 'reorder',
                                            'peerId': pid.toString(),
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
                                      if (_selectedCollectionId ==
                                          col.collectionId) {
                                        setState(
                                            () => _selectedCollectionId = 0);
                                      }
                                      widget.store.starGiftCollectionsAction(
                                        <String, dynamic>{
                                          'action': 'delete',
                                          'peerId': pid.toString(),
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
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
            (info?.giftsCount ?? 0) > 0 ||
            data.peerKind == 'user' ||
            data.peerKind == 'channel';
        final showGroupsTab = (!data.isSelf && data.peerKind == 'user') ||
            commonGroups.isNotEmpty ||
            (info?.commonChatsCount ?? 0) > 0;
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
        final showMembersTab = data.peerKind == 'group' ||
            (data.peerKind == 'channel' &&
                (isGroupOrChannelAdmin || (admin?.isMegagroup ?? false)));

        if (isGroupOrChannel && !_adminLoaded) {
          _adminLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadChatAdmin(pid);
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
        if (_activeTab == _ProfileTab.members && !showMembersTab) {
          _activeTab = _ProfileTab.media;
        }
        if (_activeTab == _ProfileTab.groups && !showGroupsTab) {
          _activeTab = showMembersTab ? _ProfileTab.members : _ProfileTab.media;
        }

        final showCallButtons = data.peerKind == 'user' && !data.isSelf;
        final showLineDivider = config.dividerStyle == DividerStyle.line;
        final useBlur = config.headerBlurStyle != HeaderBlurStyle.solid;

        // Collectible / accent radial backdrop resolution (prioritizing worn collectible)
        final giftPriority = prioritizeProfileGifts(gifts);
        final wornGift = data.wornCollectibleId != 0
            ? StarGiftItem(
                id: data.wornCollectibleId,
                uniqueId: data.wornCollectibleId,
                docId: data.wornCollectibleDocId,
                patternDocId: data.wornCollectiblePatternDocId,
                stars: 0,
                message: '',
                date: 0,
                anonymous: false,
                pinned: false,
                upgradable: false,
                limitedCount: 0,
                limitedLeft: 0,
                title: data.wornCollectibleTitle.isNotEmpty
                    ? data.wornCollectibleTitle
                    : 'Collectible',
                number: 0,
                slug: data.wornCollectibleSlug,
                fromName: '',
                isUnique: true,
                worn: true,
                backdropCenter: data.wornCollectibleCenterColor,
                backdropCenterColor: data.wornCollectibleCenterColor,
                backdropEdge: data.wornCollectibleEdgeColor,
                backdropEdgeColor: data.wornCollectibleEdgeColor,
                backdropPattern: data.wornCollectiblePatternColor,
                backdropText: data.wornCollectibleTextColor,
                ownerPeerId: pid,
              )
            : null;
        final backdropGift = giftPriority.backdropGift;
        final badgeGift = giftPriority.badgeGift ?? wornGift;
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
          infoRows.add(
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: masked ? '••••••••••' : data.phone,
              subtitle: masked ? 'Mobile · Tap to reveal' : 'Mobile',
              onTap: () {
                if (masked) {
                  setState(() => _revealPhone = true);
                } else {
                  _copyValue(data.phone, _CopyField.phone, 'Mobile copied');
                }
              },
              trailing: isCopied
                  ? _CopiedBadge(palette: p, fontFamily: fontFamily)
                  : strictMask
                      ? _IconActionBtn(
                          tooltip: _revealPhone ? 'Hide mobile' : 'Reveal mobile',
                          palette: p,
                          icon: _revealPhone ? 'eye_off' : 'eye',
                          onTap: () =>
                              setState(() => _revealPhone = !_revealPhone),
                        )
                      : SolarIcon('copy', size: 15, color: p.iconSecondary),
            ),
          );
        }

        if (data.about.isNotEmpty) {
          final isCopied = _copiedField == _CopyField.bio;
          infoRows.add(
            _ProfileBioRow(
              palette: p,
              fontFamily: fontFamily,
              value: data.about,
              label: data.peerKind == 'user' ? 'Bio' : 'About',
              copied: isCopied,
              onTap: () => _copyValue(data.about, _CopyField.bio, 'Bio copied'),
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
              onTap: () => _copyValue(
                formattedUsername,
                _CopyField.username,
                'Username copied',
              ),
              trailing: isCopied
                  ? _CopiedBadge(palette: p, fontFamily: fontFamily)
                  : _IconActionBtn(
                      tooltip: 'QR Code',
                      palette: p,
                      icon: 'qr',
                      iconColor: p.accent,
                      onTap: () => _openQr(
                        data.title,
                        data.username,
                        data.colorIndex,
                        peerKind: data.peerKind,
                        bareId: bareId,
                      ),
                    ),
            ),
          );
        }

        if (data.displayId.isNotEmpty) {
          final maskId = config.ayuStreamerMode && !_revealId;
          final isCopied = _copiedField == _CopyField.peerId;
          final idLabel = data.peerKind == 'user' ? 'User ID' : 'Peer ID';
          final dcLoc = data.info?.dcLocation.trim() ?? '';
          final idSubtitle = maskId
              ? (dcLoc.isNotEmpty
                  ? '$dcLoc · Tap to reveal'
                  : '$idLabel · Tap to reveal')
              : (dcLoc.isNotEmpty ? dcLoc : idLabel);
          infoRows.add(
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: maskId ? '••••••••' : data.displayId,
              subtitle: idSubtitle,
              onTap: () {
                if (maskId) {
                  setState(() => _revealId = true);
                } else {
                  _copyValue(
                    data.displayId,
                    _CopyField.peerId,
                    '$idLabel copied',
                  );
                }
              },
              trailing: isCopied
                  ? _CopiedBadge(palette: p, fontFamily: fontFamily)
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (data.peerKind == 'user' && !maskId) ...<Widget>[
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: Tooltip(
                              message: 'Estimated registration date',
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  final parsedBare =
                                      int.tryParse(data.displayId) ?? 0;
                                  final est =
                                      estimateTelegramRegDate(parsedBare);
                                  showExteraDialog<void>(
                                    context: context,
                                    barrierDismissible: true,
                                    builder: (dlgCtx) => Dialog(
                                      backgroundColor: Colors.transparent,
                                      insetPadding: const EdgeInsets.all(24),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 320,
                                        ),
                                        child: GlassSurface(
                                          palette: p,
                                          surfaceStyle:
                                              config.glassSurfaceStyle,
                                          outlineStyle:
                                              GlassOutlineStyle.hidden,
                                          baseColor: p.settingsCard,
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              20,
                                              20,
                                              20,
                                              16,
                                            ),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: <Widget>[
                                                Row(
                                                  children: <Widget>[
                                                    CalendarOutlineIcon(
                                                      size: 18,
                                                      color: p.accent,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        'Registration Date',
                                                        style: TextStyle(
                                                          color: p.textPrimary,
                                                          fontSize: 16.0,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          fontFamily:
                                                              fontFamily,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 10),
                                                Text(
                                                  est.label,
                                                  style: TextStyle(
                                                    color: p.accent,
                                                    fontSize: 18.0,
                                                    fontWeight: FontWeight.w700,
                                                    fontFamily: fontFamily,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Text(
                                                  est.detail,
                                                  style: TextStyle(
                                                    color: p.textSecondary,
                                                    fontSize: 12.4,
                                                    height: 1.35,
                                                    fontFamily: fontFamily,
                                                  ),
                                                ),
                                                const SizedBox(height: 14),
                                                ExteraPrimaryButton(
                                                  palette: p,
                                                  fontFamily: fontFamily,
                                                  radius: 12,
                                                  label: 'OK',
                                                  onTap: () =>
                                                      Navigator.of(dlgCtx)
                                                          .pop(),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(5),
                                  child: CalendarOutlineIcon(
                                    size: 16,
                                    color: p.accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        config.ayuStreamerMode
                            ? _IconActionBtn(
                                tooltip: _revealId ? 'Hide ID' : 'Reveal ID',
                                palette: p,
                                icon: _revealId ? 'eye_off' : 'eye',
                                onTap: () =>
                                    setState(() => _revealId = !_revealId),
                              )
                            : SolarIcon(
                                'copy',
                                size: 15,
                                color: p.iconSecondary,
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
              icon: 'gift',
              title: data.birthday,
              subtitle: 'Birthday',
            ),
          );
        }

        if (data.info != null &&
            (data.info!.businessWorkHoursSummary.trim().isNotEmpty ||
                data.info!.businessIsOpen != null)) {
          infoRows.add(
            ProfileBusinessHoursRow(
              palette: p,
              fontFamily: fontFamily,
              summary: data.info!.businessWorkHoursSummary.trim(),
              isOpen: data.info!.businessIsOpen,
            ),
          );
        }

        if (data.info != null &&
            data.info!.businessLocationAddress.trim().isNotEmpty) {
          final addr = data.info!.businessLocationAddress.trim();
          infoRows.add(
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: addr,
              subtitle: 'Business Location',
              leading: LocationPinIcon(size: 18, color: p.iconSecondary),
              trailing: SolarIcon('copy', size: 15, color: p.iconSecondary),
              onTap: () {
                Clipboard.setData(ClipboardData(text: addr));
                store.showToast('Address copied');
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

        final tabs = <({_ProfileTab tab, String label})>[
          if (data.isSelf) (tab: _ProfileTab.posts, label: 'Posts'),
          if (showMembersTab) (tab: _ProfileTab.members, label: 'Members'),
          (tab: _ProfileTab.media, label: 'Media'),
          (tab: _ProfileTab.files, label: 'Files'),
          (tab: _ProfileTab.links, label: 'Links'),
          (tab: _ProfileTab.voice, label: 'Voice'),
          if (showGiftsTab) (tab: _ProfileTab.gifts, label: 'Gifts'),
          if (showGroupsTab) (tab: _ProfileTab.groups, label: 'Groups'),
          if (data.isSelf)
            (tab: _ProfileTab.archivedPosts, label: 'Archived Posts'),
        ];

        // 3 primary translucent glass action pills matching phone_14_profile.png
        final actions = <({
          String icon,
          String label,
          bool active,
          VoidCallback onTap,
        })>[
          if (data.isSelf) ...<({
            String icon,
            String label,
            bool active,
            VoidCallback onTap,
          })>[
            (
              icon: 'camera',
              label: 'Set Photo',
              active: false,
              onTap: _pickProfilePhoto,
            ),
            (
              icon: 'edit',
              label: 'Edit Info',
              active: false,
              onTap: _openEditSelf,
            ),
            (
              icon: 'settings',
              label: 'Settings',
              active: false,
              onTap: _openSettingsSelf,
            ),
          ] else if (isGroupOrChannel) ...<({
            String icon,
            String label,
            bool active,
            VoidCallback onTap,
          })>[
            (
              icon: 'chat_bubble',
              label: 'Message',
              active: false,
              onTap: () {
                Navigator.of(context).pop();
                store.openChat(pid);
              },
            ),
            (
              icon: data.isMuted ? 'unmute' : 'mute',
              label: formatPeerMutePillLabel(
                isMuted: data.isMuted,
                muteUntil: data.muteUntil,
              ),
              active: data.isMuted,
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
            ),
            (
              icon: 'edit',
              label: 'Edit',
              active: false,
              onTap: () => showChatAdminModal(context, store, pid),
            ),
          ] else ...<({
            String icon,
            String label,
            bool active,
            VoidCallback onTap,
          })>[
            (
              icon: 'chat_bubble',
              label: 'Message',
              active: false,
              onTap: () {
                Navigator.of(context).pop();
                store.openChat(pid);
              },
            ),
            if (showCallButtons)
              (
                icon: 'calls',
                label: 'Call',
                active: false,
                onTap: () {
                  Navigator.of(context).pop();
                  store.startCall(pid, video: false);
                },
              )
            else
              (
                icon: data.isMuted ? 'unmute' : 'mute',
                label: formatPeerMutePillLabel(
                  isMuted: data.isMuted,
                  muteUntil: data.muteUntil,
                ),
                active: data.isMuted,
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
              ),
            (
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
          VoidCallback onTap,
        })>[
          if (data.isSelf) ...<({
            String icon,
            String label,
            bool destructive,
            VoidCallback onTap,
          })>[
            (
              icon: 'gift',
              label: 'Send Gift to Myself',
              destructive: false,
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
              onTap: () =>
                  _openManageCollectionsModal(pid, p, config, fontFamily),
            ),
          ],
          if (!data.isSelf && showCallButtons) ...<({
            String icon,
            String label,
            bool destructive,
            VoidCallback onTap,
          })>[
            (
              icon: 'video',
              label: 'Video Call',
              destructive: false,
              onTap: () {
                Navigator.of(context).pop();
                store.startCall(pid, video: true);
              },
            ),
            (
              icon: data.isMuted ? 'unmute' : 'mute',
              label: data.isMuted
                  ? 'Notification Options'
                  : 'Mute Notifications',
              destructive: false,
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
            ),
          ],
          if (data.peerKind == 'channel')
            (
              icon: 'gift',
              label: 'Send Gift',
              destructive: false,
              onTap: () => showSendStarGiftModal(
                context,
                store,
                peerId: pid,
                peerTitle: data.title,
              ),
            ),
          (
            icon: 'share',
            label: 'Share Profile',
            destructive: false,
            onTap: () => _openQr(
              data.title,
              data.username,
              data.colorIndex,
              peerKind: data.peerKind,
              bareId: bareId,
            ),
          ),
          if (canBlockPeer)
            (
              icon: 'block',
              label: isBlocked ? 'Unblock User' : 'Block User',
              destructive: true,
              onTap: () => _togglePeerBlocked(pid),
            ),
        ];

        final screenW = MediaQuery.of(context).size.width;
        final screenH = MediaQuery.of(context).size.height;
        final maxModalW = math.min(520.0, math.max(300.0, screenW - 32.0));
        final maxModalH = math.min(760.0, screenH * 0.88);
        final animateGifts = store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersPanel);
        final starLevel = data.info?.starsRatingLevel ?? 0;
        final heroHeight = 304.0 +
            (badgeGift != null ? 32.0 : 0.0) +
            (data.isSelf ? 44.0 : 0.0);
        final giftTabThumbs = gifts
            .where((g) => g.docId != 0)
            .take(3)
            .map((g) => g.docId)
            .toList(growable: false);

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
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
                        SliverAppBar(
                          pinned: true,
                          elevation: 0,
                          scrolledUnderElevation: 0,
                          automaticallyImplyLeading: false,
                          toolbarHeight: 58,
                          collapsedHeight: 58,
                          expandedHeight: heroHeight,
                          backgroundColor: Colors.transparent,
                          surfaceTintColor: Colors.transparent,
                          flexibleSpace: LayoutBuilder(
                            builder: (context, constraints) {
                              final curH = constraints.biggest.height;
                              final span = math.max(1.0, heroHeight - 58.0);
                              final collapseT =
                                  ((heroHeight - curH) / span).clamp(0.0, 1.0);
                              final contentOpacity =
                                  (1.0 - collapseT * 1.45).clamp(0.0, 1.0);
                              final barOpaque = collapseT >= 0.85
                                  ? 1.0
                                  : Curves.easeIn.transform(collapseT);
                              final showBarTitle = collapseT >= 0.72;
                              final barBg = showBarTitle || barOpaque > 0.96
                                  ? p.settingsCanvas
                                  : p.settingsCanvas
                                      .withValues(alpha: barOpaque);
                              final iconCol = showBarTitle
                                  ? p.iconPrimary
                                  : Colors.white;
                              final iconHover = showBarTitle
                                  ? p.hoverRow
                                  : Colors.white.withValues(alpha: 0.22);
                              final iconBase = showBarTitle
                                  ? Colors.transparent
                                  : Colors.black.withValues(alpha: 0.24);

                              return ClipRect(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: RadialGradient(
                                          center: const Alignment(0, -0.35),
                                          radius: 1.2,
                                          colors: <Color>[heroCenter, heroEdge],
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      height: 22,
                                      child: IgnorePointer(
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: <Color>[
                                                p.settingsCanvas
                                                    .withValues(alpha: 0.0),
                                                p.settingsCanvas,
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (heroPatternDocId != 0)
                                      TelegramProfileAvatarPatternOverlay(
                                        store: store,
                                        patternDocId: heroPatternDocId,
                                        patternColor: heroPatternColor != 0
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
                                        child: ProfileBackgroundEmojiLayer(
                                          store: store,
                                          emojiId: data.info!
                                              .profileBackgroundEmojiId,
                                          heroCenter: heroCenter,
                                          heroEdge: heroEdge,
                                        ),
                                      ),
                                    if (floatingUniqueGifts.isNotEmpty)
                                      TelegramOrbitingGiftsLayer(
                                        gifts: floatingUniqueGifts,
                                        store: store,
                                        avatarSize: 88,
                                        avatarTop: 52,
                                        centerColor: heroCenter,
                                        edgeColor: heroEdge,
                                        scrollProgress: collapseT,
                                        animate: animateGifts,
                                        surfaceKey: 'profile_orbit:$pid',
                                        onTapGift: (g) =>
                                            StarGiftDetailModal.show(
                                          context,
                                          store,
                                          g,
                                          peerId: pid,
                                          isOwner: data.isSelf,
                                        ),
                                      ),
                                    if (contentOpacity > 0.01)
                                      Opacity(
                                        opacity: contentOpacity,
                                        child: SingleChildScrollView(
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              16,
                                              52,
                                              16,
                                              16,
                                            ),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                ValueListenableBuilder<int>(
                                                  valueListenable:
                                                      store.avatarNotifier(pid),
                                                  builder: (context, _, __) {
                                                    final bytes =
                                                        store.avatarFor(
                                                      pid,
                                                      hasAvatar: data.hasAvatar,
                                                    );
                                                    return MouseRegion(
                                                      cursor: SystemMouseCursors
                                                          .click,
                                                      child: GestureDetector(
                                                        onTap: () =>
                                                            _openAvatarPreview(
                                                          data.title,
                                                          data.colorIndex,
                                                          data.initials,
                                                          bytes,
                                                          config.avatarCorners,
                                                          fontFamily,
                                                        ),
                                                        child: Container(
                                                          decoration:
                                                              BoxDecoration(
                                                            shape:
                                                                BoxShape.circle,
                                                            boxShadow: <BoxShadow>[
                                                              BoxShadow(
                                                                color: Colors
                                                                    .black
                                                                    .withValues(
                                                                  alpha: 0.28,
                                                                ),
                                                                blurRadius: 18,
                                                                offset:
                                                                    const Offset(
                                                                  0,
                                                                  6,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                          child: PeerAvatar(
                                                            size: 88,
                                                            colorIndex:
                                                                data.colorIndex,
                                                            initials:
                                                                data.initials,
                                                            imageBytes: bytes,
                                                            avatarCorners: 44,
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                                if (badgeGift !=
                                                    null) ...<Widget>[
                                                  const SizedBox(height: 8),
                                                  ProfilePinnedGiftBadge(
                                                    gift: badgeGift,
                                                    fontFamily: fontFamily,
                                                    onTap: () =>
                                                        StarGiftDetailModal
                                                            .show(
                                                      context,
                                                      store,
                                                      badgeGift,
                                                      peerId: pid,
                                                      isOwner: data.isSelf,
                                                    ),
                                                  ),
                                                ],
                                                const SizedBox(height: 10),
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: <Widget>[
                                                    Flexible(
                                                      child: Text.rich(
                                                        TextSpan(
                                                          children:
                                                              buildAppleEmojiSpans(
                                                            data.title,
                                                            style: TextStyle(
                                                              color:
                                                                  Colors.white,
                                                              fontSize: 21.0,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              height: 1.2,
                                                              fontFamily:
                                                                  fontFamily,
                                                              fontFamilyFallback:
                                                                  ExteraTypography
                                                                      .fallbackChain,
                                                            ),
                                                          ),
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        textAlign:
                                                            TextAlign.center,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 5),
                                                    PeerBadgesRow(
                                                      store: store,
                                                      peerId: pid,
                                                      size: 17.0,
                                                      isVerified:
                                                          data.isVerified,
                                                      isPremium: data.isPremium,
                                                      isScam: data.isScam,
                                                      isFake: data.isFake,
                                                      isChannel:
                                                          data.peerKind ==
                                                              'channel',
                                                      emojiStatusDocId:
                                                          data.emojiStatusDocId,
                                                      color: Colors.white,
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                if (isGroupOrChannel)
                                                  Text(
                                                    data.membersCount > 0
                                                        ? '${_formatCount(data.membersCount)} ${data.peerKind == 'channel' ? 'subscribers' : 'members'}'
                                                        : (data.subtitle
                                                                .isNotEmpty
                                                            ? data.subtitle
                                                            : (data.peerKind ==
                                                                    'channel'
                                                                ? 'Channel'
                                                                : 'Group')),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: Colors.white
                                                          .withValues(
                                                        alpha: 0.78,
                                                      ),
                                                      fontSize: 13.0,
                                                      fontFamily: fontFamily,
                                                      fontFamilyFallback:
                                                          ExteraTypography
                                                              .fallbackChain,
                                                    ),
                                                  )
                                                else
                                                  ValueListenableBuilder<
                                                      ({
                                                        bool isOnline,
                                                        String onlineText,
                                                      })>(
                                                    valueListenable: store
                                                        .onlineNotifier(pid),
                                                    builder: (context, _, __) {
                                                      final isOnline =
                                                          store.isPeerOnline(
                                                        pid,
                                                        fallback:
                                                            info?.isOnline ??
                                                                false,
                                                      );
                                                      final status =
                                                          store.onlineTextFor(
                                                        pid,
                                                        fallback: data.subtitle,
                                                      );
                                                      if (status.isEmpty &&
                                                          starLevel == 0) {
                                                        return const SizedBox
                                                            .shrink();
                                                      }
                                                      final onlineVisual =
                                                          isOnline ||
                                                              status ==
                                                                  'online';
                                                      return Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: <Widget>[
                                                          if (starLevel !=
                                                              0) ...<Widget>[
                                                            TelegramStarLevelBadge(
                                                              level: starLevel,
                                                              accentColor:
                                                                  p.accent,
                                                              fontFamily:
                                                                  fontFamily,
                                                            ),
                                                            const SizedBox(
                                                              width: 6,
                                                            ),
                                                          ],
                                                          if (status.isNotEmpty)
                                                            Flexible(
                                                              child: Text(
                                                                status,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style:
                                                                    TextStyle(
                                                                  color: onlineVisual
                                                                      ? Colors
                                                                          .white
                                                                      : Colors
                                                                          .white
                                                                          .withValues(
                                                                          alpha:
                                                                              0.80,
                                                                        ),
                                                                  fontSize:
                                                                      13.0,
                                                                  fontWeight:
                                                                      onlineVisual
                                                                          ? FontWeight
                                                                              .w500
                                                                          : FontWeight
                                                                              .w400,
                                                                  fontFamily:
                                                                      fontFamily,
                                                                  fontFamilyFallback:
                                                                      ExteraTypography
                                                                          .fallbackChain,
                                                                ),
                                                              ),
                                                            ),
                                                        ],
                                                      );
                                                    },
                                                  ),
                                                const SizedBox(height: 16),
                                                Row(
                                                  children: <Widget>[
                                                    for (var i = 0;
                                                        i < actions.length;
                                                        i++) ...<Widget>[
                                                      if (i > 0)
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                      Expanded(
                                                        child:
                                                            _ProfileActionPill(
                                                          palette: p,
                                                          transitionMode: config
                                                              .transitionMode,
                                                          icon: actions[i].icon,
                                                          label:
                                                              actions[i].label,
                                                          active:
                                                              actions[i].active,
                                                          overHero: true,
                                                          fontFamily:
                                                              fontFamily,
                                                          onTap:
                                                              actions[i].onTap,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                if (data.isSelf) ...<Widget>[
                                                  const SizedBox(height: 12),
                                                  ProfileBalancePill(
                                                    tonNano: store
                                                        .walletState
                                                        .balanceNano,
                                                    fontFamily: fontFamily,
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
                                    Positioned(
                                      top: 0,
                                      left: 0,
                                      right: 0,
                                      height: 58,
                                      child: ClipRect(
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: <Widget>[
                                            if (collapseT > 0.05 &&
                                                !showBarTitle &&
                                                useBlur)
                                              BackdropFilter(
                                                filter: ui.ImageFilter.blur(
                                                  sigmaX: 16 * collapseT,
                                                  sigmaY: 16 * collapseT,
                                                  tileMode: TileMode.clamp,
                                                ),
                                                child:
                                                    const SizedBox.expand(),
                                              ),
                                            DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: barBg,
                                                border: showBarTitle
                                                    ? Border(
                                                        bottom: BorderSide(
                                                          color: p.divider
                                                              .withValues(
                                                            alpha: 0.45,
                                                          ),
                                                          width: 0.8,
                                                        ),
                                                      )
                                                    : null,
                                              ),
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 14,
                                              ),
                                              child: Row(
                                                children: <Widget>[
                                                  if (showQrButton)
                                                    _TopBarIconButton(
                                                      icon: 'qr',
                                                      tooltip: 'QR Code',
                                                      iconColor: iconCol,
                                                      hoverColor: iconHover,
                                                      baseColor: iconBase,
                                                      size: 40,
                                                      onTap: () => _openQr(
                                                        data.title,
                                                        data.username,
                                                        data.colorIndex,
                                                        peerKind: data.peerKind,
                                                        bareId: bareId,
                                                      ),
                                                    ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: AnimatedOpacity(
                                                      opacity: showBarTitle
                                                          ? 1.0
                                                          : 0.0,
                                                      duration: const Duration(
                                                        milliseconds: 140,
                                                      ),
                                                      child: Text.rich(
                                                        TextSpan(
                                                          children:
                                                              buildAppleEmojiSpans(
                                                            data.title,
                                                            style: TextStyle(
                                                              color:
                                                                  p.textPrimary,
                                                              fontSize: 16.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              fontFamily:
                                                                  fontFamily,
                                                              fontFamilyFallback:
                                                                  ExteraTypography
                                                                      .fallbackChain,
                                                            ),
                                                          ),
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ),
                                                  _TopBarIconButton(
                                                    icon: 'more',
                                                    tooltip: 'More actions',
                                                    iconColor: iconCol,
                                                    hoverColor: iconHover,
                                                    baseColor: iconBase,
                                                    size: 40,
                                                    onTap: () => setState(
                                                      () => _moreMenuOpen =
                                                          !_moreMenuOpen,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  _TopBarIconButton(
                                                    icon: 'close',
                                                    tooltip: 'Close',
                                                    iconColor: iconCol,
                                                    hoverColor: iconHover,
                                                    baseColor: iconBase,
                                                    size: 40,
                                                    onTap: () =>
                                                        Navigator.of(context)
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
                        ),
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              const SizedBox(height: 6),
                              if (data.personalChannelId != 0)
                                PersonalChannelCard(
                                  store: store,
                                  palette: p,
                                  fontFamily: fontFamily,
                                  channelId: data.personalChannelId,
                                  title: data.personalChannelTitle.isNotEmpty
                                      ? data.personalChannelTitle
                                      : 'Personal Channel',
                                  subscribersCount:
                                      data.info?.personalChannelSubscribers ??
                                          0,
                                  preview:
                                      data.info?.personalChannelPreview ?? '',
                                  dateUnix:
                                      data.info?.personalChannelDate ?? 0,
                                  photoId:
                                      data.info?.personalChannelPhotoId ?? 0,
                                  colorIndex: data.colorIndex,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  radius: 20,
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    store.openChat(data.personalChannelId);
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
                              const SizedBox(height: 4),
                            ],
                          ),
                        ),
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: _ProfileTabBarHeaderDelegate(
                            height: 52,
                            backgroundColor: p.settingsCanvas,
                            dividerColor: p.divider.withValues(alpha: 0.45),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: p.settingsCard,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(18),
                                    bottom: Radius.circular(12),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  child: _SlidingProfileTabBar(
                                    tabs: tabs,
                                    activeTab: _activeTab,
                                    palette: p,
                                    fontFamily: fontFamily,
                                    store: store,
                                    giftThumbDocIds: giftTabThumbs,
                                    onSelectTab: _selectTab,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: p.settingsCard,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(20),
                                    child: AnimatedSwitcher(
                                      duration: ExteraMotion.duration(
                                        context,
                                        const Duration(milliseconds: 180),
                                      ),
                                      switchInCurve: Curves.easeOutCubic,
                                      switchOutCurve: Curves.easeIn,
                                      transitionBuilder: (child, animation) =>
                                          AnimatedBuilder(
                                        animation: animation,
                                        builder: (_, inner) => Opacity(
                                          opacity:
                                              animation.value.clamp(0.0, 1.0),
                                          child: inner,
                                        ),
                                        child: child,
                                      ),
                                      child: KeyedSubtree(
                                        key: ValueKey<_ProfileTab>(_activeTab),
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
                                        onTap: () => _togglePeerBlocked(pid),
                                      ),
                                    ],
                                  ),
                                ],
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
                      child: Container(
                        width: 224,
                        decoration: BoxDecoration(
                          color: p.settingsCard,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.28),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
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
                                    vertical: 11,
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
                                                ExteraTypography.fallbackChain,
                                          ),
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
                ],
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
  }) {
    switch (_activeTab) {
      case _ProfileTab.posts:
        return _EmptyTabState(
          icon: 'photo',
          title: 'No posts yet...',
          subtitle: 'Story posts published to your profile will appear here.',
          palette: p,
          fontFamily: fontFamily,
        );
      case _ProfileTab.archivedPosts:
        return _EmptyTabState(
          icon: 'archive',
          title: 'No archived posts yet.',
          subtitle: 'Archived profile story posts will appear here.',
          palette: p,
          fontFamily: fontFamily,
        );
      case _ProfileTab.members:
        final participants = store.chatParticipantsFor(peerId, 'recent');
        if (participants.isEmpty) {
          return _EmptyTabState(
            icon: 'group',
            title: 'No Members Loaded',
            subtitle: 'Group members will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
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
        );
      case _ProfileTab.media:
        final items = store.sharedMediaFor(peerId, 'photos');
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
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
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
                    _CollectionPill(
                      label: 'All (${baseList.length})',
                      selected: _selectedCollectionId == 0,
                      palette: p,
                      fontFamily: fontFamily,
                      onTap: () => setState(() => _selectedCollectionId = 0),
                    ),
                    for (final col in collections)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: _CollectionPill(
                          label: '${col.title} (${col.giftsCount})',
                          selected: _selectedCollectionId == col.collectionId,
                          palette: p,
                          fontFamily: fontFamily,
                          onTap: () => setState(
                            () => _selectedCollectionId = col.collectionId,
                          ),
                        ),
                      ),
                    if (isSelf)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: _CollectionPill(
                          label: 'Manage',
                          icon: 'folder',
                          selected: false,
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
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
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

String _formatGiftCompactCount(int count, bool disableRounding) {
  if (count <= 0) {
    return '0';
  }
  if (disableRounding || count < 1000) {
    return '$count';
  }
  if (count < 1000000) {
    final k = count / 1000.0;
    final formatted = k >= 100 ? '${k.round()}' : k.toStringAsFixed(1);
    return '${formatted.endsWith('.0') ? formatted.substring(0, formatted.length - 2) : formatted}K';
  }
  final m = count / 1000000.0;
  final formatted = m.toStringAsFixed(1);
  return '${formatted.endsWith('.0') ? formatted.substring(0, formatted.length - 2) : formatted}M';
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
    this.disableNumberRounding = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem gift;
  final bool animate;
  final String fontFamily;
  final String streamKey;
  final VoidCallback onTap;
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
    } else if (isResale) {
      ribbonLabel = 'resale';
      ribbonColors = const <Color>[Color(0xFF2ECC71), Color(0xFF1F9D55)];
    } else if (!gift.isUnique && gift.limitedCount > 0) {
      if (gift.limitedLeft == 0) {
        ribbonLabel = 'Sold Out';
        ribbonColors = const <Color>[Color(0xFFE53935), Color(0xFFC62828)];
      } else {
        ribbonLabel =
            '1 of ${_formatGiftCompactCount(gift.limitedCount, widget.disableNumberRounding)}';
        ribbonColors = <Color>[
          p.accent,
          Color.lerp(p.accent, Colors.black, 0.16) ?? p.accent,
        ];
      }
    } else {
      ribbonLabel = null;
      ribbonColors = const <Color>[];
    }

    final showSenderAvatar =
        !gift.isUnique && !gift.anonymous && gift.fromPeerId != 0;
    final showPinBadge = gift.pinned && !gift.hidden;
    final showHiddenBadge = gift.hidden;
    final showWornBadge = gift.worn && !showPinBadge && !showHiddenBadge;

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

    return MouseRegion(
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
                    Center(
                      child: TelegramGiftStickerThumb(
                        store: widget.store,
                        docId: gift.docId,
                        size: 76,
                        animate: widget.animate,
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
                            size: 20,
                            colorIndex: gift.fromPeerId % 7,
                            initials: gift.fromName.isNotEmpty
                                ? gift.fromName.characters.first.toUpperCase()
                                : '?',
                            store: widget.store,
                            peerId: gift.fromPeerId,
                            avatarCorners: 10,
                          ),
                        ),
                      ),
                    if (showPinBadge || showHiddenBadge || showWornBadge)
                      Positioned(
                        left: showSenderAvatar ? 28 : 5,
                        top: 5,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: showHiddenBadge
                                ? const Color(0xFFD9383A).withValues(alpha: 0.88)
                                : (showPinBadge
                                    ? (gift.backdropPattern != 0
                                        ? patternTint.withValues(alpha: 0.88)
                                        : Colors.black.withValues(alpha: 0.45))
                                    : p.accent.withValues(alpha: 0.90)),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: SolarIcon(
                            showHiddenBadge
                                ? 'eye_off'
                                : (showPinBadge ? 'pin' : 'filter_crown'),
                            size: 11,
                            color: Colors.white,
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

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final curve = ExteraSprings.snappy;
    final duration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 180),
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

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.94,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: duration,
          curve: curve,
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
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
      decoration: BoxDecoration(
        color: backgroundColor,
        border: overlapsContent
            ? Border(bottom: BorderSide(color: dividerColor, width: 0.7))
            : null,
      ),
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
  });

  final String icon;
  final String title;
  final String subtitle;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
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
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ChatMessage message;
  final bool isVideo;
  final String fontFamily;
  final VoidCallback onTap;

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
                            isVideo ? 'video' : 'photo',
                            size: 22,
                            color: p.iconSecondary,
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              if (isVideo)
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

class _CollectionPill extends StatelessWidget {
  const _CollectionPill({
    required this.label,
    required this.selected,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? p.accent
              : (p.isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              SolarIcon(
                icon!,
                size: 13,
                color: selected ? p.onAccent : p.accent,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? p.onAccent : p.textPrimary,
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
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
              widget.copied
                  ? _CopiedBadge(palette: p, fontFamily: widget.fontFamily)
                  : SolarIcon('copy', size: 15, color: p.iconSecondary),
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
      return m.rank.isNotEmpty ? m.rank : 'owner';
    }
    if (m.role == 'admin') {
      return m.rank.isNotEmpty ? m.rank : 'admin';
    }
    if (m.rank.isNotEmpty) {
      return m.rank;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.member;
    final displayName = m.name.trim().isNotEmpty ? m.name.trim() : 'User';
    final badge = _badgeLabel(m);
    final subtitle = m.username.isNotEmpty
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
                    Text(
                      subtitle,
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
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.accent,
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
  StarGiftItem? pinnedUnique;
  StarGiftItem? wornUnique;
  StarGiftItem? anyPinned;
  StarGiftItem? anyWorn;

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
    if (g.pinned && g.isUnique && pinnedUnique == null) pinnedUnique = g;
    if (g.worn && g.isUnique && wornUnique == null) wornUnique = g;
    if (g.pinned && g.title.isNotEmpty && anyPinned == null) anyPinned = g;
    if (g.worn && g.title.isNotEmpty && anyWorn == null) anyWorn = g;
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
    badgeGift: wornUnique ?? pinnedUnique ?? anyWorn ?? anyPinned,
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
          Offset(cx + r1 - 2, 68),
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
  });

  final StarGiftItem gift;
  final String? fontFamily;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final number = gift.num > 0 ? gift.num : gift.number;
    final label = number > 0 ? '${gift.title} #$number' : gift.title;
    final chip = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 190),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.30),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.14),
            width: 0.75,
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
    this.disableNumberRounding = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem gift;
  final bool animate;
  final String fontFamily;
  final String streamKey;
  final VoidCallback onTap;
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
    this.trailing,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String primaryUsername;
  final List<String> secondaryUsernames;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  State<ProfileUsernameRow> createState() => _ProfileUsernameRowState();
}

class _ProfileUsernameRowState extends State<ProfileUsernameRow> {
  bool _hovered = false;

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
                        TextSpan(
                          children: <InlineSpan>[
                            TextSpan(
                              text: 'also ',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.2,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            TextSpan(
                              text: widget.secondaryUsernames.join(', '),
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 12.2,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ),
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
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String summary;
  final bool? isOpen;

  @override
  State<ProfileBusinessHoursRow> createState() =>
      _ProfileBusinessHoursRowState();
}

class _ProfileBusinessHoursRowState extends State<ProfileBusinessHoursRow> {
  bool _expanded = false;
  bool _hovered = false;

  List<String> _scheduleLines() {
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
    final todaySummary = lines.isNotEmpty ? lines.first : widget.summary;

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
                          'Business Hours',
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
                    Flexible(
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
                      turns: _expanded ? 0.25 : 0.0,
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
              if (_expanded && lines.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.black.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (var i = 0; i < lines.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(height: 4),
                        Text(
                          lines[i],
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 12.2,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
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
  final int colorIndex;
  final VoidCallback onTap;
  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  State<PersonalChannelCard> createState() => _PersonalChannelCardState();
}

class _PersonalChannelCardState extends State<PersonalChannelCard> {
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
        ? '${widget.subscribersCount} ${widget.subscribersCount == 1 ? 'subscriber' : 'subscribers'}'
        : '';
    final dateLabel = formatChannelPostDate(widget.dateUnix);
    final previewText =
        widget.preview.trim().isNotEmpty ? widget.preview.trim() : 'Open channel';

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
                                if (widget.photoId != 0) ...<Widget>[
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: ValueListenableBuilder<int>(
                                      valueListenable: widget.store
                                          .docThumbByIdNotifier(widget.photoId),
                                      builder: (context, _, __) {
                                        widget.store.ensureDocThumbById(
                                          widget.photoId,
                                        );
                                        final bytes = widget.store
                                            .docThumbById(widget.photoId);
                                        if (bytes == null) {
                                          return Container(
                                            width: 16,
                                            height: 16,
                                            color: p.accentSoft,
                                            alignment: Alignment.center,
                                            child: SolarIcon(
                                              'photo',
                                              size: 10,
                                              color: p.accent,
                                            ),
                                          );
                                        }
                                        return Image.memory(
                                          bytes,
                                          width: 16,
                                          height: 16,
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: buildAppleEmojiSpans(
                                        previewText,
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 12.8,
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
