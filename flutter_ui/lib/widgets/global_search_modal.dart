import 'dart:async';

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

const List<({String id, String label, String icon})> _kSearchTabs =
    <({String id, String label, String icon})>[
  (id: 'all', label: 'All', icon: 'search'),
  (id: 'photos', label: 'Photos', icon: 'photo'),
  (id: 'videos', label: 'Videos', icon: 'video'),
  (id: 'files', label: 'Files', icon: 'file'),
  (id: 'links', label: 'Links', icon: 'link'),
  (id: 'music', label: 'Music', icon: 'play'),
  (id: 'voice', label: 'Voice', icon: 'mic'),
];

const List<String> _kMonths = <String>[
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

String _twoDigits(int n) => n < 10 ? '0$n' : '$n';

String _formatShortDate(int unixSeconds) {
  if (unixSeconds <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
  final now = DateTime.now();
  if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
    return '${_twoDigits(dt.hour)}:${_twoDigits(dt.minute)}';
  }
  final month = _kMonths[dt.month - 1];
  if (dt.year == now.year) {
    return '$month ${dt.day}';
  }
  return '$month ${dt.day}, ${dt.year}';
}

String _mediaBadgeLabel(String mediaType) {
  switch (mediaType.trim().toLowerCase()) {
    case 'photo':
    case 'photos':
      return 'Photo';
    case 'video':
    case 'videos':
      return 'Video';
    case 'file':
    case 'files':
    case 'document':
      return 'File';
    case 'link':
    case 'links':
    case 'webpage':
      return 'Link';
    case 'music':
    case 'audio':
      return 'Audio';
    case 'voice':
      return 'Voice';
    case 'round':
    case 'video_note':
      return 'Video Note';
    case 'gif':
    case 'animation':
      return 'GIF';
    case 'sticker':
    case 'sticker_webp':
    case 'sticker_tgs':
    case 'sticker_webm':
      return 'Sticker';
    case 'poll':
      return 'Poll';
    default:
      final cleaned = mediaType.trim();
      if (cleaned.isEmpty || cleaned == 'none') {
        return '';
      }
      return cleaned[0].toUpperCase() + cleaned.substring(1);
  }
}

Future<void> showGlobalSearchModal(
  BuildContext context,
  ChatStore store, {
  String initialQuery = '',
  String initialTab = 'all',
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _GlobalSearchDialog(
      store: store,
      initialQuery: initialQuery,
      initialTab: initialTab,
    ),
  );
}

class _GlobalSearchDialog extends StatefulWidget {
  const _GlobalSearchDialog({
    required this.store,
    required this.initialQuery,
    required this.initialTab,
  });

  final ChatStore store;
  final String initialQuery;
  final String initialTab;

  @override
  State<_GlobalSearchDialog> createState() => _GlobalSearchDialogState();
}

class _GlobalSearchDialogState extends State<_GlobalSearchDialog> {
  late final TextEditingController _controller;
  late String _tab;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _tab = _kSearchTabs.any((t) => t.id == widget.initialTab)
        ? widget.initialTab
        : 'all';
    _controller = TextEditingController(text: widget.initialQuery);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (_tab != 'all' || _controller.text.trim().isNotEmpty) {
        widget.store.globalSearchTabbed(_tab, _controller.text);
      } else {
        widget.store.clearGlobalSearchTabbed();
      }
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String text) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) {
        return;
      }
      widget.store.globalSearchTabbed(_tab, text);
    });
  }

  void _onSubmitted(String text) {
    _debounceTimer?.cancel();
    widget.store.globalSearchTabbed(_tab, text);
  }

  void _selectTab(String nextTab) {
    if (_tab == nextTab) {
      return;
    }
    _debounceTimer?.cancel();
    setState(() => _tab = nextTab);
    widget.store.globalSearchTabbed(nextTab, _controller.text);
  }

  void _clearQuery() {
    _debounceTimer?.cancel();
    _controller.clear();
    widget.store.globalSearchTabbed(_tab, '');
  }

  String _activeTabIcon() {
    for (final t in _kSearchTabs) {
      if (t.id == _tab) {
        return t.icon;
      }
    }
    return 'search';
  }

  Widget _buildTabBar(ExteraPalette p, String fontFamily) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < _kSearchTabs.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 5),
            _SearchTabPill(
              palette: p,
              fontFamily: fontFamily,
              label: _kSearchTabs[i].label,
              icon: _kSearchTabs[i].icon,
              selected: _tab == _kSearchTabs[i].id,
              onTap: () => _selectTab(_kSearchTabs[i].id),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyOrStatus({
    required ExteraPalette p,
    required String fontFamily,
    required String icon,
    required String message,
    Color? iconColor,
    Color? textColor,
    Widget? action,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: p.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Center(
                child: SolarIcon(
                  icon,
                  size: 23,
                  color: iconColor ?? p.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textColor ?? p.textSecondary,
                fontSize: 13.4,
                height: 1.35,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            if (action != null) ...<Widget>[
              const SizedBox(height: 14),
              action,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResults(
    ChatStore store,
    ExteraPalette p,
    String fontFamily,
    double avatarCorners,
    double cardRadius,
    bool useM3Loader,
  ) {
    final items = store.globalSearchTabbedItems;
    final loading = store.globalSearchLoading;
    final hasMore = store.globalSearchHasMore;
    final error = store.globalSearchError.trim();

    if (loading && items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExteraM3Loader(
              color: p.accent,
              size: 30,
              enabled: useM3Loader,
            ),
            const SizedBox(height: 12),
            Text(
              'Searching...',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 13.0,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      );
    }

    if (error.isNotEmpty && items.isEmpty) {
      return _buildEmptyOrStatus(
        p: p,
        fontFamily: fontFamily,
        icon: 'info',
        iconColor: p.danger,
        textColor: p.danger,
        message: error,
        action: ExteraTonalButton(
          palette: p,
          fontFamily: fontFamily,
          label: 'Retry',
          expanded: false,
          height: 36,
          onTap: () => store.globalSearchTabbed(_tab, _controller.text),
        ),
      );
    }

    if (items.isEmpty) {
      final isInitialPrompt =
          _tab == 'all' && _controller.text.trim().isEmpty;
      return _buildEmptyOrStatus(
        p: p,
        fontFamily: fontFamily,
        icon: _activeTabIcon(),
        message: isInitialPrompt
            ? 'Type to search messages across all chats'
            : 'No results found',
      );
    }

    final dividerColor = p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72);
    final showFooter = hasMore || loading || error.isNotEmpty;
    final totalCount = items.length + (showFooter ? 1 : 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Container(
        decoration: BoxDecoration(
          color: p.settingsCard,
          borderRadius: BorderRadius.circular(cardRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListView.builder(
          padding: EdgeInsets.zero,
          itemCount: totalCount,
          itemBuilder: (context, index) {
            if (index >= items.length) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (error.isNotEmpty) ...<Widget>[
                      Text(
                        error,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.danger,
                          fontSize: 12.4,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (hasMore)
                      ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        label: loading ? 'Loading...' : 'Load More',
                        height: 38,
                        onTap: loading
                            ? null
                            : () => store.globalSearchTabbed(
                                  _tab,
                                  _controller.text,
                                  loadMore: true,
                                ),
                      )
                    else if (loading)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 22,
                            enabled: useM3Loader,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }

            final item = items[index];
            final showDivider = index < items.length - 1;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _GlobalSearchResultRow(
                  store: store,
                  palette: p,
                  fontFamily: fontFamily,
                  item: item,
                  avatarCorners: avatarCorners,
                  onTap: () {
                    if (item.msgId != 0) {
                      store.jumpToMessage(item.peerId, item.msgId);
                    } else if (item.peerId != 0) {
                      store.openChat(item.peerId);
                    }
                    Navigator.of(context).pop();
                  },
                ),
                if (showDivider)
                  Padding(
                    padding: const EdgeInsets.only(left: 64),
                    child: ColoredBox(
                      color: dividerColor,
                      child: const SizedBox(
                        width: double.infinity,
                        height: 0.75,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final cfg = store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final cardRadius = cfg.sectionRadius.clamp(14.0, 22.0);

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Global Search',
          fontFamily: fontFamily,
          width: 620,
          maxHeight: 680,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: ExteraTextField(
                  controller: _controller,
                  palette: p,
                  fontFamily: fontFamily,
                  prefixIcon: 'search',
                  hintText: 'Search messages',
                  autofocus: true,
                  onChanged: _onQueryChanged,
                  onSubmitted: _onSubmitted,
                  trailing: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _controller,
                    builder: (_, value, __) {
                      if (value.text.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _clearQuery,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: SolarIcon(
                              'close',
                              size: 15,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              _buildTabBar(p, fontFamily),
              const SizedBox(height: 10),
              Expanded(
                child: _buildResults(
                  store,
                  p,
                  fontFamily,
                  cfg.avatarCorners,
                  cardRadius,
                  cfg.newLoadingStyle,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SearchTabPill extends StatefulWidget {
  const _SearchTabPill({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String label;
  final String icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SearchTabPill> createState() => _SearchTabPillState();
}

class _SearchTabPillState extends State<_SearchTabPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.selected
        ? p.accent
        : _hovered
            ? (p.isDark
                ? Colors.white.withValues(alpha: 0.09)
                : Colors.black.withValues(alpha: 0.08))
            : (p.isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.05));
    final fg = widget.selected ? p.onAccent : p.textSecondary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 13.5, color: fg),
              const SizedBox(width: 5),
              Text(
                widget.label,
                maxLines: 1,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.6,
                  fontWeight:
                      widget.selected ? FontWeight.w500 : FontWeight.w400,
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

class _GlobalSearchResultRow extends StatefulWidget {
  const _GlobalSearchResultRow({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.item,
    required this.avatarCorners,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final GlobalSearchMessageItem item;
  final double avatarCorners;
  final VoidCallback onTap;

  @override
  State<_GlobalSearchResultRow> createState() => _GlobalSearchResultRowState();
}

class _GlobalSearchResultRowState extends State<_GlobalSearchResultRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final dateStr = _formatShortDate(item.date);
    final badge = _mediaBadgeLabel(item.mediaType);
    final snippet = item.text.replaceAll('\n', ' ').trim();
    final showSender =
        item.senderName.isNotEmpty && item.senderName != item.peerTitle;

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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: PeerAvatar(
                  size: 38,
                  colorIndex: item.colorIndex,
                  initials: item.initials,
                  store: widget.store,
                  peerId: item.peerId,
                  hasAvatar: item.hasAvatar,
                  avatarCorners: widget.avatarCorners,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            item.peerTitle.isNotEmpty
                                ? item.peerTitle
                                : 'Chat ${item.peerId}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 14.0,
                              fontWeight: FontWeight.w500,
                              height: 1.25,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (badge.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: p.accentSoft,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              badge,
                              maxLines: 1,
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 11.0,
                                fontWeight: FontWeight.w500,
                                height: 1.2,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                        if (dateStr.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 8),
                          Text(
                            dateStr,
                            maxLines: 1,
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 11.8,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          if (showSender)
                            TextSpan(
                              text: '${item.senderName}: ',
                              style: TextStyle(
                                color: p.accent,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          TextSpan(
                            text: snippet.isNotEmpty
                                ? snippet
                                : (badge.isNotEmpty ? badge : 'Message'),
                          ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.8,
                        height: 1.32,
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
