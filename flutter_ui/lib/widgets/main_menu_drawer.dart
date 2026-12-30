import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'apple_emoji_atlas.dart';
import 'call_history_modal.dart';
import 'csd_window_frame.dart';
import 'emoji_status_picker.dart';
import 'extera_m3_controls.dart';
import 'extera_settings_modal.dart';
import 'peer_avatar.dart';
import 'peer_badges_row.dart';
import 'profile_modal.dart';
import 'secret_chats/secret_chats_modal.dart';
import 'social_modals.dart';
import 'solar_icon.dart';
import 'wallet_modal.dart';

class MainMenuDrawer extends StatefulWidget {
  const MainMenuDrawer({
    super.key,
    required this.store,
  });

  final ChatStore store;

  @override
  State<MainMenuDrawer> createState() => _MainMenuDrawerState();
}

class _MainMenuDrawerState extends State<MainMenuDrawer> {
  static const double _drawerWidth = 276.0;

  final GlobalKey _drawerStatusKey = GlobalKey();
  bool _accountsExpanded = false;
  bool _wasOpen = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (widget.store.drawerOpen &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      widget.store.closeDrawer();
      return true;
    }
    return false;
  }

  String _formatArchiveCount(int count) {
    return '$count';
  }

  void _toggleAccountsExpanded() {
    final next = !_accountsExpanded;
    setState(() => _accountsExpanded = next);
    if (next) {
      widget.store.loadAccounts();
    }
  }

  List<AccountEntryItem> _resolvedAccounts() {
    final store = widget.store;
    if (store.accounts.isNotEmpty) {
      return store.accounts;
    }
    final self = store.session;
    if (!self.authorized && self.selfId == 0 && self.selfName.isEmpty) {
      return const <AccountEntryItem>[];
    }
    final initial = self.selfName.isNotEmpty
        ? String.fromCharCode(self.selfName.runes.first).toUpperCase()
        : 'T';
    return <AccountEntryItem>[
      AccountEntryItem(
        index: 0,
        isActive: true,
        userId: self.selfId,
        name: self.selfName.isNotEmpty ? self.selfName : 'Account',
        username: self.selfUsername,
        phone: self.selfPhone,
        colorIndex: self.selfColorIndex,
        initials: initial,
        hasAvatar: self.selfId != 0,
      ),
    ];
  }

  String? _formatSecondaryHandle(
    String username,
    String phone,
    ExteraConfig config,
  ) {
    final store = widget.store;
    String? line;
    if (username.isNotEmpty) {
      line = username.startsWith('@') ? username : '@$username';
    } else if (!config.hidePhoneNumber && phone.isNotEmpty) {
      line = phone.startsWith('+') ? phone : '+$phone';
    }
    if (line != null && config.ayuStreamerMode) {
      line = store.redactForStreamer(line, fallback: 'Streamer Mode');
    }
    return line;
  }

  Widget? _buildDrawerItem(
    BuildContext context,
    DrawerMenuItemId id,
    ExteraPalette p,
    ExteraConfig config,
  ) {
    final store = widget.store;

    switch (id) {
      case DrawerMenuItemId.profile:
        return _DrawerRow(
          icon: 'profile',
          label: 'My Profile',
          palette: p,
          config: config,
          onTap: () {
            store.closeDrawer();
            showPeerProfileModal(
              context,
              store,
              peerId: store.session.selfId,
            );
          },
        );
      case DrawerMenuItemId.newGroup:
        return _DrawerRow(
          icon: 'group',
          label: 'New Group',
          palette: p,
          config: config,
          onTap: () {
            store.closeDrawer();
            showCreateGroupModal(context, store);
          },
        );
      case DrawerMenuItemId.newChannel:
        return _DrawerRow(
          icon: 'channel',
          label: 'New Channel',
          palette: p,
          config: config,
          onTap: () {
            store.closeDrawer();
            showCreateChannelModal(context, store);
          },
        );
      case DrawerMenuItemId.contacts:
        return _DrawerRow(
          icon: 'contacts',
          label: 'Contacts',
          palette: p,
          config: config,
          onTap: () {
            store.closeDrawer();
            showContactsModal(context, store);
          },
        );
      case DrawerMenuItemId.calls:
        return _DrawerRow(
          icon: 'calls',
          label: 'Calls',
          palette: p,
          config: config,
          onTap: () {
            store.closeDrawer();
            CallHistoryModal.show(context, store);
          },
        );
      case DrawerMenuItemId.saved:
        return _DrawerRow(
          icon: 'saved',
          label: 'Saved Messages',
          palette: p,
          config: config,
          onTap: () {
            store.openSavedMessages();
            store.closeDrawer();
          },
        );
      case DrawerMenuItemId.ghostMode:
        // Rendered in the bottom quick-switches section alongside Night Mode.
        return null;
      case DrawerMenuItemId.settings:
        return _DrawerRow(
          icon: 'settings',
          label: 'Settings',
          palette: p,
          config: config,
          onTap: () {
            store.closeDrawer();
            showExteraSettingsModal(context, store);
          },
        );
    }
  }

  Widget _buildDivider(ExteraPalette p) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
      color: p.divider.withValues(alpha: p.isDark ? 0.42 : 0.72),
    );
  }

  Widget _buildInlineAccountsSection(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final store = widget.store;
    final accounts = _resolvedAccounts();
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 220,
      standardMs: 150,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    return AnimatedSize(
      duration: duration,
      curve: curve,
      alignment: Alignment.topCenter,
      child: _accountsExpanded
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 4),
                for (final account in accounts)
                  _InlineAccountRow(
                    store: store,
                    account: account,
                    subtitle: _formatSecondaryHandle(
                      account.username,
                      account.phone,
                      config,
                    ),
                    palette: p,
                    config: config,
                    fontFamily: fontFamily,
                    onTap: () {
                      if (!account.isActive) {
                        store.switchAccount(account.index);
                      }
                      store.closeDrawer();
                    },
                  ),
                _AddAccountRow(
                  palette: p,
                  config: config,
                  fontFamily: fontFamily,
                  onAdd: () {
                    store.beginAddAccountFlow();
                  },
                  onManage: () {
                    store.closeDrawer();
                    showAccountSwitcherModal(context, store);
                  },
                ),
                _buildDivider(p),
              ],
            )
          : const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final config = store.config;
    final open = store.drawerOpen;

    if (open && !_wasOpen) {
      _wasOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.store.drawerOpen) {
          widget.store.loadAccounts();
          if (widget.store.session.selfId != 0) {
            widget.store.loadProfileInfo(widget.store.session.selfId);
          }
        }
      });
    } else if (!open && _wasOpen) {
      _wasOpen = false;
      _accountsExpanded = false;
    }

    final curve = ExteraMotion.curve(context, smooth: true);
    final duration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 240),
    );
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final self = store.session;
    final selfProfile = store.profileFor(self.selfId);
    final selfInitial = self.selfName.isNotEmpty
        ? String.fromCharCode(self.selfName.runes.first).toUpperCase()
        : 'T';
    final displayName = self.selfName.isNotEmpty ? self.selfName : 'Account';
    final secondaryLine = _formatSecondaryHandle(
          self.selfUsername,
          self.selfPhone,
          config,
        ) ??
        (config.hidePhoneNumber ? 'Phone hidden' : null);

    final Widget headerBlock = ValueListenableBuilder<int>(
      valueListenable: store.avatarNotifier(self.selfId),
      builder: (context, _, __) {
        final selfAvatar =
            store.avatarFor(self.selfId, hasAvatar: self.selfId != 0);
        final useBlurredHeader = config.drawerBlur &&
            selfAvatar != null &&
            PerformanceController.instance.policy.allowStaticBlur;
        final headerTitleColor = useBlurredHeader ? Colors.white : p.textPrimary;
        final headerSubColor = useBlurredHeader
            ? Colors.white.withValues(alpha: 0.76)
            : p.textSecondary;
        final headerIconColor = useBlurredHeader
            ? Colors.white.withValues(alpha: 0.88)
            : p.textSecondary;
        final headerHoverBg = useBlurredHeader
            ? Colors.white.withValues(alpha: 0.14)
            : p.hoverRow;

        return WindowDragArea(
          bridge: store.bridge,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 158.0),
            child: ClipRect(
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: useBlurredHeader
                        ? Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              Opacity(
                                opacity: p.isDark ? 0.46 : 0.42,
                                child: ImageFiltered(
                                  imageFilter: ui.ImageFilter.blur(
                                    sigmaX: 28,
                                    sigmaY: 28,
                                    tileMode: TileMode.clamp,
                                  ),
                                  child: Transform.scale(
                                    scale: 1.18,
                                    child: Image.memory(
                                      selfAvatar,
                                      cacheWidth: 256,
                                      fit: BoxFit.cover,
                                      filterQuality: FilterQuality.medium,
                                      gaplessPlayback: true,
                                      errorBuilder: (_, __, ___) =>
                                          ColoredBox(color: p.headerBg),
                                    ),
                                  ),
                                ),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: <Color>[
                                      Colors.black.withValues(alpha: 0.25),
                                      Colors.black.withValues(alpha: 0.60),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          )
                        : DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: <Color>[
                                  p.headerBg,
                                  Color.lerp(
                                    p.headerBg,
                                    p.accent,
                                    p.isDark ? 0.14 : 0.08,
                                  )!,
                                ],
                              ),
                              border: Border(
                                bottom: BorderSide(
                                  color: p.divider,
                                  width: 1.0,
                                ),
                              ),
                            ),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      22,
                      12,
                      14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () {
                                  store.closeDrawer();
                                  showPeerProfileModal(
                                    context,
                                    store,
                                    peerId: self.selfId,
                                  );
                                },
                                child: PeerAvatar(
                                  size: 56,
                                  colorIndex: self.selfColorIndex,
                                  initials: selfInitial,
                                  imageBytes: selfAvatar,
                                  avatarCorners: config.avatarCorners,
                                ),
                              ),
                            ),
                            const Spacer(),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        store.closeDrawer();
                                        showPeerProfileModal(
                                          context,
                                          store,
                                          peerId: self.selfId,
                                        );
                                      },
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Flexible(
                                                child: Text.rich(
                                                  TextSpan(
                                                    children:
                                                        buildAppleEmojiSpans(
                                                      displayName,
                                                      style: TextStyle(
                                                        color: headerTitleColor,
                                                        fontSize: 15.0,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        height: 1.2,
                                                        fontFamily: fontFamily,
                                                        fontFamilyFallback:
                                                            ExteraTypography
                                                                .fallbackChain,
                                                      ),
                                                    ),
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              PeerBadgesRow(
                                                store: store,
                                                peerId: self.selfId,
                                                peerTitle: displayName,
                                                size: 14.5,
                                                isVerified:
                                                    selfProfile?.isVerified ??
                                                        false,
                                                isPremium:
                                                    selfProfile?.isPremium ??
                                                        self.selfIsPremium,
                                                isScam:
                                                    selfProfile?.isScam ?? false,
                                                isFake:
                                                    selfProfile?.isFake ?? false,
                                                emojiStatusDocId: selfProfile
                                                        ?.emojiStatusDocId ??
                                                    0,
                                                emojiStatusKey:
                                                    _drawerStatusKey,
                                                onTapEmojiStatus: () {
                                                  final box = _drawerStatusKey
                                                      .currentContext
                                                      ?.findRenderObject()
                                                      as RenderBox?;
                                                  final anchor = box != null
                                                      ? box.localToGlobal(
                                                          Offset(
                                                            box.size.width *
                                                                0.5,
                                                            box.size.height,
                                                          ),
                                                        )
                                                      : const Offset(190, 120);
                                                  showEmojiStatusPicker(
                                                    context,
                                                    store,
                                                    anchorGlobal: anchor,
                                                    peerId: self.selfId,
                                                    currentDocId: selfProfile
                                                            ?.emojiStatusDocId ??
                                                        0,
                                                    currentCollectibleId:
                                                        selfProfile?.wornCollectibleFromStatus ==
                                                                true
                                                            ? selfProfile!
                                                                .wornCollectibleId
                                                            : store
                                                                .selfEmojiStatusCollectibleId,
                                                  );
                                                },
                                                color: useBlurredHeader
                                                    ? Colors.white
                                                    : p.accent,
                                              ),
                                            ],
                                          ),
                                          if (secondaryLine != null) ...<Widget>[
                                            const SizedBox(height: 2),
                                            Text(
                                              secondaryLine,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: headerSubColor,
                                                fontSize: 12.2,
                                                height: 1.2,
                                                fontFamily: fontFamily,
                                                fontFamilyFallback:
                                                    ExteraTypography
                                                        .fallbackChain,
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
                            const SizedBox(width: 4),
                            _HeaderChevronButton(
                              expanded: _accountsExpanded,
                              iconColor: headerIconColor,
                              hoverBg: headerHoverBg,
                              transitionMode: config.transitionMode,
                              onTap: _toggleAccountsExpanded,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    final archiveUnmuted = store.archiveUnmutedCount;
    final archiveUnread = store.archiveUnreadCount;
    final archiveBadgeCount =
        archiveUnmuted > 0 ? archiveUnmuted : archiveUnread;
    final archiveBadgeColor =
        archiveUnmuted > 0 ? p.unreadBadge : p.mutedBadge;

    final menuWidgets = <Widget>[];
    for (final item in config.drawerItems) {
      if (config.hiddenDrawerItems.contains(item)) {
        continue;
      }
      final row = _buildDrawerItem(context, item, p, config);
      if (row == null) {
        continue;
      }
      menuWidgets.add(row);
      if (item == DrawerMenuItemId.profile) {
        menuWidgets.add(_buildDivider(p));
      }
      if (item == DrawerMenuItemId.saved) {
        menuWidgets.add(
          _DrawerRow(
            icon: 'privacy',
            label: 'Secret Chats',
            palette: p,
            config: config,
            onTap: () {
              store.closeDrawer();
              showSecretChatsModal(context, store);
            },
          ),
        );
      }
    }

    final showGhostSwitch =
        !config.hiddenDrawerItems.contains(DrawerMenuItemId.ghostMode);

    return SelectionContainer.disabled(
      child: IgnorePointer(
        ignoring: !open,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: store.closeDrawer,
                child: AnimatedOpacity(
                  opacity: open ? 1.0 : 0.0,
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.45),
                  ),
                ),
              ),
            ),
            AnimatedPositioned(
              duration: duration,
              curve: curve,
              top: 0,
              bottom: 0,
              left: open ? 0.0 : -_drawerWidth,
              width: _drawerWidth,
              child: Container(
                decoration: BoxDecoration(
                  color: p.windowBg,
                  boxShadow: open
                      ? <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.30),
                            blurRadius: 24,
                            offset: const Offset(4, 0),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    headerBlock,
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        children: <Widget>[
                          _buildInlineAccountsSection(
                            context,
                            p,
                            config,
                            fontFamily,
                          ),
                          if (store.hasArchive && !config.hideArchiveFolder)
                            _DrawerRow(
                              icon: 'archive',
                              label: 'Archived Chats',
                              palette: p,
                              config: config,
                              trailing: archiveBadgeCount > 0
                                  ? Container(
                                      height: 20,
                                      constraints:
                                          const BoxConstraints(minWidth: 20),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: archiveBadgeColor,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        _formatArchiveCount(archiveBadgeCount),
                                        textHeightBehavior:
                                            const TextHeightBehavior(
                                          applyHeightToFirstAscent: false,
                                          applyHeightToLastDescent: false,
                                        ),
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    )
                                  : null,
                              onTap: () {
                                store.selectFolder(1, 0);
                                store.closeDrawer();
                              },
                            ),
                          ...menuWidgets,
                          _DrawerRow(
                            leading: const TonDiamondIcon(size: 20),
                            label: 'Wallet',
                            palette: p,
                            config: config,
                            onTap: () {
                              store.closeDrawer();
                              showWalletModal(context, store);
                            },
                          ),
                          _buildDivider(p),
                          _DrawerRow(
                            icon: 'moon',
                            label: 'Night Mode',
                            palette: p,
                            config: config,
                            active: p.isDark,
                            trailing: ExteraM3Switch(
                              palette: p,
                              value: p.isDark,
                              md3: config.md3Controls,
                              transitionMode: config.transitionMode,
                              onChanged: (_) => store.toggleNightMode(),
                            ),
                            onTap: store.toggleNightMode,
                          ),
                          if (showGhostSwitch)
                            _DrawerRow(
                              icon: 'ghost',
                              label: 'Ghost Mode',
                              palette: p,
                              config: config,
                              active: config.ayuGhostEnabled,
                              trailing: ExteraM3Switch(
                                palette: p,
                                value: config.ayuGhostEnabled,
                                md3: config.md3Controls,
                                transitionMode: config.transitionMode,
                                onChanged: (enabled) => store.updateConfig(
                                  (c) => c.copyWith(ayuGhostEnabled: enabled),
                                ),
                              ),
                              onTap: () => store.updateConfig(
                                (c) => c.copyWith(
                                  ayuGhostEnabled: !c.ayuGhostEnabled,
                                ),
                              ),
                            ),
                          _DrawerRow(
                            icon: 'check_double',
                            label: 'Read on Server',
                            palette: p,
                            config: config,
                            onTap: () {
                              store.closeDrawer();
                              store.markAllReadOnServer();
                            },
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                      child: Text(
                        'exteraGram Desktop 13.4.6',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 12.0,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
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
    );
  }
}

class _HeaderChevronButton extends StatefulWidget {
  const _HeaderChevronButton({
    required this.expanded,
    required this.iconColor,
    required this.hoverBg,
    required this.transitionMode,
    required this.onTap,
  });

  final bool expanded;
  final Color iconColor;
  final Color hoverBg;
  final TransitionMode transitionMode;
  final VoidCallback onTap;

  @override
  State<_HeaderChevronButton> createState() => _HeaderChevronButtonState();
}

class _HeaderChevronButtonState extends State<_HeaderChevronButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final duration = Material3Tokens.durationFor(
      widget.transitionMode,
      springMs: 210,
      standardMs: 150,
    );
    final curve = Material3Tokens.curveFor(widget.transitionMode);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Tooltip(
          message: widget.expanded ? 'Hide accounts' : 'Show accounts',
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _hovered ? widget.hoverBg : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.center,
            child: AnimatedRotation(
              turns: widget.expanded ? 0.5 : 0.0,
              duration: duration,
              curve: curve,
              child: SolarIcon(
                'arrow_down',
                size: 17,
                color: widget.iconColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineAccountRow extends StatefulWidget {
  const _InlineAccountRow({
    required this.store,
    required this.account,
    required this.subtitle,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final AccountEntryItem account;
  final String? subtitle;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_InlineAccountRow> createState() => _InlineAccountRowState();
}

class _InlineAccountRowState extends State<_InlineAccountRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final acc = widget.account;
    final avatarRadius = widget.config.avatarCorners >= 28.0
        ? 18.0
        : (widget.config.avatarCorners.clamp(0.0, 28.0) * 36.0 / 56.0);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        child: ExteraSpringTap(
          pressScale: 0.985,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  padding: EdgeInsets.all(acc.isActive ? 2.0 : 0.0),
                  decoration: acc.isActive
                      ? BoxDecoration(
                          borderRadius: BorderRadius.circular(avatarRadius),
                          border: Border.all(color: p.accent, width: 1.8),
                        )
                      : null,
                  alignment: Alignment.center,
                  child: PeerAvatar(
                    size: acc.isActive ? 26 : 30,
                    colorIndex: acc.colorIndex,
                    initials: acc.initials,
                    store: widget.store,
                    peerId: acc.userId,
                    hasAvatar: acc.hasAvatar,
                    avatarCorners: widget.config.avatarCorners,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text.rich(
                        TextSpan(
                          children: buildAppleEmojiSpans(
                            acc.name.isNotEmpty ? acc.name : 'Account',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.3,
                              fontWeight: acc.isActive
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              height: 1.18,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (widget.subtitle != null &&
                          widget.subtitle!.isNotEmpty)
                        Text(
                          widget.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 11.3,
                            height: 1.18,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                    ],
                  ),
                ),
                if (acc.unreadCount > 0) ...<Widget>[
                  const SizedBox(width: 6),
                  Container(
                    height: 18,
                    constraints: const BoxConstraints(minWidth: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 5.5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: acc.isActive ? p.accent : p.unreadBadge,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      !widget.config.disableNumberRounding &&
                              acc.unreadCount >= 1000000
                          ? '${(acc.unreadCount / 1000000).toStringAsFixed(1)}M'
                          : (acc.unreadCount >= 10000 &&
                                  !widget.config.disableNumberRounding
                              ? '${(acc.unreadCount / 1000).toStringAsFixed(1)}K'
                              : '${acc.unreadCount}'),
                      textHeightBehavior: const TextHeightBehavior(
                        applyHeightToFirstAscent: false,
                        applyHeightToLastDescent: false,
                      ),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ],
                if (acc.isActive) ...<Widget>[
                  const SizedBox(width: 6),
                  SolarIcon('check', size: 15, color: p.accent),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddAccountRow extends StatefulWidget {
  const _AddAccountRow({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onAdd,
    required this.onManage,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final VoidCallback onAdd;
  final VoidCallback onManage;

  @override
  State<_AddAccountRow> createState() => _AddAccountRowState();
}

class _AddAccountRowState extends State<_AddAccountRow> {
  bool _hovered = false;
  bool _manageHovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Row(
        children: <Widget>[
          Expanded(
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: ExteraSpringTap(
                pressScale: 0.985,
                onTap: widget.onAdd,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: _hovered ? p.hoverRow : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 34,
                        height: 34,
                        child: Center(
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: p.accent,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: const SolarIcon(
                              'add',
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Add Account',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.3,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _manageHovered = true),
            onExit: (_) => setState(() => _manageHovered = false),
            child: ExteraSpringTap(
              pressScale: 0.94,
              onTap: widget.onManage,
              child: Tooltip(
                message: 'Manage accounts',
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _manageHovered ? p.hoverRow : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon(
                    'account_switch',
                    size: 16,
                    color: _manageHovered ? p.iconPrimary : p.iconSecondary,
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

class _DrawerRow extends StatefulWidget {
  const _DrawerRow({
    this.icon,
    this.leading,
    required this.label,
    required this.palette,
    required this.config,
    required this.onTap,
    this.active = false,
    this.trailing,
  }) : assert(icon != null || leading != null);

  final String? icon;
  final Widget? leading;
  final String label;
  final ExteraPalette palette;
  final ExteraConfig config;
  final VoidCallback onTap;
  final bool active;
  final Widget? trailing;

  @override
  State<_DrawerRow> createState() => _DrawerRowState();
}

class _DrawerRowState extends State<_DrawerRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final curve = ExteraMotion.curve(context, smooth: true);
    final duration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 150),
    );
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final iconColor = widget.active
        ? p.accent
        : (_hovered ? p.iconPrimary : p.iconSecondary);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        child: ExteraSpringTap(
          pressScale: 0.985,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: duration,
            curve: curve,
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
              child: Row(
                children: <Widget>[
                  widget.leading != null
                      ? SizedBox(
                          width: 21,
                          height: 21,
                          child: Center(child: widget.leading!),
                        )
                      : SolarIcon(
                          widget.icon!,
                          size: 21,
                          color: iconColor,
                        ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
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
      ),
    );
  }
}

class TonDiamondIcon extends StatelessWidget {
  const TonDiamondIcon({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size * 0.91),
      painter: const _TonDiamondPainter(),
    );
  }
}

class _TonDiamondPainter extends CustomPainter {
  const _TonDiamondPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final topY = h * 0.06;
    final midY = h * 0.36;
    final botY = h * 0.96;

    final leftTop = Offset(w * 0.22, topY);
    final rightTop = Offset(w * 0.78, topY);
    final leftMid = Offset(w * 0.04, midY);
    final centerLeftMid = Offset(w * 0.34, midY);
    final centerRightMid = Offset(w * 0.66, midY);
    final rightMid = Offset(w * 0.96, midY);
    final topCenter = Offset(w * 0.50, topY);
    final bottomTip = Offset(w * 0.50, botY);

    final topLeftFacet = Path()
      ..moveTo(leftTop.dx, leftTop.dy)
      ..lineTo(topCenter.dx, topCenter.dy)
      ..lineTo(centerLeftMid.dx, centerLeftMid.dy)
      ..lineTo(leftMid.dx, leftMid.dy)
      ..close();
    final topCenterFacet = Path()
      ..moveTo(topCenter.dx, topCenter.dy)
      ..lineTo(centerRightMid.dx, centerRightMid.dy)
      ..lineTo(centerLeftMid.dx, centerLeftMid.dy)
      ..close();
    final topRightFacet = Path()
      ..moveTo(topCenter.dx, topCenter.dy)
      ..lineTo(rightTop.dx, rightTop.dy)
      ..lineTo(rightMid.dx, rightMid.dy)
      ..lineTo(centerRightMid.dx, centerRightMid.dy)
      ..close();
    final botLeftFacet = Path()
      ..moveTo(leftMid.dx, leftMid.dy)
      ..lineTo(centerLeftMid.dx, centerLeftMid.dy)
      ..lineTo(bottomTip.dx, bottomTip.dy)
      ..close();
    final botCenterFacet = Path()
      ..moveTo(centerLeftMid.dx, centerLeftMid.dy)
      ..lineTo(centerRightMid.dx, centerRightMid.dy)
      ..lineTo(bottomTip.dx, bottomTip.dy)
      ..close();
    final botRightFacet = Path()
      ..moveTo(centerRightMid.dx, centerRightMid.dy)
      ..lineTo(rightMid.dx, rightMid.dy)
      ..lineTo(bottomTip.dx, bottomTip.dy)
      ..close();

    canvas.drawPath(topLeftFacet, Paint()..color = const Color(0xFF42C2FF));
    canvas.drawPath(topCenterFacet, Paint()..color = const Color(0xFF66D1FF));
    canvas.drawPath(topRightFacet, Paint()..color = const Color(0xFF28B1F8));
    canvas.drawPath(botLeftFacet, Paint()..color = const Color(0xFF199CEB));
    canvas.drawPath(botCenterFacet, Paint()..color = const Color(0xFF2EB7FA));
    canvas.drawPath(botRightFacet, Paint()..color = const Color(0xFF0088D8));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
