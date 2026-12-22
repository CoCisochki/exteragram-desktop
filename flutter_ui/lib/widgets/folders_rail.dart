import 'dart:async';

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'animated_custom_emoji.dart';
import 'apple_emoji_atlas.dart';
import 'csd_window_frame.dart';
import 'extera_m3_controls.dart';
import 'extera_settings_modal.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

double _tabRadiusForStyle(TabStyle style) {
  return switch (style) {
    TabStyle.rounded => 14.0,
    TabStyle.chips => 10.0,
    TabStyle.pills => 28.0,
    TabStyle.textOnly => 10.0,
    TabStyle.defaultStyle => 8.0,
  };
}

class FoldersRail extends StatefulWidget {
  const FoldersRail({
    super.key,
    required this.store,
  });

  final ChatStore store;

  @override
  State<FoldersRail> createState() => _FoldersRailState();
}

class _FoldersRailState extends State<FoldersRail> {
  bool _autoSelectScheduled = false;

  @override
  void initState() {
    super.initState();
    _maybeAutoSelectFirstVisible();
  }

  List<FolderItem> _buildVisibleFolders(ExteraConfig config) {
    final store = widget.store;
    final result = <FolderItem>[];
    for (final f in store.folders) {
      if (f.kind == 1) {
        continue;
      }
      if (f.kind == 0 && config.hideAllChats) {
        continue;
      }
      result.add(f);
    }

    final showArchive = store.hasArchive &&
        (!config.hideArchiveFolder || store.activeFolderKind == 1);
    if (showArchive) {
      final total = store.archiveUnreadCount > 0 ? store.archiveUnreadCount : 0;
      final unmuted = store.archiveUnmutedCount.clamp(0, total);
      final muted = (total - unmuted).clamp(0, total);
      result.add(
        FolderItem(
          kind: 1,
          filterId: 0,
          title: 'Archive',
          icon: 'archive',
          unreadCount: total,
          unmutedUnreadCount: unmuted,
          mutedUnreadCount: muted,
        ),
      );
    }
    return result;
  }

  int _findActiveIndex(List<FolderItem> visibleFolders) {
    final store = widget.store;
    for (var i = 0; i < visibleFolders.length; i++) {
      final f = visibleFolders[i];
      final effectiveFilterId = f.kind == 1 ? 0 : f.filterId;
      if (f.kind == store.activeFolderKind &&
          effectiveFilterId == store.activeFilterId) {
        return i;
      }
    }
    return -1;
  }

  void _maybeAutoSelectFirstVisible() {
    final store = widget.store;
    final config = store.config;
    if (!config.hideAllChats || _autoSelectScheduled) {
      return;
    }
    final visibleFolders = _buildVisibleFolders(config);
    if (visibleFolders.isEmpty || _findActiveIndex(visibleFolders) >= 0) {
      return;
    }
    _autoSelectScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoSelectScheduled = false;
      if (!mounted) {
        return;
      }
      final curStore = widget.store;
      if (!curStore.config.hideAllChats) {
        return;
      }
      final curVisible = _buildVisibleFolders(curStore.config);
      if (curVisible.isEmpty || _findActiveIndex(curVisible) >= 0) {
        return;
      }
      final first = curVisible.first;
      curStore.selectFolder(first.kind, first.kind == 1 ? 0 : first.filterId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final config = store.config;
    final visibleFolders = _buildVisibleFolders(config);
    final itemHeight = switch (config.tabIcons) {
      TabIconsMode.iconsAndTitles => 62.0,
      TabIconsMode.iconsOnly => 52.0,
      TabIconsMode.titlesOnly => 46.0,
    };
    const verticalGap = 2.0;
    final rowStride = itemHeight + verticalGap * 2;
    final activeIndex = _findActiveIndex(visibleFolders);
    if (config.hideAllChats && activeIndex < 0 && visibleFolders.isNotEmpty) {
      _maybeAutoSelectFirstVisible();
    }
    Color? activePillColor;
    if (activeIndex >= 0 && config.tabStyle != TabStyle.textOnly) {
      final activeFolder = visibleFolders[activeIndex];
      final tagColor = activeFolder.colorIndex >= 0
          ? ExteraTokens.peerColor(activeFolder.colorIndex)
          : null;
      final baseActiveColor = config.tabStyle == TabStyle.pills
          ? p.accent.withValues(alpha: p.isDark ? 0.22 : 0.16)
          : p.railActiveBg;
      activePillColor = tagColor != null
          ? Color.alphaBlend(
              tagColor.withValues(alpha: p.isDark ? 0.18 : 0.14),
              baseActiveColor,
            )
          : baseActiveColor;
    }
    final tabRadius = _tabRadiusForStyle(config.tabStyle);

    return SelectionContainer.disabled(
      child: Container(
        width: ExteraTokens.railWidth,
        decoration: BoxDecoration(
          color: p.railBg,
          border: config.dividerStyle == DividerStyle.line
              ? Border(right: BorderSide(color: p.divider))
              : null,
        ),
        child: Column(
          children: <Widget>[
            SizedBox(
              width: ExteraTokens.railWidth,
              height: ExteraTokens.topBarHeight,
              child: WindowDragArea(
                bridge: store.bridge,
                child: Center(
                  child: _MenuHamburgerButton(
                    palette: p,
                    config: config,
                    onTap: store.toggleDrawer,
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 2, bottom: 10),
                child: Stack(
                  children: <Widget>[
                    if (activeIndex >= 0 && activePillColor != null)
                      AnimatedPositioned(
                        duration: ExteraMotion.duration(
                          context,
                          const Duration(milliseconds: 240),
                        ),
                        curve: ExteraSprings.snappy,
                        top: activeIndex * rowStride + verticalGap,
                        left: 6.0,
                        right: 6.0,
                        height: itemHeight,
                        child: AnimatedContainer(
                          duration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 180),
                          ),
                          curve: ExteraSprings.snappy,
                          decoration: BoxDecoration(
                            color: activePillColor,
                            borderRadius: BorderRadius.circular(tabRadius),
                            border: config.tabStyle == TabStyle.chips
                                ? Border.all(
                                    color: p.accent.withValues(alpha: 0.42),
                                    width: 1.0,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    Column(
                      children: <Widget>[
                        for (var i = 0; i < visibleFolders.length; i++)
                          _FolderItemButton(
                            key: ValueKey<String>(
                              '${visibleFolders[i].kind}:${visibleFolders[i].kind == 1 ? 0 : visibleFolders[i].filterId}',
                            ),
                            store: store,
                            palette: p,
                            config: config,
                            folder: visibleFolders[i],
                            active: i == activeIndex,
                            activePillColor:
                                i == activeIndex ? activePillColor : null,
                            onTap: () => store.selectFolder(
                              visibleFolders[i].kind,
                              visibleFolders[i].kind == 1
                                  ? 0
                                  : visibleFolders[i].filterId,
                            ),
                          ),
                        _EditFoldersButton(
                          palette: p,
                          config: config,
                          onTap: () => showExteraSettingsModal(
                            context,
                            store,
                            initialPage: 'folders',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (store.passcodeState.hasPasscode)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
                child: _RailLockButton(
                  palette: p,
                  onTap: store.lockPasscode,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MenuHamburgerButton extends StatefulWidget {
  const _MenuHamburgerButton({
    required this.palette,
    required this.config,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final VoidCallback onTap;

  @override
  State<_MenuHamburgerButton> createState() => _MenuHamburgerButtonState();
}

class _MenuHamburgerButtonState extends State<_MenuHamburgerButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final duration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 160),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: 'Menu',
        child: ExteraSpringTap(
          pressScale: 0.92,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: duration,
            curve: ExteraSprings.snappy,
            width: 44,
            height: 40,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              'menu',
              size: 22,
              color: _hovered ? p.iconPrimary : p.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _FolderItemButton extends StatefulWidget {
  const _FolderItemButton({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.folder,
    required this.active,
    this.activePillColor,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final FolderItem folder;
  final bool active;
  final Color? activePillColor;
  final VoidCallback onTap;

  @override
  State<_FolderItemButton> createState() => _FolderItemButtonState();
}

class _FolderItemButtonState extends State<_FolderItemButton> {
  bool _hovered = false;

  Future<bool> _waitForFolderSnapshot(
    ChatStore store,
    List<DialogItem> prevDialogs,
  ) async {
    final completer = Completer<bool>();
    late final VoidCallback listener;
    Timer? timer;

    void finish(bool loaded) {
      if (completer.isCompleted) {
        return;
      }
      timer?.cancel();
      store.dialogsTick.removeListener(listener);
      completer.complete(loaded);
    }

    listener = () {
      if (!identical(store.dialogs, prevDialogs)) {
        finish(true);
      }
    };
    store.dialogsTick.addListener(listener);
    timer = Timer(const Duration(seconds: 3), () => finish(false));
    return completer.future;
  }

  Future<void> _openContextMenu(BuildContext context, Offset globalPos) async {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final f = widget.folder;
    final isCustom = f.kind != 0 && f.kind != 1 && f.filterId > 0;
    const menuWidth = 200.0;

    final options = <({String value, String label, bool selected, String? icon})>[
      (
        value: 'edit',
        label: isCustom ? 'Edit Folder' : 'Edit Folders',
        selected: false,
        icon: 'edit',
      ),
      const (
        value: 'mark_read',
        label: 'Mark All Read',
        selected: false,
        icon: 'check_double',
      ),
      if (isCustom)
        const (
          value: 'delete',
          label: 'Delete Folder',
          selected: false,
          icon: 'delete',
        ),
    ];

    final choice = await showExteraGlassMenu<String>(
      context: context,
      anchorGlobal: Offset(globalPos.dx + menuWidth, globalPos.dy),
      palette: p,
      surfaceStyle: cfg.glassSurfaceStyle,
      outlineStyle: cfg.glassOutlineStyle,
      menuStyle: cfg.messageMenuStyle,
      fontFamily: ff,
      width: menuWidth,
      options: options,
    );
    if (!context.mounted || choice == null) {
      return;
    }
    switch (choice) {
      case 'edit':
        await showExteraSettingsModal(
          context,
          widget.store,
          initialPage: 'folders',
        );
        break;
      case 'mark_read':
        final targetKind = f.kind;
        final targetFilterId = f.kind == 1 ? 0 : f.filterId;
        final store = widget.store;
        if (!widget.active) {
          final prevDialogs = store.dialogs;
          final loadedFuture = _waitForFolderSnapshot(store, prevDialogs);
          store.selectFolder(targetKind, targetFilterId);
          final loaded = await loadedFuture;
          if (!context.mounted) {
            return;
          }
          if (!loaded ||
              store.activeFolderKind != targetKind ||
              store.activeFilterId != targetFilterId) {
            store.showToast('Unable to load folder chats');
            return;
          }
        }
        final unreadPeerIds = store.dialogs
            .where((d) => d.unreadCount > 0)
            .map((d) => d.peerId)
            .toList(growable: false);
        for (final peerId in unreadPeerIds) {
          store.bridge.markPeerReadExplicit(peerId);
        }
        store.showToast(
          unreadPeerIds.isEmpty
              ? 'No unread chats'
              : 'Marked ${unreadPeerIds.length} ${unreadPeerIds.length == 1 ? 'chat' : 'chats'} as read',
        );
        break;
      case 'delete':
        final confirmed = await showExteraConfirmDialog(
          context,
          palette: p,
          config: cfg,
          fontFamily: ff,
          title: 'Delete Folder',
          message:
              'Delete "${f.title}"? Chats inside this folder will not be deleted.',
          confirmLabel: 'Delete',
          destructive: true,
        );
        if (confirmed) {
          widget.store.deleteFolder(f.filterId);
          widget.store.showToast('Folder deleted');
        }
        break;
    }
  }

  ({int count, Color color}) _resolveBadge(ExteraPalette p) {
    final mode = widget.config.tabCounterMode;
    if (mode == TabCounterMode.hidden) {
      return (count: 0, color: Colors.transparent);
    }
    final total = widget.folder.unreadCount;
    final unmuted = widget.folder.unmutedUnreadCount;
    final muted = widget.folder.mutedUnreadCount;
    if (mode == TabCounterMode.unmuted) {
      return unmuted > 0
          ? (count: unmuted, color: p.unreadBadge)
          : (count: 0, color: Colors.transparent);
    }
    if (unmuted > 0) {
      final resolved = total > 0 ? total : unmuted;
      return (count: resolved, color: p.unreadBadge);
    }
    if (muted > 0) {
      return (count: muted, color: p.mutedBadge);
    }
    if (total > 0) {
      return (count: total, color: p.mutedBadge);
    }
    return (count: 0, color: Colors.transparent);
  }

  static const Set<String> _kFilterIcons = <String>{
    'filter_airplane',
    'filter_all',
    'filter_book',
    'filter_bots',
    'filter_cat',
    'filter_channels',
    'filter_crown',
    'filter_custom',
    'filter_favorite',
    'filter_flower',
    'filter_game',
    'filter_group',
    'filter_home',
    'filter_light',
    'filter_like',
    'filter_love',
    'filter_mask',
    'filter_money',
    'filter_note',
    'filter_palette',
    'filter_party',
    'filter_private',
    'filter_sport',
    'filter_study',
    'filter_trade',
    'filter_travel',
    'filter_unmuted',
    'filter_unread',
    'filter_work',
  };

  String _formatBadge(int count) {
    if (!widget.config.disableNumberRounding && count >= 10000) {
      if (count >= 1000000) {
        final m = (count / 1000000.0).toStringAsFixed(1);
        return '${m.endsWith('.0') ? m.substring(0, m.length - 2) : m}M';
      }
      final k = (count / 1000.0).toStringAsFixed(1);
      return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k}K';
    }
    return '$count';
  }

  double _itemHeight(TabIconsMode mode) {
    switch (mode) {
      case TabIconsMode.iconsAndTitles:
        return 62.0;
      case TabIconsMode.iconsOnly:
        return 52.0;
      case TabIconsMode.titlesOnly:
        return 46.0;
    }
  }

  static const Map<String, String> _kFolderIconAliases = <String, String>{
    'filter_setup': 'settings',
    'settings': 'settings',
    'filter_groups': 'filter_group',
    'filter': 'filter',
    'folder': 'folder',
    'archive': 'archive',
    '📁': 'filter_custom',
    '👤': 'filter_private',
    '👥': 'filter_group',
    '📢': 'filter_channels',
    '🤖': 'filter_bots',
    '✅': 'filter_unread',
    '🔔': 'filter_unmuted',
    '⭐': 'filter_favorite',
    '❤': 'filter_love',
    '👌': 'filter_like',
    '💼': 'filter_work',
    '🎓': 'filter_study',
    '🏠': 'filter_home',
    '🎮': 'filter_game',
    '✈': 'filter_travel',
    '💰': 'filter_money',
    '🎵': 'filter_note',
    '📕': 'filter_book',
    '🐱': 'filter_cat',
    '👑': 'filter_crown',
    '🌹': 'filter_flower',
    '💡': 'filter_light',
    '🎭': 'filter_mask',
    '🎨': 'filter_palette',
    '🍸': 'filter_party',
    '⚽': 'filter_sport',
    '📈': 'filter_trade',
    '🛫': 'filter_airplane',
    '💬': 'filter_all',
    '⚙': 'settings',
    '🛠': 'settings',
  };

  String _resolveIconName(bool active) {
    if (widget.folder.kind == 0) {
      return active ? 'all_chats_active' : 'all_chats';
    }
    if (widget.folder.kind == 1) {
      return 'archive';
    }
    var emojiRaw = widget.folder.iconEmoji.trim();
    if (emojiRaw.isEmpty && widget.folder.filterId > 0) {
      for (final detail in widget.store.foldersDetail) {
        if (detail.id == widget.folder.filterId &&
            detail.iconEmoji.trim().isNotEmpty) {
          emojiRaw = detail.iconEmoji.trim();
          break;
        }
      }
    }
    if (emojiRaw.isNotEmpty) {
      final cleanEmoji = emojiRaw.replaceAll('\uFE0F', '');
      final emojiAlias =
          _kFolderIconAliases[emojiRaw] ?? _kFolderIconAliases[cleanEmoji];
      if (emojiAlias != null) {
        return emojiAlias;
      }
    }
    final raw = widget.folder.icon.trim();
    if (raw == 'filter_setup' || raw == 'settings') {
      return 'settings';
    }
    final clean = raw.replaceAll('\uFE0F', '');
    final alias = _kFolderIconAliases[raw] ?? _kFolderIconAliases[clean];
    if (alias != null) {
      return alias;
    }
    if (raw.startsWith('filter_') && _kFilterIcons.contains(raw)) {
      return raw;
    }
    return 'filter_custom';
  }

  Widget _buildBadgePill({
    required int count,
    required Color badgeColor,
    required Color cutoutColor,
    required String fontFamily,
  }) {
    const pillHeight = 16.0;
    return Container(
      padding: const EdgeInsets.all(2.0),
      decoration: BoxDecoration(
        color: cutoutColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Container(
        height: pillHeight,
        constraints: const BoxConstraints(minWidth: pillHeight),
        padding: const EdgeInsets.symmetric(horizontal: 4.0),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: badgeColor,
          borderRadius: BorderRadius.circular(pillHeight / 2),
        ),
        child: Text(
          _formatBadge(count),
          textHeightBehavior: const TextHeightBehavior(
            applyHeightToFirstAscent: false,
            applyHeightToLastDescent: false,
          ),
          style: TextStyle(
            color: Colors.white,
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            height: 1.0,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final tabMode = config.tabIcons;
    final active = widget.active;
    final curve = Material3Tokens.curveFor(config.transitionMode);
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 180,
      standardMs: 130,
    );

    final tagColor = widget.folder.colorIndex >= 0
        ? ExteraTokens.peerColor(widget.folder.colorIndex)
        : null;
    final fg = active ? p.accent : (_hovered ? p.iconPrimary : p.iconSecondary);
    final baseBg = _hovered && !active ? p.hoverRow : Colors.transparent;
    final bg = tagColor != null && !active
        ? Color.alphaBlend(
            tagColor.withValues(alpha: _hovered ? 0.08 : 0.04),
            baseBg,
          )
        : baseBg;
    final cutoutBase = active
        ? (widget.activePillColor ??
            (tagColor != null
                ? Color.alphaBlend(
                    tagColor.withValues(alpha: p.isDark ? 0.18 : 0.14),
                    p.railActiveBg,
                  )
                : p.railActiveBg))
        : bg;
    final cutoutColor = Color.alphaBlend(cutoutBase, p.railBg);
    final iconName = _resolveIconName(active);
    final badge = _resolveBadge(p);
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    Widget buildLabel(TextStyle labelStyle, double emojiSize) {
      final title = widget.folder.title;
      final entities = widget.folder.titleEntities
          .where(
            (e) =>
                (e.type == 'custom_emoji' || e.type == 'customEmoji') &&
                parseUint64Id(e.data) != 0 &&
                e.length > 0 &&
                e.offset >= 0 &&
                e.offset < title.length,
          )
          .toList(growable: false)
        ..sort((a, b) => a.offset.compareTo(b.offset));

      if (entities.isEmpty) {
        return Text.rich(
          TextSpan(
            children: buildAppleEmojiSpans(
              title,
              style: labelStyle,
              emojiSize: emojiSize,
            ),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        );
      }

      final animateCe = widget.store.coreSettings
          .isAnimationEnabled(PowerSavingBits.emojiChat);
      final spans = <InlineSpan>[];
      var cursor = 0;
      for (final entity in entities) {
        final start = entity.offset.clamp(0, title.length);
        final end = (entity.offset + entity.length).clamp(start, title.length);
        if (start < cursor || end <= start) {
          continue;
        }
        if (start > cursor) {
          spans.addAll(
            buildAppleEmojiSpans(
              title.substring(cursor, start),
              style: labelStyle,
              emojiSize: emojiSize,
            ),
          );
        }
        final docId = parseUint64Id(entity.data);
        final fallback = title.substring(start, end);
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: AnimatedCustomEmoji(
                store: widget.store,
                docId: docId,
                fallbackEmoji: fallback,
                size: emojiSize,
                animate: animateCe,
                color: labelStyle.color,
              ),
            ),
          ),
        );
        cursor = end;
      }
      if (cursor < title.length) {
        spans.addAll(
          buildAppleEmojiSpans(
            title.substring(cursor),
            style: labelStyle,
            emojiSize: emojiSize,
          ),
        );
      }
      if (spans.isEmpty) {
        return Text.rich(
          TextSpan(
            children: buildAppleEmojiSpans(
              title,
              style: labelStyle,
              emojiSize: emojiSize,
            ),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        );
      }
      return Text.rich(
        TextSpan(style: labelStyle, children: spans),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
      );
    }

    final iconWithBadge = SolarIcon(iconName, size: 26, color: fg);

    Widget content;
    switch (tabMode) {
      case TabIconsMode.iconsAndTitles:
        content = Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            iconWithBadge,
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: buildLabel(
                TextStyle(
                  color: fg,
                  fontSize: 11.0,
                  height: 1.15,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
                13.0,
              ),
            ),
          ],
        );
      case TabIconsMode.iconsOnly:
        content = iconWithBadge;
      case TabIconsMode.titlesOnly:
        content = Padding(
          padding: EdgeInsets.fromLTRB(
            5,
            badge.count > 0 ? 10 : 0,
            5,
            0,
          ),
          child: buildLabel(
            TextStyle(
              color: fg,
              fontSize: 11.5,
              height: 1.15,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
            13.5,
          ),
        );
    }

    Widget buttonBody = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: ExteraSpringTap(
          pressScale: 0.94,
          onTap: widget.onTap,
          onSecondaryTapUp: (details) =>
              _openContextMenu(context, details.globalPosition),
          child: AnimatedContainer(
            duration: duration,
            curve: curve,
            width: double.infinity,
            height: _itemHeight(tabMode),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(_tabRadiusForStyle(config.tabStyle)),
              border: (config.tabStyle == TabStyle.chips && _hovered && !active)
                  ? Border.all(color: p.divider, width: 0.8)
                  : null,
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                if (config.tabStyle == TabStyle.textOnly && active)
                  Positioned(
                    left: 2,
                    top: 10,
                    bottom: 10,
                    child: Container(
                      width: 3,
                      decoration: BoxDecoration(
                        color: tagColor ?? p.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                Center(child: content),
                if (tagColor != null)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: tagColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                if (badge.count > 0)
                  Positioned(
                    top: tabMode == TabIconsMode.titlesOnly ? 2 : 4,
                    right: tabMode == TabIconsMode.titlesOnly ? 2 : 3,
                    child: ExteraBouncePop(
                      triggerKey: badge.count,
                      child: _buildBadgePill(
                        count: badge.count,
                        badgeColor: badge.color,
                        cutoutColor: cutoutColor,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    if (tabMode == TabIconsMode.iconsOnly) {
      buttonBody = Tooltip(
        message: widget.folder.title,
        child: buttonBody,
      );
    }

    return buttonBody;
  }
}

class _EditFoldersButton extends StatefulWidget {
  const _EditFoldersButton({
    required this.palette,
    required this.config,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final VoidCallback onTap;

  @override
  State<_EditFoldersButton> createState() => _EditFoldersButtonState();
}

class _EditFoldersButtonState extends State<_EditFoldersButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final tabMode = config.tabIcons;
    final curve = ExteraSprings.snappy;
    final duration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 180),
    );
    final fg = _hovered ? p.iconPrimary : p.iconSecondary;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final double height = switch (tabMode) {
      TabIconsMode.iconsAndTitles => 58.0,
      TabIconsMode.iconsOnly => 50.0,
      TabIconsMode.titlesOnly => 42.0,
    };

    final Widget inner = switch (tabMode) {
      TabIconsMode.iconsAndTitles => Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SolarIcon('edit', size: 22, color: fg),
            const SizedBox(height: 4),
            Text(
              'Edit',
              style: TextStyle(
                color: fg,
                fontSize: 11.0,
                height: 1.15,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      TabIconsMode.iconsOnly => SolarIcon('edit', size: 22, color: fg),
      TabIconsMode.titlesOnly => Text(
          'Edit',
          style: TextStyle(
            color: fg,
            fontSize: 11.5,
            height: 1.15,
            fontWeight: FontWeight.w500,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
    };

    Widget body = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: ExteraSpringTap(
          pressScale: 0.94,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: duration,
            curve: curve,
            height: height,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius:
                  BorderRadius.circular(_tabRadiusForStyle(config.tabStyle)),
            ),
            child: Center(child: inner),
          ),
        ),
      ),
    );

    if (tabMode == TabIconsMode.iconsOnly) {
      body = Tooltip(
        message: 'Edit folders',
        child: body,
      );
    }

    return body;
  }
}

class _RailLockButton extends StatefulWidget {
  const _RailLockButton({
    required this.palette,
    required this.onTap,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_RailLockButton> createState() => _RailLockButtonState();
}

class _RailLockButtonState extends State<_RailLockButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: 'Lock with passcode',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: ExteraSpringTap(
          pressScale: 0.92,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 40,
            width: double.infinity,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: SolarIcon(
                'privacy',
                size: 20,
                color: _hovered ? p.accent : p.iconSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
