import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'bridge/native_bridge.dart';
import 'models/chat_models.dart';
import 'state/chat_store.dart';
import 'state/controllers/performance_controller.dart';
import 'state/extera_config.dart';
import 'theme/extera_motion.dart';
import 'theme/extera_theme.dart';
import 'utils/desktop_shortcuts.dart';
import 'utils/telegram_deeplinks.dart';
import 'utils/url_launcher.dart';
import 'widgets/auth_gate_view.dart';
import 'widgets/boosts_modal.dart';
import 'widgets/call_overlay.dart';
import 'widgets/chat_admin_modal.dart';
import 'widgets/chat_export_modal.dart';
import 'widgets/chat_view.dart';
import 'widgets/create_poll_modal.dart';
import 'widgets/csd_window_frame.dart';
import 'widgets/dialogs_column.dart';
import 'widgets/extera_settings_modal.dart';
import 'widgets/folders_rail.dart';
import 'widgets/glass_surface.dart';
import 'widgets/main_menu_drawer.dart';
import 'widgets/mini_app_launcher.dart';
import 'widgets/mini_apps_shelf.dart';
import 'widgets/passcode_lock_screen.dart';
import 'widgets/peer_avatar.dart';
import 'widgets/peer_info_panel.dart';
import 'widgets/scheduled_messages_modal.dart';
import 'widgets/smooth_scroll.dart';
import 'widgets/social_modals.dart';
import 'widgets/solar_icon.dart';
import 'widgets/window_caption_controls.dart';

void main() {
  runApp(const ExteraGramApp());
}

class ExteraGramApp extends StatefulWidget {
  const ExteraGramApp({super.key});

  @override
  State<ExteraGramApp> createState() => _ExteraGramAppState();
}

class _ExteraGramAppState extends State<ExteraGramApp>
    with WidgetsBindingObserver {
  static const List<ExteraThemeMode> _authThemes = <ExteraThemeMode>[
    ExteraThemeMode.darkBlue,
    ExteraThemeMode.night,
    ExteraThemeMode.amoled,
    ExteraThemeMode.day,
    ExteraThemeMode.arcticBlue,
  ];

  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  late final NativeBridge _bridge;
  late final ChatStore _store;
  late final DesktopShortcutController _shortcuts;
  Timer? _devCmdTimer;
  String? _devCmdPath;
  int _lastBotAlertSeq = 0;
  int _lastDeeplinkSeq = 0;

  ExteraThemeMode? _cachedThemeMode;
  int _cachedMonetSeed = -1;
  FontMode? _cachedFontMode;
  ThemeData? _cachedThemeData;
  PerformanceTier? _lastSyncedPerformanceTier;

  @override
  void initState() {
    super.initState();
    _bridge = NativeBridge();
    _store = ChatStore(_bridge);
    WidgetsBinding.instance.addObserver(this);
    _syncPerformancePolicy();
    _store.shellTick.addListener(_syncPerformancePolicy);
    _store.botCallbackAlertNotifier.addListener(_onBotCallbackAlert);
    _store.openChatTargetNotifier.addListener(_onOpenChatTarget);
    _store.deeplinkEventNotifier.addListener(_onDeeplinkEvent);
    telegramUrlInterceptor = (url) => TelegramDeeplinks.open(
          _navKey.currentContext,
          _store,
          url,
        );
    botKeyboardRequestPresenter = (store, btn) {
      final ctx = _navKey.currentContext;
      if (ctx != null) {
        handleBotKeyboardRequestWithContext(ctx, store, btn);
      }
    };
    _shortcuts = DesktopShortcutController(store: _store, navKey: _navKey);
    HardwareKeyboard.instance.addHandler(_shortcuts.handleHardwareKey);
    final cmdPath = Platform.environment['EXTERAGRAM_DEV_CMD_FILE'] ??
        Platform.environment['TEELEGRAM_DEV_CMD_FILE'];
    if (cmdPath != null && cmdPath.isNotEmpty) {
      _devCmdPath = cmdPath;
      _devCmdTimer = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => _pollDevCmd(),
      );
    }
  }

  void _pollDevCmd() {
    final path = _devCmdPath;
    if (path == null) {
      return;
    }
    final file = File(path);
    if (!file.existsSync()) {
      return;
    }
    String cmd = '';
    try {
      cmd = file.readAsStringSync().trim();
      file.deleteSync();
    } catch (_) {
      return;
    }
    if (!mounted || cmd.isEmpty) {
      return;
    }
    if (cmd == 'open_private') {
      final dialogs = _store.dialogs;
      if (dialogs.isNotEmpty) {
        final target = dialogs.firstWhere(
          (d) => d.peerKind == 'user',
          orElse: () => dialogs.first,
        );
        _store.openChat(target.peerId);
      }
    } else if (cmd == 'open_chat' || cmd.startsWith('open_chat:')) {
      final idx = cmd.startsWith('open_chat:')
          ? (int.tryParse(cmd.substring(10)) ?? 0)
          : 0;
      if (idx >= 0 && idx < _store.dialogs.length) {
        _store.openChat(_store.dialogs[idx].peerId);
      }
    } else if (cmd == 'open_info') {
      if (!_store.infoPanelOpen) {
        _store.toggleInfoPanel();
      }
    } else if (cmd == 'close_info') {
      if (_store.infoPanelOpen) {
        _store.toggleInfoPanel();
      }
    } else if (cmd == 'open_drawer') {
      _store.openDrawer();
    } else if (cmd == 'close_drawer') {
      _store.closeDrawer();
    } else if (cmd == 'open_settings' || cmd.startsWith('open_settings:')) {
      final page =
          cmd.startsWith('open_settings:') ? cmd.substring(14) : null;
      _store.closeDrawer();
      final nav = _navKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null) {
          showExteraSettingsModal(ctx, _store, initialPage: page);
        }
      });
    } else if (cmd.startsWith('open_privacy_rule:')) {
      final ruleKey = cmd.substring(18).trim();
      _store.closeDrawer();
      final nav = _navKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null && ruleKey.isNotEmpty) {
          showExteraSettingsModal(
            ctx,
            _store,
            initialPrivacyRuleKey: ruleKey,
          );
        }
      });
    } else if (cmd == 'open_contacts') {
      _store.closeDrawer();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null) {
          showContactsModal(ctx, _store);
        }
      });
    } else if (cmd == 'open_new_group') {
      _store.closeDrawer();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null) {
          showCreateGroupModal(ctx, _store);
        }
      });
    } else if (cmd == 'open_group_chat') {
      final dialogs = _store.dialogs;
      if (dialogs.isNotEmpty) {
        final target = dialogs.firstWhere(
          (d) => d.peerKind == 'group',
          orElse: () => dialogs.first,
        );
        _store.openChat(target.peerId);
      }
    } else if (cmd == 'open_forum_chat') {
      final dialogs = _store.dialogs;
      if (dialogs.isNotEmpty) {
        final target = dialogs.firstWhere(
          (d) => d.isForum,
          orElse: () => dialogs.first,
        );
        _store.openChat(target.peerId);
        _store.openForumPane(target.peerId);
      }
    } else if (cmd == 'open_chat_admin') {
      final pid = _store.activePeerId != 0
          ? _store.activePeerId
          : (_store.dialogs.isNotEmpty
              ? _store.dialogs.firstWhere(
                  (d) => d.peerKind == 'group' || d.peerKind == 'channel',
                  orElse: () => _store.dialogs.first,
                ).peerId
              : 0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null && pid != 0) {
          showChatAdminModal(ctx, _store, pid);
        }
      });
    } else if (cmd == 'open_create_poll') {
      final pid = _store.activePeerId != 0
          ? _store.activePeerId
          : (_store.dialogs.isNotEmpty ? _store.dialogs.first.peerId : 0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null && pid != 0) {
          showCreatePollModal(ctx, _store, pid);
        }
      });
    } else if (cmd == 'open_scheduled') {
      final pid = _store.activePeerId != 0
          ? _store.activePeerId
          : (_store.dialogs.isNotEmpty ? _store.dialogs.first.peerId : 0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null && pid != 0) {
          showScheduledMessagesModal(ctx, _store, pid);
        }
      });
    } else if (cmd == 'open_new_channel') {
      _store.closeDrawer();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null) {
          showCreateChannelModal(ctx, _store);
        }
      });
    } else if (cmd == 'open_premium') {
      _store.closeDrawer();
      final nav = _navKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null) {
          showExteraSettingsModal(ctx, _store, initialPage: 'premium');
        }
      });
    } else if (cmd == 'open_stars') {
      _store.closeDrawer();
      final nav = _navKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null) {
          showExteraSettingsModal(ctx, _store, initialPage: 'stars');
        }
      });
    } else if (cmd == 'open_global_search') {
      _store.closeDrawer();
      final nav = _navKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
      _store.requestFocusDialogsSearch();
    } else if (cmd.startsWith('open_incolumn_search:')) {
      final query = cmd.substring(21);
      _store.closeDrawer();
      final nav = _navKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
      _store.setDialogSearch(query);
      if (query.trim().length >= 2) {
        _store.globalSearchTabbed('all', query);
      }
      _store.requestFocusDialogsSearch();
    } else if (cmd.startsWith('set_dialogs_width:')) {
      final w = double.tryParse(cmd.substring(18));
      if (w != null) {
        _store.updateConfig((c) => c.copyWith(dialogsWidth: w));
      }
    } else if (cmd == 'open_export_chat') {
      final nav = _navKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
      int pid = _store.activePeerId;
      String title = _store.peerInfo?.title ?? '';
      if (pid == 0 && _store.dialogs.isNotEmpty) {
        pid = _store.dialogs.first.peerId;
        title = _store.dialogs.first.title;
      } else if (title.isEmpty && pid != 0) {
        for (final d in _store.dialogs) {
          if (d.peerId == pid) {
            title = d.title;
            break;
          }
        }
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null && pid != 0) {
          showChatExportModal(
            ctx,
            _store,
            pid,
            title.isNotEmpty ? title : 'Chat',
          );
        }
      });
    } else if (cmd == 'open_boosts') {
      final nav = _navKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
      int pid = 0;
      final activeInfo = _store.peerInfo;
      if (_store.activePeerId != 0 &&
          activeInfo != null &&
          (activeInfo.peerKind == 'channel' ||
              activeInfo.peerKind == 'group')) {
        pid = _store.activePeerId;
      } else if (_store.dialogs.isNotEmpty) {
        final target = _store.dialogs.firstWhere(
          (d) => d.peerKind == 'channel',
          orElse: () => _store.dialogs.firstWhere(
            (d) => d.peerKind == 'group',
            orElse: () => _store.dialogs.first,
          ),
        );
        pid = target.peerId;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navKey.currentContext;
        if (mounted && ctx != null && pid != 0) {
          showBoostsModal(ctx, _store, pid);
        }
      });
    } else if (cmd == 'close_modal') {
      final nav = _navKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
    } else if (cmd.startsWith('theme:')) {
      final name = cmd.substring(6);
      for (final mode in ExteraThemeMode.values) {
        if (mode.name == name) {
          _store.setThemeMode(mode);
          break;
        }
      }
    }
  }

  void _syncPerformancePolicy() {
    final tier = _store.config.performanceTier;
    if (_lastSyncedPerformanceTier == tier) {
      return;
    }
    _lastSyncedPerformanceTier = tier;
    PerformanceController.instance.configure(tier: tier);
  }

  void _onBotCallbackAlert() {
    final alert = _store.botCallbackAlertNotifier.value;
    if (alert.seq == _lastBotAlertSeq || alert.message.isEmpty) {
      return;
    }
    _lastBotAlertSeq = alert.seq;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _navKey.currentContext;
      if (!mounted || ctx == null) {
        return;
      }
      final p = _store.palette;
      final config = _store.config;
      final fontFamily = ExteraTypography.fontFamily(config.fontMode);
      final surfaceStyle =
          config.glassSurfaceStyle == GlassSurfaceStyle.solid
              ? GlassSurfaceStyle.frosted
              : config.glassSurfaceStyle;
      showExteraDialog<void>(
        context: ctx,
        barrierColor: Colors.black54,
        builder: (dialogCtx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(24),
          child: GlassSurface(
            palette: p,
            baseColor: p.settingsCanvas,
            surfaceStyle: surfaceStyle,
            outlineStyle: config.glassOutlineStyle,
            borderRadius: BorderRadius.circular(22),
            width: 380,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'info',
                        size: 18,
                        color: p.accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Bot Alert',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SelectableText(
                  alert.message,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    height: 1.4,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                    style: TextButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: p.onAccent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 9,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'OK',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  void _onOpenChatTarget() {
    final payload = _store.openChatTargetNotifier.value;
    if (!mounted || payload == null) {
      return;
    }
    final peerId = parseUint64Id(payload['peerId']);
    if (peerId == 0) {
      return;
    }
    final topicRootId = parseUint64Id(payload['topicRootId']);
    final msgId = parseUint64Id(payload['msgId']);
    if (topicRootId != 0) {
      ForumTopicItem? found;
      for (final t in _store.forumTopicsFor(peerId)) {
        if (t.rootId == topicRootId) {
          found = t;
          break;
        }
      }
      _store.openForumTopic(
        peerId,
        found ??
            ForumTopicItem(
              rootId: topicRootId,
              title: 'Topic #$topicRootId',
              colorId: 0,
              iconId: 0,
              isGeneral: false,
              closed: false,
              isPinned: false,
              unreadCount: 0,
              isMuted: false,
              lastPreview: '',
              lastDate: 0,
              lastFromName: '',
            ),
      );
      return;
    }
    if (_store.activePeerId != peerId) {
      _store.openChat(peerId);
    }
    if (msgId > 0) {
      _store.jumpToMessage(peerId, msgId);
    }
  }

  void _onDeeplinkEvent() {
    final ev = _store.deeplinkEventNotifier.value;
    if (ev.seq == _lastDeeplinkSeq || ev.kind.isEmpty) {
      return;
    }
    _lastDeeplinkSeq = ev.seq;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _navKey.currentContext;
      if (!mounted || ctx == null) {
        return;
      }
      TelegramDeeplinks.handleBridgeEvent(ctx, _store, ev.kind, ev.payload);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _store.handleAppLifecycleState(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (identical(telegramUrlInterceptor, null) == false) {
      telegramUrlInterceptor = null;
    }
    _store.shellTick.removeListener(_syncPerformancePolicy);
    _store.botCallbackAlertNotifier.removeListener(_onBotCallbackAlert);
    _store.openChatTargetNotifier.removeListener(_onOpenChatTarget);
    _store.deeplinkEventNotifier.removeListener(_onDeeplinkEvent);
    HardwareKeyboard.instance.removeHandler(_shortcuts.handleHardwareKey);
    _devCmdTimer?.cancel();
    _shortcuts.dispose();
    _store.dispose();
    _bridge.dispose();
    super.dispose();
  }

  void _cycleAuthTheme() {
    final idx = _authThemes.indexOf(_store.config.themeMode);
    final next = _authThemes[(idx + 1) % _authThemes.length];
    _store.setThemeMode(next);
  }

  TextTheme _buildTextTheme(ExteraPalette p, String fontFamily) {
    TextStyle style(double size, [FontWeight weight = FontWeight.w400]) {
      return TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
        fontSize: size,
        fontWeight: weight,
        color: p.textPrimary,
      );
    }

    return TextTheme(
      displayLarge: style(32, FontWeight.w700),
      displayMedium: style(28, FontWeight.w700),
      displaySmall: style(24, FontWeight.w700),
      headlineLarge: style(22, FontWeight.w700),
      headlineMedium: style(18, FontWeight.w600),
      headlineSmall: style(16, FontWeight.w600),
      titleLarge: style(16, FontWeight.w500),
      titleMedium: style(14.5, FontWeight.w500),
      titleSmall: style(13, FontWeight.w500),
      bodyLarge: style(14),
      bodyMedium: style(13.5),
      bodySmall: style(12),
      labelLarge: style(13.5, FontWeight.w500),
      labelMedium: style(12, FontWeight.w500),
      labelSmall: style(11, FontWeight.w500),
    );
  }

  ThemeData _getOrBuildThemeData(
    ExteraPalette p,
    ExteraThemeMode themeMode,
    int monetSeedIndex,
    FontMode fontMode,
    String fontFamily,
  ) {
    if (_cachedThemeData != null &&
        _cachedThemeMode == themeMode &&
        _cachedMonetSeed == monetSeedIndex &&
        _cachedFontMode == fontMode) {
      return _cachedThemeData!;
    }
    final textTheme = _buildTextTheme(p, fontFamily);
    _cachedThemeMode = themeMode;
    _cachedMonetSeed = monetSeedIndex;
    _cachedFontMode = fontMode;
    _cachedThemeData = ThemeData(
      brightness: p.brightness,
      scaffoldBackgroundColor: p.windowBg,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
    );
    return _cachedThemeData!;
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (!_store.session.authorized || _store.passcodeState.locked) {
      return;
    }
    if ((event.buttons & kBackMouseButton) != 0) {
      final modalBack = _store.activeModalBackHandler;
      if (modalBack != null) {
        modalBack();
        return;
      }
      final nav = _navKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.maybePop();
        return;
      }
      if (_store.drawerOpen) {
        _store.closeDrawer();
      } else if (_store.inChatSearchOpen) {
        _store.closeInChatSearch();
      } else if (_store.emojiPickerOpenNotifier.value) {
        _store.requestCloseEmojiPicker();
      } else if (_store.editingMessage != null) {
        _store.setEditingMessage(null);
      } else if (_store.replyingTo != null) {
        _store.setReplyingTo(null);
      } else if (_store.infoPanelOpen) {
        _store.toggleInfoPanel();
      } else if (_store.activeForumPeerId != 0 &&
          _store.activeTopicRootId == 0) {
        _store.closeForumPane();
      } else {
        _store.navigateBack();
      }
      return;
    }
    if ((event.buttons & kForwardMouseButton) != 0) {
      _store.navigateForward();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store.shellTick,
      builder: (context, _) {
        final config = _store.config;
        final p = _store.palette;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final themeData = _getOrBuildThemeData(
          p,
          config.themeMode,
          config.monetSeedIndex,
          config.fontMode,
          fontFamily,
        );
        final showRail = _store.folders
            .where((f) => !(f.kind == 0 && config.hideAllChats))
            .isNotEmpty;

        if (_store.passcodeState.locked) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final nav = _navKey.currentState;
            if (mounted && _store.passcodeState.locked && nav != null && nav.canPop()) {
              nav.popUntil((route) => route.isFirst);
            }
          });
        }

        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _handlePointerDown,
          child: ExteraMotionScope(
            animationsEnabled: _store.coreSettings.isAnimationEnabled(
              PowerSavingBits.animations,
            ),
            transitionMode: config.transitionMode,
            child: MaterialApp(
            navigatorKey: _navKey,
            debugShowCheckedModeBanner: false,
            scrollBehavior: const ExteraScrollBehavior(),
            title: 'exteraGram',
            theme: themeData,
          builder: (context, child) {
            final scale = config.interfaceScale.clamp(0.75, 3.0).toDouble();
            final mq = MediaQuery.of(context);
            final content = ValueListenableBuilder<bool>(
              valueListenable: _store.windowActiveNotifier,
              builder: (_, active, inner) => TickerMode(
                enabled: active,
                child: inner!,
              ),
              child: IconPackScope(
              pack: config.iconPack,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (child != null) child,
                  if (config.forceSnowflakes &&
                      PerformanceController.instance.policy.allowSnowflakes)
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: _SnowflakesOverlay(),
                      ),
                    ),
                  ValueListenableBuilder<({List<DialogItem> items, int index})?>(
                    valueListenable: _shortcuts.mruOverlay,
                    builder: (context, mru, _) {
                      if (mru == null) {
                        return const SizedBox.shrink();
                      }
                      return _MruSwitcherOverlay(
                        palette: p,
                        config: config,
                        fontFamily: fontFamily,
                        store: _store,
                        items: mru.items,
                        selectedIndex: mru.index,
                      );
                    },
                  ),
                  if (_store.passcodeState.locked)
                    Positioned.fill(
                      child: PasscodeLockScreen(
                        store: _store,
                        palette: p,
                        config: config,
                        fontFamily: fontFamily,
                      ),
                    ),
                ],
              ),
            ),
            );
            if ((scale - 1.0).abs() <= 0.005 || mq.size.isEmpty) {
              return content;
            }
            final scaledWidth = mq.size.width / scale;
            final scaledHeight = mq.size.height / scale;
            return OverflowBox(
              alignment: Alignment.center,
              minWidth: scaledWidth,
              maxWidth: scaledWidth,
              minHeight: scaledHeight,
              maxHeight: scaledHeight,
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.center,
                child: MediaQuery(
                  data: mq.copyWith(size: Size(scaledWidth, scaledHeight)),
                  child: content,
                ),
              ),
            );
          },
          home: IconPackScope(
            pack: config.iconPack,
            child: Scaffold(
              backgroundColor: p.windowBg,
              body: CsdWindowFrame(
                bridge: _bridge,
                palette: p,
                isMaximized: _store.isWindowMaximized,
                child: _store.passcodeState.locked
                    ? ColoredBox(color: p.windowBg)
                    : (!_store.session.authorized || _store.addingAccount)
                        ? Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              AuthGateView(
                                store: _store,
                                palette: p,
                                onCycleTheme: _cycleAuthTheme,
                                themeMode: config.themeMode,
                                showCancel: _store.addingAccount,
                                onCancel: _store.authCancel,
                              ),
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                height: ExteraTokens.topBarHeight,
                                child: WindowDragArea(
                                  bridge: _bridge,
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 14),
                                      child: WindowCaptionControls(
                                        bridge: _bridge,
                                        palette: p,
                                        visible: config.showWindowButtons,
                                        isMaximized: _store.isWindowMaximized,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              Column(
                                children: <Widget>[
                                  Expanded(
                                    child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final w = constraints.maxWidth;
                                  final adaptive =
                                      _store.coreSettings.adaptiveForWide;
                                  final narrowSinglePane =
                                      adaptive && w < 640.0;
                                  final showPopout = _store.popoutPeerId != 0 &&
                                      _store.popoutPeerId !=
                                          _store.activePeerId &&
                                      w >= 860.0;
                                  final popoutWidth =
                                      (w * 0.28).clamp(290.0, 380.0);

                                  if (narrowSinglePane) {
                                    final showingChat =
                                        _store.activePeerId != 0;
                                    final Widget paneChild = !showingChat
                                        ? ColoredBox(
                                            key: const ValueKey<bool>(false),
                                            color: p.windowBg,
                                            child: Row(
                                              children: <Widget>[
                                                if (showRail)
                                                  RepaintBoundary(
                                                    child: ListenableBuilder(
                                                      listenable:
                                                          _store.dialogsTick,
                                                      builder: (_, __) =>
                                                          FoldersRail(
                                                        store: _store,
                                                      ),
                                                    ),
                                                  ),
                                                Expanded(
                                                  child: RepaintBoundary(
                                                    child: ListenableBuilder(
                                                      listenable:
                                                          _store.dialogsTick,
                                                      builder: (_, __) =>
                                                          DialogsColumn(
                                                        store: _store,
                                                        width: w,
                                                        showMenuButton:
                                                            !showRail,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          )
                                        : ColoredBox(
                                            key: const ValueKey<bool>(true),
                                            color: p.windowBg,
                                            child: Stack(
                                              children: <Widget>[
                                                RepaintBoundary(
                                                  child: ListenableBuilder(
                                                    listenable:
                                                        _store.messagesTick,
                                                    builder: (_, __) =>
                                                        _ChatPaneTransition(
                                                      peerId:
                                                          _store.activePeerId,
                                                      child: ChatView(
                                                        store: _store,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                Positioned(
                                                  top: 10,
                                                  left: 10,
                                                  child: ExteraSpringTap(
                                                    pressScale: 0.92,
                                                    onTap:
                                                        _store.closeActiveChat,
                                                    child: Container(
                                                      width: 32,
                                                      height: 32,
                                                      decoration: BoxDecoration(
                                                        color: p.headerBg
                                                            .withValues(
                                                          alpha: 0.9,
                                                        ),
                                                        shape: BoxShape.circle,
                                                        border: Border.all(
                                                          color: p.divider,
                                                        ),
                                                      ),
                                                      alignment:
                                                          Alignment.center,
                                                      child: SolarIcon(
                                                        'back',
                                                        size: 16,
                                                        color: p.iconPrimary,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                    return ClipRect(
                                      child: AnimatedSwitcher(
                                        duration: ExteraMotion.duration(
                                          context,
                                          const Duration(milliseconds: 180),
                                        ),
                                        switchInCurve: ExteraSprings.smooth,
                                        switchOutCurve: ExteraSprings.smooth,
                                        transitionBuilder: (child, animation) {
                                          final isChat = child.key ==
                                              const ValueKey<bool>(true);
                                          return AnimatedBuilder(
                                            animation: animation,
                                            builder: (_, inner) {
                                              final t = animation.value;
                                              final dx = (1.0 - t) *
                                                  (isChat ? 10.0 : -10.0);
                                              return Opacity(
                                                opacity: t.clamp(0.0, 1.0),
                                                child: Transform.translate(
                                                  offset: Offset(dx, 0),
                                                  child: inner,
                                                ),
                                              );
                                            },
                                            child: child,
                                          );
                                        },
                                        child: paneChild,
                                      ),
                                    );
                                  }

                                  return Row(
                                    children: <Widget>[
                                      if (showRail)
                                        RepaintBoundary(
                                          child: ListenableBuilder(
                                            listenable: _store.dialogsTick,
                                            builder: (_, __) =>
                                                FoldersRail(store: _store),
                                          ),
                                        ),
                                      RepaintBoundary(
                                        child: ValueListenableBuilder<double>(
                                          valueListenable:
                                              _store.dialogsWidthNotifier,
                                          builder: (_, width, __) {
                                            final effectiveWidth = adaptive
                                                ? width.clamp(
                                                    210.0,
                                                    (w * 0.38)
                                                        .clamp(240.0, 560.0),
                                                  )
                                                : width;
                                            return ListenableBuilder(
                                              listenable: _store.dialogsTick,
                                              builder: (_, __) => DialogsColumn(
                                                store: _store,
                                                width: effectiveWidth,
                                                showMenuButton: !showRail,
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                      _SidebarResizeSplitter(
                                        palette: p,
                                        showLineDivider: config.dividerStyle ==
                                            DividerStyle.line,
                                        currentWidth: () =>
                                            _store.dialogsWidthNotifier.value,
                                        onPreviewWidth:
                                            _store.previewDialogsWidth,
                                        onCommitWidth: (w) =>
                                            _store.updateConfig(
                                          (c) => c.copyWith(dialogsWidth: w),
                                        ),
                                      ),
                                      Expanded(
                                        child: RepaintBoundary(
                                          child: ListenableBuilder(
                                            listenable: _store.messagesTick,
                                            builder: (_, __) =>
                                                _ChatPaneTransition(
                                              peerId: _store.activePeerId,
                                              child: ChatView(store: _store),
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (showPopout)
                                        SizedBox(
                                          width: popoutWidth,
                                          child: RepaintBoundary(
                                            child: ListenableBuilder(
                                              listenable: _store.dialogsTick,
                                              builder: (_, __) =>
                                                  PopoutChatPane(
                                                store: _store,
                                                peerId: _store.popoutPeerId,
                                              ),
                                            ),
                                          ),
                                        ),
                                      RepaintBoundary(
                                        child: ListenableBuilder(
                                          listenable: _store.peerInfoTick,
                                          builder: (_, __) =>
                                              PeerInfoPanel(store: _store),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                                    ),
                                  ),
                                  MiniAppsShelf(store: _store),
                                ],
                              ),
                              if (config.ayuStreamerMode)
                                Positioned(
                                  top: 8,
                                  left: 0,
                                  right: 0,
                                  child: IgnorePointer(
                                    child: Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.accentSoft.withValues(
                                            alpha: 0.92,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: p.accent.withValues(
                                              alpha: 0.35,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            SolarIcon(
                                              'eye_off',
                                              size: 12,
                                              color: p.accent,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              'Streamer Mode',
                                              style: TextStyle(
                                                color: p.accent,
                                                fontSize: 11.0,
                                                fontWeight: FontWeight.w600,
                                                fontFamily: fontFamily,
                                                fontFamilyFallback:
                                                    ExteraTypography
                                                        .fallbackChain,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              MainMenuDrawer(store: _store),
                              ActiveCallOverlay(store: _store),
                              if (_store.inAppNotifications.isNotEmpty)
                                Positioned(
                                  top: 16,
                                  right: 16,
                                  child: _InAppNotificationsStack(
                                    store: _store,
                                    palette: p,
                                    config: config,
                                    fontFamily: fontFamily,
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
}

class _ChatPaneTransition extends StatefulWidget {
  const _ChatPaneTransition({
    required this.peerId,
    required this.child,
  });

  final int peerId;
  final Widget child;

  @override
  State<_ChatPaneTransition> createState() => _ChatPaneTransitionState();
}

class _ChatPaneTransitionState extends State<_ChatPaneTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curve;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      value: 1.0,
    );
    _curve = CurvedAnimation(parent: _controller, curve: ExteraSprings.smooth);
  }

  @override
  void didUpdateWidget(covariant _ChatPaneTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peerId != widget.peerId) {
      final duration = ExteraMotion.duration(
        context,
        const Duration(milliseconds: 180),
      );
      _controller.duration = duration;
      if (duration == Duration.zero) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedBuilder(
        animation: _curve,
        builder: (context, child) {
          final t = _curve.value;
          if (t >= 0.999) {
            return child!;
          }
          return Opacity(
            opacity: (0.72 + 0.28 * t).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset((1.0 - t) * 10.0, 0.0),
              child: child,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _SidebarResizeSplitter extends StatefulWidget {
  const _SidebarResizeSplitter({
    required this.palette,
    required this.showLineDivider,
    required this.currentWidth,
    required this.onPreviewWidth,
    required this.onCommitWidth,
  });

  final ExteraPalette palette;
  final bool showLineDivider;
  final double Function() currentWidth;
  final ValueChanged<double> onPreviewWidth;
  final ValueChanged<double> onCommitWidth;

  @override
  State<_SidebarResizeSplitter> createState() => _SidebarResizeSplitterState();
}

class _SidebarResizeSplitterState extends State<_SidebarResizeSplitter> {
  bool _hovered = false;
  bool _dragging = false;
  double _dragWidth = 310.0;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final lineColor = (_hovered || _dragging) ? p.accent : Colors.transparent;
    final lineWidth = (_hovered || _dragging) ? 2.0 : 0.0;

    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onDoubleTap: () => widget.onCommitWidth(310.0),
        onHorizontalDragStart: (_) {
          _dragging = true;
          _dragWidth = widget.currentWidth();
          setState(() {});
        },
        onHorizontalDragUpdate: (details) {
          _dragWidth = (_dragWidth + details.delta.dx).clamp(72.0, 560.0);
          widget.onPreviewWidth(_dragWidth);
        },
        onHorizontalDragEnd: (_) {
          _dragging = false;
          setState(() {});
          widget.onCommitWidth(_dragWidth);
        },
        onHorizontalDragCancel: () {
          _dragging = false;
          setState(() {});
          widget.onCommitWidth(_dragWidth);
        },
        child: SizedBox(
          width: 10.0,
          height: double.infinity,
          child: Align(
            alignment: Alignment.centerLeft,
            child: ColoredBox(
              color: lineColor,
              child: SizedBox(width: lineWidth, height: double.infinity),
            ),
          ),
        ),
      ),
    );
  }
}

class _MruSwitcherOverlay extends StatelessWidget {
  const _MruSwitcherOverlay({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.store,
    required this.items,
    required this.selectedIndex,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final ChatStore store;
  final List<DialogItem> items;
  final int selectedIndex;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final current =
        items[selectedIndex.clamp(0, items.length - 1)];
    return IgnorePointer(
      child: Center(
        child: GlassSurface(
          palette: p,
          surfaceStyle: config.glassSurfaceStyle == GlassSurfaceStyle.solid
              ? GlassSurfaceStyle.frosted
              : config.glassSurfaceStyle,
          outlineStyle: config.glassOutlineStyle,
          borderRadius: BorderRadius.circular(22),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (var i = 0; i < items.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: i == selectedIndex
                                ? p.accent
                                : Colors.transparent,
                            width: 2.0,
                          ),
                        ),
                        child: PeerAvatar(
                          size: 46,
                          colorIndex: items[i].colorIndex,
                          initials: items[i].initials,
                          store: store,
                          peerId: items[i].peerId,
                          hasAvatar: items[i].hasAvatar,
                          avatarCorners: config.avatarCorners,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  current.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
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


class _InAppNotificationsStack extends StatelessWidget {
  const _InAppNotificationsStack({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  String _initials(String title) {
    final trimmed = title.trim();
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

  @override
  Widget build(BuildContext context) {
    final items = store.inAppNotifications;
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }
    final visible = items.reversed.take(4).toList(growable: false);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;

    return SizedBox(
      width: 340,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          for (final item in visible) ...<Widget>[
            _InAppNotificationCard(
              key: ValueKey<String>(
                '${item.peerId}:${item.msgId}:${item.receivedAtMs}',
              ),
              item: item,
              initials: _initials(
                item.title.isNotEmpty ? item.title : item.senderName,
              ),
              store: store,
              palette: palette,
              config: config,
              surfaceStyle: surfaceStyle,
              fontFamily: fontFamily,
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _InAppNotificationCard extends StatelessWidget {
  const _InAppNotificationCard({
    super.key,
    required this.item,
    required this.initials,
    required this.store,
    required this.palette,
    required this.config,
    required this.surfaceStyle,
    required this.fontFamily,
  });

  final InAppNotificationItem item;
  final String initials;
  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final GlassSurfaceStyle surfaceStyle;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final titleText = item.title.isNotEmpty
        ? item.title
        : (item.senderName.isNotEmpty ? item.senderName : 'New Message');
    final bodyText = (item.isGroup &&
            item.senderName.isNotEmpty &&
            item.senderName != item.title)
        ? '${item.senderName}: ${item.preview}'
        : item.preview;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: ExteraMotion.duration(context, ExteraSprings.snappyDuration),
      curve: ExteraSprings.snappy,
      builder: (context, t, child) {
        final clamped = t.clamp(0.0, 1.0);
        return Opacity(
          opacity: clamped,
          child: Transform.translate(
            offset: Offset((1.0 - t) * 24.0, 0),
            child: child,
          ),
        );
      },
      child: ExteraSpringTap(
        pressScale: 0.98,
        onTap: () => store.openInAppNotification(item),
        child: GlassSurface(
          palette: p,
          surfaceStyle: surfaceStyle,
          outlineStyle: config.glassOutlineStyle,
          baseColor: p.settingsCanvas,
          borderRadius: BorderRadius.circular(18),
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          shadows: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: p.isDark ? 0.36 : 0.14),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              PeerAvatar(
                size: 38,
                colorIndex: item.peerId.abs() % 7,
                initials: initials,
                store: store,
                peerId: item.peerId,
                hasAvatar: item.peerId != 0,
                avatarCorners: config.avatarCorners,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            titleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (item.isMuted)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: SolarIcon(
                              'mute',
                              size: 13,
                              color: p.textMuted,
                            ),
                          ),
                      ],
                    ),
                    if (bodyText.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        bodyText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.4,
                          height: 1.25,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => store.dismissInAppNotification(
                    item.peerId,
                    msgId: item.msgId,
                    receivedAtMs: item.receivedAtMs,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: SolarIcon(
                      'close',
                      size: 15,
                      color: p.textSecondary,
                    ),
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

class _SnowParticle {
  const _SnowParticle({
    required this.xFrac,
    required this.yOffset,
    required this.speedCycles,
    required this.radius,
    required this.alpha,
    required this.swayAmp,
    required this.swayFreq,
    required this.phase,
  });

  final double xFrac;
  final double yOffset;
  final int speedCycles;
  final double radius;
  final double alpha;
  final double swayAmp;
  final int swayFreq;
  final double phase;
}

class _SnowflakesOverlay extends StatefulWidget {
  const _SnowflakesOverlay();

  @override
  State<_SnowflakesOverlay> createState() => _SnowflakesOverlayState();
}

class _SnowflakesOverlayState extends State<_SnowflakesOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<_SnowParticle> _particles;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(42);
    _particles = List<_SnowParticle>.generate(44, (_) {
      return _SnowParticle(
        xFrac: rng.nextDouble(),
        yOffset: rng.nextDouble(),
        speedCycles: 1 + rng.nextInt(3),
        radius: 1.2 + rng.nextDouble() * 2.1,
        alpha: 0.16 + rng.nextDouble() * 0.28,
        swayAmp: 8.0 + rng.nextDouble() * 14.0,
        swayFreq: 1 + rng.nextInt(2),
        phase: rng.nextDouble() * math.pi * 2,
      );
    }, growable: false);
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shouldAnimate =
        ExteraMotion.animationsEnabled(context) && TickerMode.of(context);
    if (shouldAnimate) {
      if (!_ctrl.isAnimating) _ctrl.repeat();
    } else {
      if (_ctrl.isAnimating) _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _SnowflakesPainter(
          progress: _ctrl,
          particles: _particles,
        ),
      ),
    );
  }
}

class _SnowflakesPainter extends CustomPainter {
  _SnowflakesPainter({
    required this.progress,
    required this.particles,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final List<_SnowParticle> particles;
  final Paint _paint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final t = progress.value;
    for (final p in particles) {
      final yFrac = (p.yOffset + t * p.speedCycles) % 1.0;
      final sway = math.sin((t * math.pi * 2 * p.swayFreq) + p.phase) *
          p.swayAmp;
      final x = (p.xFrac * size.width) + sway;
      final y = yFrac * (size.height + 16.0) - 8.0;
      _paint.color = Colors.white.withValues(alpha: p.alpha);
      canvas.drawCircle(Offset(x, y), p.radius, _paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowflakesPainter oldDelegate) => false;
}
