import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../bridge/native_bridge.dart';
import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../extera_m3_controls.dart';
import '../glass_surface.dart';
import '../qr_code_modal.dart';
import '../solar_icon.dart';
import 'account_page.dart';
import 'advanced_battery_pages.dart';
import 'ayu_prefs_page.dart';
import 'business_security_extra_pages.dart';
import 'chat_settings_page.dart';
import 'devices_page.dart';
import 'extera_prefs_pages.dart';
import 'folders_page.dart';
import 'language_page.dart';
import 'notifications_page.dart';
import 'premium_stars_pages.dart';
import 'privacy_hub_page.dart';
import 'privacy_rules_page.dart';
import 'proxy_page.dart';
import 'security_passcode_pages.dart';
import 'settings_root_page.dart';
import 'settings_routes.dart';
import 'speakers_camera_page.dart';
import 'stickers_manager_page.dart';
import 'storage_page.dart';

class _SettingsSearchEntry {
  const _SettingsSearchEntry({
    required this.pageId,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.keywords,
  });

  final SettingsPageId pageId;
  final String title;
  final String subtitle;
  final String icon;
  final Color color;
  final List<String> keywords;
}

const List<_SettingsSearchEntry> _kSettingsSearchIndex = <_SettingsSearchEntry>[
  _SettingsSearchEntry(
    pageId: SettingsPageId.myAccount,
    title: 'Account',
    subtitle: 'Profile photo, name, bio, username, phone, peer ID',
    icon: 'settings_account',
    color: Color(0xFF2EA6FF),
    keywords: <String>[
      'account',
      'profile',
      'name',
      'bio',
      'username',
      'phone',
      'avatar',
      'photo',
      'peer id',
      'logout',
      'log out',
      'sign out',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.chat,
    title: 'Chat Settings',
    subtitle: 'Themes, monet palette, wallpaper, bubble corners, fonts',
    icon: 'settings_chat',
    color: Color(0xFFF5A623),
    keywords: <String>[
      'chat',
      'theme',
      'dark',
      'night',
      'amoled',
      'day',
      'monet',
      'accent',
      'wallpaper',
      'background',
      'pattern',
      'bubble',
      'font',
      'text size',
      'send',
      'enter',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.privacy,
    title: 'Privacy and Security',
    subtitle: 'Blocked users, active sessions, auto-delete, phone visibility',
    icon: 'settings_privacy',
    color: Color(0xFF34C759),
    keywords: <String>[
      'privacy',
      'security',
      'blocked',
      'sessions',
      'devices',
      'auto-delete',
      'ttl',
      'hide phone',
      'passcode',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.twoStepVerification,
    title: 'Two-Step Verification',
    subtitle: 'Cloud password, hint, and recovery email protection',
    icon: 'two_step',
    color: Color(0xFF2EA6FF),
    keywords: <String>[
      '2fa',
      'two-step',
      'cloud password',
      'password',
      'recovery',
      'security',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.passcodeLock,
    title: 'Passcode Lock',
    subtitle: 'Local passcode to lock exteraGram on this device',
    icon: 'privacy',
    color: Color(0xFF34C759),
    keywords: <String>[
      'passcode',
      'lock',
      'local password',
      'pin',
      'security',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.stickersManager,
    title: 'Stickers and Emoji',
    subtitle: 'Manage installed, archived, and trending sticker packs',
    icon: 'sticker',
    color: Color(0xFFF5A623),
    keywords: <String>[
      'stickers',
      'emoji',
      'custom emoji',
      'packs',
      'archived',
      'trending',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.notifications,
    title: 'Notifications and Sounds',
    subtitle: 'Private chats, groups, channels, desktop alerts, sounds',
    icon: 'settings_sounds',
    color: Color(0xFFFF4D4F),
    keywords: <String>[
      'notifications',
      'sounds',
      'alerts',
      'mute',
      'unmute',
      'exceptions',
      'badges',
      'desktop',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.localStorage,
    title: 'Data and Storage',
    subtitle: 'Local cache, media storage, AyuGram deleted media quota',
    icon: 'settings_data',
    color: Color(0xFF3B82F6),
    keywords: <String>[
      'data',
      'storage',
      'cache',
      'clear cache',
      'disk',
      'media',
      'downloads',
      'quota',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.manageFolders,
    title: 'Chat Folders',
    subtitle: 'Create, edit, and organize chat folders and filters',
    icon: 'settings_folders',
    color: Color(0xFF29B6F6),
    keywords: <String>[
      'folders',
      'filters',
      'tabs',
      'archive',
      'chats',
      'organize',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.sessions,
    title: 'Devices',
    subtitle: 'Active Telegram sessions and remote termination',
    icon: 'settings_devices',
    color: Color(0xFF22B8CF),
    keywords: <String>[
      'devices',
      'sessions',
      'active sessions',
      'terminate',
      'logged in',
      'security',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.battery,
    title: 'Power Saving',
    subtitle: 'Animations, stickers autoplay, visual effects',
    icon: 'settings_power',
    color: Color(0xFFFF9500),
    keywords: <String>[
      'power',
      'battery',
      'saving',
      'animations',
      'autoplay',
      'performance',
      'effects',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.language,
    title: 'Language',
    subtitle: 'Interface language and message translation settings',
    icon: 'settings_language',
    color: Color(0xFF9C5BFF),
    keywords: <String>[
      'language',
      'locale',
      'translate',
      'translation',
      'english',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.advanced,
    title: 'Advanced',
    subtitle: 'Connection type, storage, downloads, system behavior',
    icon: 'settings_advanced',
    color: Color(0xFF6B7B8C),
    keywords: <String>[
      'advanced',
      'system',
      'proxy',
      'connection',
      'storage',
      'shortcuts',
      'tray',
      'updates',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.speakersAndCamera,
    title: 'Speakers and Camera',
    subtitle: 'Audio output, microphone, and webcam devices for calls',
    icon: 'mic',
    color: Color(0xFF22B8CF),
    keywords: <String>[
      'speakers',
      'camera',
      'microphone',
      'mic',
      'audio',
      'output',
      'input',
      'calls',
      'voice',
      'video',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.experimental,
    title: 'Experimental Settings',
    subtitle: 'Internal tdesktop feature flags and debug toggles',
    icon: 'settings_features',
    color: Color(0xFF9C5BFF),
    keywords: <String>[
      'experimental',
      'flags',
      'debug',
      'beta',
      'labs',
      'shortcuts',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.proxy,
    title: 'Connection Type',
    subtitle: 'SOCKS5, HTTP, and MTProto proxy configuration',
    icon: 'link',
    color: Color(0xFF3B82F6),
    keywords: <String>[
      'connection',
      'proxy',
      'socks5',
      'mtproto',
      'http',
      'network',
      'vpn',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.blockedUsers,
    title: 'Blocked Users',
    subtitle: 'Manage blocked contacts, bots, and channels',
    icon: 'block',
    color: Color(0xFFE5484D),
    keywords: <String>[
      'blocked',
      'block',
      'blacklist',
      'unblock',
      'privacy',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.autoDeleteTtl,
    title: 'Auto-Delete Messages',
    subtitle: 'Global message timer and account self-destruct TTL',
    icon: 'autodelete',
    color: Color(0xFF2EA6FF),
    keywords: <String>[
      'auto-delete',
      'autodelete',
      'ttl',
      'timer',
      'self-destruct',
      'ephemeral',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.exteraMenu,
    title: 'exteraGram Preferences',
    subtitle: 'General, Appearance, Chats, and Other customization',
    icon: 'extera_filled',
    color: Color(0xFFE5484D),
    keywords: <String>[
      'exteragram',
      'extera',
      'preferences',
      'customization',
      'blur',
      'glass',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.exteraGeneral,
    title: 'General',
    subtitle: 'exteraGram • Hide phone, IDs, time format, drawer items',
    icon: 'settings',
    color: Color(0xFF2B95F6),
    keywords: <String>[
      'general',
      'hide phone',
      'phone',
      'id',
      'bot api',
      'seconds',
      'number rounding',
      'drawer',
      'shortcuts',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.exteraAppearance,
    title: 'Appearance',
    subtitle: 'exteraGram • Blur, liquid glass, icons, avatar corners, fonts',
    icon: 'palette',
    color: Color(0xFFA864F5),
    keywords: <String>[
      'appearance',
      'blur',
      'liquid glass',
      'frosted',
      'glass',
      'theme',
      'monet',
      'font',
      'avatar',
      'corners',
      'icons',
      'solar',
      'md3',
      'slider',
      'dividers',
      'tabs',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.exteraChats,
    title: 'Chats',
    subtitle: 'exteraGram • Bubbles, double tap, stickers, composer, menus',
    icon: 'chat_bubble',
    color: Color(0xFFF5A623),
    keywords: <String>[
      'chats',
      'bubble',
      'tail',
      'wide chat',
      'sticker',
      'double tap',
      'reply',
      'composer',
      'menu',
      'edited',
      'wallpaper',
      'currency',
      'converter',
      'calculator',
      'rates',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.exteraOther,
    title: 'Other',
    subtitle: 'exteraGram • Transitions, window chrome, reset UI defaults',
    icon: 'info',
    color: Color(0xFF6B7785),
    keywords: <String>[
      'other',
      'spring',
      'transitions',
      'window buttons',
      'reset',
      'defaults',
      'shortcuts',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.ayuPreferences,
    title: 'AyuGram Preferences',
    subtitle: 'Ghost mode, anti-delete, edit history, regex filters, streamer',
    icon: 'ghost',
    color: Color(0xFF7C5CFF),
    keywords: <String>[
      'ayugram',
      'ayu',
      'ghost',
      'anti-delete',
      'antidelete',
      'deleted',
      'edit history',
      'typing',
      'online',
      'read',
      'regex',
      'filters',
      'streamer',
      'cache',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.premium,
    title: 'Telegram Premium',
    subtitle: 'Subscription status, doubled limits, perks, and plans',
    icon: 'settings_premium',
    color: Color(0xFF8B5CF6),
    keywords: <String>[
      'premium',
      'telegram premium',
      'subscription',
      'perks',
      'limits',
      'plans',
      'boost',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.stars,
    title: 'Telegram Stars',
    subtitle: 'Stars balance, transactions, credits, and star gifts',
    icon: 'settings_stars',
    color: Color(0xFFF59E0B),
    keywords: <String>[
      'stars',
      'telegram stars',
      'credits',
      'gifts',
      'star gifts',
      'balance',
      'transactions',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.websites,
    title: 'Connected Websites',
    subtitle: 'Manage websites authorized with Telegram Login',
    icon: 'link',
    color: Color(0xFF34C759),
    keywords: <String>[
      'websites',
      'connected websites',
      'oauth',
      'telegram login',
      'bots',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.passkeys,
    title: 'Passkeys',
    subtitle: 'Manage hardware and platform passkeys',
    icon: 'two_step',
    color: Color(0xFF34C759),
    keywords: <String>[
      'passkeys',
      'webauthn',
      'fido',
      'security',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.business,
    title: 'Telegram Business',
    subtitle: 'Work hours, location, greeting, away, quick replies, chatbots',
    icon: 'settings_business',
    color: Color(0xFF3B82F6),
    keywords: <String>[
      'business',
      'telegram business',
      'work hours',
      'location',
      'greeting',
      'away',
      'quick replies',
      'chatbots',
      'chat links',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.hotkeys,
    title: 'Keyboard Shortcuts',
    subtitle: 'View and customize global and chat hotkeys',
    icon: 'code',
    color: Color(0xFF5C7CFA),
    keywords: <String>[
      'hotkeys',
      'shortcuts',
      'keyboard',
      'keybindings',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.spellcheckDictionaries,
    title: 'Spellcheck Dictionaries',
    subtitle: 'Download and toggle spellcheck languages',
    icon: 'translate',
    color: Color(0xFF20C997),
    keywords: <String>[
      'spellcheck',
      'dictionaries',
      'spelling',
      'languages',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.themeEditor,
    title: 'Theme Editor',
    subtitle: 'Edit custom palette tokens and import/export .attheme',
    icon: 'palette',
    color: Color(0xFFE5484D),
    keywords: <String>[
      'theme editor',
      'attheme',
      'tdesktop-theme',
      'custom theme',
      'colors',
    ],
  ),
  _SettingsSearchEntry(
    pageId: SettingsPageId.localHiddenChats,
    title: 'Local Hidden & Renamed Chats',
    subtitle: 'Restore hidden chats and clear local title overrides',
    icon: 'eye_off',
    color: Color(0xFF7C5CFF),
    keywords: <String>[
      'hidden chats',
      'renamed chats',
      'peer overrides',
      'ayugram',
    ],
  ),
];

class ExteraSettingsShell extends StatefulWidget {
  const ExteraSettingsShell({
    super.key,
    required this.store,
    required this.initialPage,
    this.initialPrivacyRuleKey,
  });

  final ChatStore store;
  final SettingsPageId initialPage;
  final String? initialPrivacyRuleKey;

  @override
  State<ExteraSettingsShell> createState() => _ExteraSettingsShellState();
}

class _ExteraSettingsShellState extends State<ExteraSettingsShell>
    with SingleTickerProviderStateMixin {
  static int _avatarPickSeq = 900000;

  late final List<SettingsPageId> _stack;
  late final AnimationController _navController;
  final ScrollController _rootScrollCtrl = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  StreamSubscription<BridgeJsonEvent>? _avatarPickSub;

  SettingsPageId? _outgoingPage;
  String _outgoingPrivacyRuleKey = 'phone_number';
  bool _outgoingSearchActive = false;
  String _outgoingSearchQuery = '';
  double _outgoingScrollOffset = 0.0;
  bool _navForward = true;
  bool _searchActive = false;
  double _currentScrollOffset = 0.0;
  String _activePrivacyRuleKey = 'phone_number';
  final Map<SettingsPageId, GlobalKey> _pageKeys = <SettingsPageId, GlobalKey>{};
  VoidCallback? _previousBackHandler;

  SettingsPageId get _currentPage => _stack.last;

  GlobalKey _pageKeyFor(SettingsPageId page) =>
      _pageKeys.putIfAbsent(page, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _navController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() {
            _outgoingPage = null;
          });
        }
      });
    if (widget.initialPrivacyRuleKey != null &&
        widget.initialPrivacyRuleKey!.isNotEmpty) {
      _activePrivacyRuleKey = widget.initialPrivacyRuleKey!;
    }
    _stack = widget.initialPage == SettingsPageId.root
        ? <SettingsPageId>[SettingsPageId.root]
        : <SettingsPageId>[SettingsPageId.root, widget.initialPage];
    _rootScrollCtrl.addListener(_onRootScroll);
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    _previousBackHandler = widget.store.activeModalBackHandler;
    widget.store.activeModalBackHandler = _handleModalBack;

    // Populate live root badges (Devices count, active Language, Premium/Stars, Wallet) gently.
    widget.store.loadPrivacy();
    widget.store.loadLanguages();
    widget.store.loadPremiumStars();
    widget.store.loadWalletState();
    if (widget.initialPage != SettingsPageId.root) {
      _triggerPageLoad(widget.initialPage);
    }
  }

  @override
  void dispose() {
    _navController.dispose();
    _avatarPickSub?.cancel();
    _avatarPickSub = null;
    if (widget.store.activeModalBackHandler == _handleModalBack) {
      widget.store.activeModalBackHandler = _previousBackHandler;
    }
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _rootScrollCtrl.removeListener(_onRootScroll);
    _rootScrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onRootScroll() {
    if (!_rootScrollCtrl.hasClients) {
      return;
    }
    if (_currentPage == SettingsPageId.root && !_searchActive) {
      _updateScrollOffset(_rootScrollCtrl.offset);
    }
  }

  void _updateScrollOffset(double nextOffset) {
    final clamped = math.max(0.0, nextOffset);
    if ((clamped - _currentScrollOffset).abs() < 1.5) {
      return;
    }
    setState(() => _currentScrollOffset = clamped);
  }

  static bool _isHeroPage(SettingsPageId page) {
    return page == SettingsPageId.root ||
        page == SettingsPageId.exteraMenu ||
        page == SettingsPageId.ayuPreferences ||
        page == SettingsPageId.business ||
        page == SettingsPageId.premium ||
        page == SettingsPageId.stars;
  }

  double _headerTitleOpacity(
    SettingsPageId page, {
    double? scrollOffsetOverride,
    bool? searchActiveOverride,
  }) {
    if (!_isHeroPage(page)) {
      return 1.0;
    }
    if (page == SettingsPageId.root &&
        (searchActiveOverride ?? _searchActive)) {
      return 1.0;
    }
    final offset = scrollOffsetOverride ?? _currentScrollOffset;
    if (page == SettingsPageId.premium ||
        page == SettingsPageId.stars ||
        page == SettingsPageId.business) {
      return ((offset - 100.0) / 36.0).clamp(0.0, 1.0);
    }
    if (page == SettingsPageId.exteraMenu) {
      return ((offset - 40.0) / 32.0).clamp(0.0, 1.0);
    }
    return ((offset - 72.0) / 36.0).clamp(0.0, 1.0);
  }

  void _triggerPageLoad(SettingsPageId page) {
    switch (page) {
      case SettingsPageId.ayuPreferences:
        widget.store.requestAyuStats();
        widget.store.ayuDbAction(
          const <String, dynamic>{'action': 'list_peer_overrides'},
        );
        break;
      case SettingsPageId.localHiddenChats:
        widget.store.ayuDbAction(
          const <String, dynamic>{'action': 'list_peer_overrides'},
        );
        break;
      case SettingsPageId.manageFolders:
        widget.store.loadFoldersDetail();
        break;
      case SettingsPageId.privacy:
      case SettingsPageId.sessions:
      case SettingsPageId.blockedUsers:
      case SettingsPageId.autoDeleteTtl:
        widget.store.loadPrivacy();
        if (page == SettingsPageId.privacy) {
          widget.store.loadPrivacyRules();
          widget.store.loadCloudPassword();
          widget.store.loadPasscodeState();
          widget.store.loadWebsites();
          widget.store.passkeysAction(const <String, dynamic>{'action': 'load'});
          widget.store.sensitiveContentAction(0);
          widget.store.globalPrivacyAction(
            const <String, dynamic>{'action': 'load'},
          );
        }
        break;
      case SettingsPageId.websites:
        widget.store.loadWebsites();
        break;
      case SettingsPageId.passkeys:
        widget.store.passkeysAction(const <String, dynamic>{'action': 'load'});
        break;
      case SettingsPageId.business:
        widget.store.businessAction(const <String, dynamic>{'action': 'load'});
        break;
      case SettingsPageId.hotkeys:
        widget.store.hotkeysAction(const <String, dynamic>{'action': 'load'});
        break;
      case SettingsPageId.spellcheckDictionaries:
        widget.store.spellcheckAction(const <String, dynamic>{'action': 'load'});
        break;
      case SettingsPageId.privacyRuleEditor:
        widget.store.loadPrivacyRules();
        widget.store.loadContacts();
        break;
      case SettingsPageId.twoStepVerification:
        widget.store.loadCloudPassword();
        break;
      case SettingsPageId.passcodeLock:
        widget.store.loadPasscodeState();
        break;
      case SettingsPageId.stickersManager:
        widget.store.loadStickerManager();
        break;
      case SettingsPageId.speakersAndCamera:
        widget.store.loadMediaDevices();
        break;
      case SettingsPageId.notifications:
        widget.store.loadNotifications();
        break;
      case SettingsPageId.proxy:
        widget.store.loadProxies();
        break;
      case SettingsPageId.localStorage:
        widget.store.loadStorage();
        widget.store.storageAction(const <String, dynamic>{'action': 'load'});
        widget.store.requestAyuStats();
        break;
      case SettingsPageId.language:
        widget.store.loadLanguages();
        break;
      case SettingsPageId.experimental:
        widget.store.loadExperimental();
        break;
      case SettingsPageId.premium:
        widget.store.loadPremiumStars();
        break;
      case SettingsPageId.stars:
        widget.store.loadPremiumStars();
        widget.store.loadStarGifts();
        break;
      case SettingsPageId.root:
      case SettingsPageId.myAccount:
      case SettingsPageId.chat:
      case SettingsPageId.advanced:
      case SettingsPageId.battery:
      case SettingsPageId.exteraMenu:
      case SettingsPageId.exteraGeneral:
      case SettingsPageId.exteraAppearance:
      case SettingsPageId.exteraChats:
      case SettingsPageId.exteraOther:
      case SettingsPageId.themeEditor:
        break;
    }
  }

  void _handleModalBack() {
    if (!mounted) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) {
      return;
    }
    if (_searchActive) {
      _closeSearch();
    } else if (_stack.length > 1) {
      _popPage();
    } else {
      Navigator.of(context).pop();
    }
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
    if (_searchActive) {
      _closeSearch();
    } else if (_stack.length > 1) {
      _popPage();
    } else {
      Navigator.of(context).pop();
    }
    return true;
  }

  void _openPrivacyRule(String ruleKey) {
    setState(() {
      _activePrivacyRuleKey = ruleKey;
    });
    _pushPage(SettingsPageId.privacyRuleEditor);
  }

  void _startPageTransition({
    required SettingsPageId fromPage,
    required bool forward,
    required bool fromSearchActive,
    required String fromSearchQuery,
    required String fromPrivacyRuleKey,
    required double fromScrollOffset,
  }) {
    final duration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 240),
    );
    final isReversingPair = _navController.isAnimating &&
        _outgoingPage == _currentPage &&
        _navForward != forward;
    final startValue = isReversingPair
        ? (1.0 - _navController.value).clamp(0.0, 1.0)
        : 0.0;
    _navForward = forward;
    if (duration == Duration.zero || fromPage == _currentPage) {
      _outgoingPage = null;
      _outgoingScrollOffset = 0.0;
      _navController.value = 1.0;
      return;
    }
    _navController.duration = duration;
    _outgoingPage = fromPage;
    _outgoingSearchActive = fromSearchActive;
    _outgoingSearchQuery = fromSearchQuery;
    _outgoingPrivacyRuleKey = fromPrivacyRuleKey;
    _outgoingScrollOffset = fromScrollOffset;
    _navController.forward(from: startValue);
  }

  void _pushPage(SettingsPageId next) {
    if (_currentPage == next) {
      if (_searchActive) {
        _closeSearch();
      }
      return;
    }
    final fromPage = _currentPage;
    final fromSearch = _searchActive;
    final fromQuery = _searchCtrl.text;
    final fromRuleKey = _activePrivacyRuleKey;
    final fromScroll = _currentScrollOffset;
    setState(() {
      _searchActive = false;
      _searchCtrl.clear();
      _currentScrollOffset = 0.0;
      _stack.add(next);
      _startPageTransition(
        fromPage: fromPage,
        forward: true,
        fromSearchActive: fromSearch,
        fromSearchQuery: fromQuery,
        fromPrivacyRuleKey: fromRuleKey,
        fromScrollOffset: fromScroll,
      );
    });
    _triggerPageLoad(next);
  }

  void _popPage() {
    if (_stack.length <= 1) {
      return;
    }
    final fromPage = _currentPage;
    final fromRuleKey = _activePrivacyRuleKey;
    final fromScroll = _currentScrollOffset;
    setState(() {
      _stack.removeLast();
      _currentScrollOffset =
          _currentPage == SettingsPageId.root && _rootScrollCtrl.hasClients
              ? _rootScrollCtrl.offset
              : 0.0;
      _startPageTransition(
        fromPage: fromPage,
        forward: false,
        fromSearchActive: false,
        fromSearchQuery: '',
        fromPrivacyRuleKey: fromRuleKey,
        fromScrollOffset: fromScroll,
      );
    });
  }

  void _openSearch() {
    setState(() {
      _searchActive = true;
      _currentScrollOffset = 0.0;
    });
  }

  void _closeSearch() {
    setState(() {
      _searchActive = false;
      _searchCtrl.clear();
      _currentScrollOffset =
          _rootScrollCtrl.hasClients ? _rootScrollCtrl.offset : 0.0;
    });
  }

  void _closeModal() {
    if (mounted) {
      Navigator.of(context).pop();
    }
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

  Future<void> _confirmLogout(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      title: 'Log Out',
      message:
          'Log out of this Telegram account on this device? You can sign back in at any time.',
      confirmLabel: 'Log Out',
      cancelLabel: 'Cancel',
      destructive: true,
      fontFamily: fontFamily,
    );
    if (!mounted || !confirmed) {
      return;
    }
    widget.store.logout();
    Navigator.of(context).pop();
  }

  Future<void> _openRootMoreMenu(
    BuildContext btnContext,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) async {
    final box = btnContext.findRenderObject() as RenderBox?;
    if (box == null) {
      return;
    }
    final anchor = box.localToGlobal(Offset(box.size.width, box.size.height));
    final choice = await showExteraGlassMenu<String>(
      context: context,
      anchorGlobal: anchor,
      palette: p,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: fontFamily,
      width: 196,
      options: const <({String value, String label, bool selected, String? icon})>[
        (
          value: 'edit_account',
          label: 'Edit Account',
          selected: false,
          icon: 'profile',
        ),
        (
          value: 'logout',
          label: 'Log Out',
          selected: false,
          icon: 'logout',
        ),
      ],
    );
    if (!mounted || choice == null) {
      return;
    }
    if (choice == 'edit_account') {
      _pushPage(SettingsPageId.myAccount);
    } else if (choice == 'logout') {
      await _confirmLogout(p, config, fontFamily);
    }
  }

  List<_SettingsSearchEntry> _filterSearchEntries(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) {
      return _kSettingsSearchIndex;
    }
    final tokens = normalized
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList(growable: false);

    final scored = <({int score, _SettingsSearchEntry entry})>[];
    for (final entry in _kSettingsSearchIndex) {
      final titleLower = entry.title.toLowerCase();
      final subLower = entry.subtitle.toLowerCase();
      final kwJoined = entry.keywords.join(' ');
      final haystack = '$titleLower $subLower $kwJoined';

      var matchedAll = true;
      var score = 0;
      for (final token in tokens) {
        if (!haystack.contains(token)) {
          matchedAll = false;
          break;
        }
        if (titleLower.startsWith(token)) {
          score += 6;
        } else if (titleLower.contains(token)) {
          score += 4;
        } else if (entry.keywords.any((k) => k.startsWith(token))) {
          score += 3;
        } else {
          score += 1;
        }
      }
      if (matchedAll) {
        scored.add((score: score, entry: entry));
      }
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.map((e) => e.entry).toList(growable: false);
  }

  Widget _buildSearchResults(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily, {
    String? queryOverride,
  }) {
    final queryText = queryOverride ?? _searchCtrl.text;
    final hits = _filterSearchEntries(queryText);
    if (hits.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.only(top: 56, left: 28, right: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('search', size: 34, color: p.iconSecondary),
              const SizedBox(height: 12),
              Text(
                'No matching settings',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 15.0,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Try another keyword such as ghost, blur, proxy, or cache.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final queryActive = queryText.trim().isNotEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 20),
      children: <Widget>[
        ExteraSectionHeader(
          title: queryActive ? 'Search Results (${hits.length})' : 'All Settings',
          palette: p,
          fontFamily: fontFamily,
          padding: const EdgeInsets.fromLTRB(28, 8, 24, 6),
        ),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          dividerIndent: 58,
          children: hits
              .map(
                (hit) => ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  leading: ExteraIconBadge(
                    icon: hit.icon,
                    color: hit.color,
                    palette: p,
                    style: config.settingsIconStyle,
                  ),
                  title: hit.title,
                  subtitle: hit.subtitle,
                  onTap: () => _pushPage(hit.pageId),
                ),
              )
              .toList(growable: false),
        ),
      ],
    );
  }

  Widget _buildOpaquePage(
    ChatStore store,
    ExteraConfig config,
    ExteraPalette p,
    String fontFamily,
    SettingsPageId page, {
    required bool isActive,
    required double scrollOffset,
    bool? searchActiveOverride,
    String? searchQueryOverride,
    String? privacyRuleKeyOverride,
  }) {
    final effectiveSearchActive = searchActiveOverride ?? _searchActive;
    final effectiveRuleKey = privacyRuleKeyOverride ?? _activePrivacyRuleKey;
    Widget content = _buildPage(
      store,
      config,
      p,
      fontFamily,
      page,
      searchActiveOverride: searchActiveOverride,
      searchQueryOverride: searchQueryOverride,
      privacyRuleKeyOverride: privacyRuleKeyOverride,
    );
    if (isActive) {
      content = NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis == Axis.vertical &&
              notification.depth == 0) {
            _updateScrollOffset(notification.metrics.pixels);
          }
          return false;
        },
        child: content,
      );
    }
    final header = page == SettingsPageId.root
        ? _buildRootHeader(
            p,
            config,
            fontFamily,
            scrollOffset: scrollOffset,
            searchActiveOverride: effectiveSearchActive,
          )
        : ExteraGlassHeader(
            palette: p,
            config: config,
            title: page == SettingsPageId.privacyRuleEditor
                ? privacyRuleTitle(effectiveRuleKey)
                : settingsPageTitle(page),
            fontFamily: fontFamily,
            onBack: _popPage,
            onClose: _closeModal,
            titleOpacity: _headerTitleOpacity(
              page,
              scrollOffsetOverride: scrollOffset,
              searchActiveOverride: effectiveSearchActive,
            ),
            scrollOffset: scrollOffset,
            isHeroPage: _isHeroPage(page),
          );
    return KeyedSubtree(
      key: _pageKeyFor(page),
      child: ClipRect(
        child: ColoredBox(
          color: p.settingsCanvas.withValues(alpha: 1.0),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              content,
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: header,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPage(
    ChatStore store,
    ExteraConfig config,
    ExteraPalette p,
    String fontFamily,
    SettingsPageId page, {
    bool? searchActiveOverride,
    String? searchQueryOverride,
    String? privacyRuleKeyOverride,
  }) {
    switch (page) {
      case SettingsPageId.root:
        if (searchActiveOverride ?? _searchActive) {
          return _buildSearchResults(
            p,
            config,
            fontFamily,
            queryOverride: searchQueryOverride,
          );
        }
        return SettingsRootPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
          onPickPhoto: _pickProfilePhoto,
          scrollController: _rootScrollCtrl,
        );
      case SettingsPageId.myAccount:
        return AccountPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onPickPhoto: _pickProfilePhoto,
          onLoggedOut: _closeModal,
        );
      case SettingsPageId.notifications:
        return NotificationsPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.privacy:
        return PrivacyPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
          onOpenPrivacyRule: _openPrivacyRule,
        );
      case SettingsPageId.privacyRuleEditor:
        return PrivacyRuleEditorPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          ruleKey: privacyRuleKeyOverride ?? _activePrivacyRuleKey,
          onBack: _popPage,
        );
      case SettingsPageId.twoStepVerification:
        return TwoStepVerificationPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.passcodeLock:
        return PasscodeLockPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.stickersManager:
        return StickersManagerPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.sessions:
        return DevicesPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.blockedUsers:
        return BlockedUsersPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.autoDeleteTtl:
        return AutoDeleteTtlPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.chat:
        return ChatSettingsPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
        );
      case SettingsPageId.manageFolders:
        return FoldersPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.advanced:
        return AdvancedPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
          onExportData: () => showFullAccountExportModal(context, store),
        );
      case SettingsPageId.speakersAndCamera:
        return SpeakersAndCameraPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.proxy:
        return ProxyPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.localStorage:
        return StoragePage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.battery:
        return BatteryPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.experimental:
        return ExperimentalPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.language:
        return LanguagePage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
        );
      case SettingsPageId.exteraMenu:
        return ExteraMenuPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
        );
      case SettingsPageId.exteraGeneral:
        return ExteraGeneralPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
        );
      case SettingsPageId.exteraAppearance:
        return ExteraAppearancePage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
        );
      case SettingsPageId.exteraChats:
        return ExteraChatsPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
        );
      case SettingsPageId.exteraOther:
        return ExteraOtherPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
        );
      case SettingsPageId.ayuPreferences:
        return AyuPreferencesPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          onNavigate: _pushPage,
        );
      case SettingsPageId.premium:
        return TelegramPremiumPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.stars:
        return TelegramStarsPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.websites:
        return WebsitesPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.passkeys:
        return PasskeysPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.business:
        return BusinessSettingsPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.hotkeys:
        return HotkeysSettingsPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.spellcheckDictionaries:
        return SpellcheckDictionariesPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.themeEditor:
        return ThemeEditorPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
      case SettingsPageId.localHiddenChats:
        return LocalHiddenChatsPage(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        );
    }
  }

  Widget _buildRootHeader(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily, {
    double? scrollOffset,
    bool? searchActiveOverride,
  }) {
    final effectiveOffset = scrollOffset ?? _currentScrollOffset;
    final effectiveSearch = searchActiveOverride ?? _searchActive;
    final isSolid = config.headerBlurStyle == HeaderBlurStyle.solid;
    final useBlur = !isSolid && effectiveOffset > 4.0;
    final titleOpacity = _headerTitleOpacity(
      SettingsPageId.root,
      scrollOffsetOverride: effectiveOffset,
      searchActiveOverride: effectiveSearch,
    );
    return SizedBox(
      height: 72,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (useBlur)
                  Positioned.fill(
                    child: ClipRect(
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(
                          sigmaX: 16.0,
                          sigmaY: 16.0,
                          tileMode: TileMode.clamp,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const <double>[0.0, 0.66, 0.86, 1.0],
                      colors: isSolid
                          ? <Color>[
                              p.settingsCanvas,
                              p.settingsCanvas,
                              p.settingsCanvas.withValues(alpha: 0.88),
                              p.settingsCanvas.withValues(alpha: 0.0),
                            ]
                          : <Color>[
                              p.settingsCanvas,
                              p.settingsCanvas.withValues(alpha: 0.96),
                              p.settingsCanvas.withValues(alpha: 0.72),
                              p.settingsCanvas.withValues(alpha: 0.0),
                            ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: effectiveSearch
                ? Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraSearchBar(
                          controller: _searchCtrl,
                          palette: p,
                          fontFamily: fontFamily,
                          hintText: 'Search settings',
                          autofocus: true,
                          onChanged: (_) => setState(() {}),
                          onClear: () => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _CircularGlassButton(
                        palette: p,
                        config: config,
                        icon: 'close',
                        tooltip: 'Close Search',
                        onTap: _closeSearch,
                      ),
                    ],
                  )
                : Row(
                    children: <Widget>[
                      _CircularGlassButton(
                        palette: p,
                        config: config,
                        icon: 'qr',
                        tooltip: 'QR Code',
                        onTap: () {
                          final self = widget.store.session;
                          final cleanUser = self.selfUsername
                              .trim()
                              .replaceFirst(RegExp(r'^@+'), '');
                          final url = cleanUser.isNotEmpty
                              ? 'https://t.me/$cleanUser'
                              : 'tg://user?id=${self.selfId}';
                          final displayTitle = self.selfName.trim().isNotEmpty
                              ? self.selfName.trim()
                              : (cleanUser.isNotEmpty
                                  ? '@$cleanUser'
                                  : 'My Profile');
                          showProfileQrModal(
                            context,
                            widget.store,
                            title: displayTitle,
                            url: url,
                            subtitle:
                                cleanUser.isNotEmpty ? '@$cleanUser' : null,
                            peerId: self.selfId,
                            colorIndex: self.selfColorIndex,
                          );
                        },
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AnimatedOpacity(
                          opacity: titleOpacity,
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOutCubic,
                          child: Text(
                            'Settings',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 17.5,
                              fontWeight: FontWeight.w500,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      ),
                      GlassSurface(
                        palette: p,
                        surfaceStyle: config.glassSurfaceStyle,
                        outlineStyle: config.glassOutlineStyle,
                        baseColor: p.isDark
                            ? (Color.lerp(p.settingsCard, Colors.white, 0.09) ??
                                p.settingsCard)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        height: 40,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            _CapsuleIconSegment(
                              palette: p,
                              icon: 'search',
                              tooltip: 'Search Settings',
                              onTap: _openSearch,
                            ),
                            Container(
                              width: 0.75,
                              height: 18,
                              color: p.divider.withValues(
                                alpha: p.isDark ? 0.45 : 0.65,
                              ),
                            ),
                            Builder(
                              builder: (btnCtx) => _CapsuleIconSegment(
                                palette: p,
                                icon: 'more',
                                tooltip: 'Options',
                                onTap: () => _openRootMoreMenu(
                                  btnCtx,
                                  p,
                                  config,
                                  fontFamily,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _CircularGlassButton(
                        palette: p,
                        config: config,
                        icon: 'close',
                        tooltip: 'Close',
                        onTap: _closeModal,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final config = store.config;
        final p = store.palette;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final screen = MediaQuery.sizeOf(context);
        final modalW = math.min(500.0, screen.width * 0.92);
        final modalH = math.min(760.0, screen.height * 0.90);
        final page = _currentPage;
        final currentChild = _buildOpaquePage(
          store,
          config,
          p,
          fontFamily,
          page,
          isActive: true,
          scrollOffset: _currentScrollOffset,
        );
        final outgoingId = _outgoingPage;
        final isTransitioning = outgoingId != null &&
            outgoingId != page &&
            _navController.isAnimating;
        final outgoingChild = isTransitioning
            ? _buildOpaquePage(
                store,
                config,
                p,
                fontFamily,
                outgoingId,
                isActive: false,
                scrollOffset: _outgoingScrollOffset,
                searchActiveOverride: _outgoingSearchActive,
                searchQueryOverride: _outgoingSearchQuery,
                privacyRuleKeyOverride: _outgoingPrivacyRuleKey,
              )
            : null;
        final transitionCurve = ExteraMotion.curve(context, smooth: true);

        return Dialog(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          insetPadding: EdgeInsets.zero,
          child: SelectionContainer.disabled(
            child: DefaultTextStyle(
              style: TextStyle(
                color: p.textPrimary,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
              child: Container(
                width: modalW,
                height: modalH,
                decoration: BoxDecoration(
                  color: p.settingsCanvas.withValues(alpha: 1.0),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x5A000000),
                      blurRadius: 36,
                      offset: Offset(0, 16),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  clipBehavior: Clip.hardEdge,
                  child: !isTransitioning || outgoingChild == null
                      ? currentChild
                      : AnimatedBuilder(
                          animation: _navController,
                          builder: (context, _) {
                            final t = transitionCurve
                                .transform(_navController.value)
                                .clamp(0.0, 1.0);
                            final bgChild =
                                _navForward ? outgoingChild : currentChild;
                            final fgChild =
                                _navForward ? currentChild : outgoingChild;
                            final bgProgress = _navForward ? t : (1.0 - t);
                            final fgProgress = _navForward ? (1.0 - t) : t;
                            final scrimAlpha = bgProgress * 0.65;
                            final shadowAlpha = 0.22 * math.sin(math.pi * t);

                            return ClipRect(
                              child: Stack(
                                fit: StackFit.expand,
                                clipBehavior: Clip.hardEdge,
                                children: <Widget>[
                                  IgnorePointer(
                                    ignoring: _navForward,
                                    child: FractionalTranslation(
                                      translation: Offset(
                                        -0.25 * bgProgress,
                                        0.0,
                                      ),
                                      child: ColoredBox(
                                        color: p.settingsCanvas
                                            .withValues(alpha: 1.0),
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: <Widget>[
                                            bgChild,
                                            if (scrimAlpha > 0.001)
                                              IgnorePointer(
                                                child: ColoredBox(
                                                  color: Colors.black
                                                      .withValues(
                                                    alpha: scrimAlpha,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  IgnorePointer(
                                    ignoring: !_navForward,
                                    child: FractionalTranslation(
                                      translation: Offset(fgProgress, 0.0),
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: p.settingsCanvas
                                              .withValues(alpha: 1.0),
                                          boxShadow: <BoxShadow>[
                                            BoxShadow(
                                              color: Colors.black.withValues(
                                                alpha: shadowAlpha,
                                              ),
                                              blurRadius: 18,
                                              offset: const Offset(-6, 0),
                                            ),
                                          ],
                                        ),
                                        child: fgChild,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CircularGlassButton extends StatefulWidget {
  const _CircularGlassButton({
    required this.palette,
    required this.config,
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  State<_CircularGlassButton> createState() => _CircularGlassButtonState();
}

class _CircularGlassButtonState extends State<_CircularGlassButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final body = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: GlassSurface(
          palette: p,
          surfaceStyle: widget.config.glassSurfaceStyle,
          outlineStyle: widget.config.glassOutlineStyle,
          baseColor: p.isDark
              ? (Color.lerp(p.settingsCard, Colors.white, 0.09) ??
                  p.settingsCard)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          width: 40,
          height: 40,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            color: _hovered ? p.hoverRow : Colors.transparent,
            child: Center(
              child: SolarIcon(widget.icon, size: 18.5, color: p.iconPrimary),
            ),
          ),
        ),
      ),
    );
    return widget.tooltip != null
        ? Tooltip(message: widget.tooltip!, child: body)
        : body;
  }
}

class _CapsuleIconSegment extends StatefulWidget {
  const _CapsuleIconSegment({
    required this.palette,
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final ExteraPalette palette;
  final String icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  State<_CapsuleIconSegment> createState() => _CapsuleIconSegmentState();
}

class _CapsuleIconSegmentState extends State<_CapsuleIconSegment> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final body = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: 40,
          height: 40,
          color: _hovered ? p.hoverRow : Colors.transparent,
          child: Center(
            child: SolarIcon(widget.icon, size: 18, color: p.iconPrimary),
          ),
        ),
      ),
    );
    return widget.tooltip != null
        ? Tooltip(message: widget.tooltip!, child: body)
        : body;
  }
}
