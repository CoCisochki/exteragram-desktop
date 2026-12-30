import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

class StickersManagerPage extends StatefulWidget {
  const StickersManagerPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<StickersManagerPage> createState() => _StickersManagerPageState();
}

class _StickersManagerPageState extends State<StickersManagerPage> {
  final TextEditingController _shortNameController = TextEditingController();
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    widget.store.loadStickerManager();
  }

  @override
  void dispose() {
    _shortNameController.dispose();
    super.dispose();
  }

  String _normalizeShortName(String raw) {
    var trimmed = raw.trim();
    const prefixes = <String>[
      'https://t.me/addstickers/',
      'http://t.me/addstickers/',
      't.me/addstickers/',
      'https://t.me/addemoji/',
      'http://t.me/addemoji/',
      't.me/addemoji/',
      '@',
    ];
    for (final prefix in prefixes) {
      if (trimmed.toLowerCase().startsWith(prefix)) {
        trimmed = trimmed.substring(prefix.length).trim();
        break;
      }
    }
    final qIdx = trimmed.indexOf('?');
    if (qIdx >= 0) {
      trimmed = trimmed.substring(0, qIdx);
    }
    final hIdx = trimmed.indexOf('#');
    if (hIdx >= 0) {
      trimmed = trimmed.substring(0, hIdx);
    }
    return trimmed.replaceFirst(RegExp(r'/+$'), '').trim();
  }

  void _installByShortName() {
    final trimmed = _normalizeShortName(_shortNameController.text);
    if (trimmed.isEmpty) {
      widget.store.showToast('Enter a pack short name');
      return;
    }
    widget.store.installStickerSet(shortName: trimmed);
    _shortNameController.clear();
  }

  void _moveSet(
    List<ManagedStickerSet> sets,
    int fromIndex,
    int toIndex, {
    required bool isEmoji,
  }) {
    if (fromIndex < 0 ||
        toIndex < 0 ||
        fromIndex >= sets.length ||
        toIndex >= sets.length ||
        fromIndex == toIndex) {
      return;
    }
    final orderIds = sets.map((s) => s.id).toList();
    final moved = orderIds.removeAt(fromIndex);
    orderIds.insert(toIndex, moved);
    widget.store.reorderStickerSets(orderIds, isEmoji: isEmoji);
  }

  Future<void> _confirmUninstall(ManagedStickerSet set) async {
    final title = set.title.isNotEmpty ? set.title : set.shortName;
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Remove Pack',
      message:
          'Remove "$title" from your ${set.isEmoji ? 'custom emoji' : 'stickers'}?',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.uninstallStickerSet(
      set.id,
      set.accessHash,
      isEmoji: set.isEmoji,
    );
  }

  List<ManagedStickerSet> _activeSets(StickerManagerState state) {
    return switch (_selectedTab) {
      0 => state.installedStickers,
      1 => state.installedEmoji,
      2 => state.archivedStickers,
      _ => state.featuredStickers,
    };
  }

  String _sectionTitle(int count) {
    final label = switch (_selectedTab) {
      0 => 'Installed Stickers',
      1 => 'Installed Emoji',
      2 => 'Archived Packs',
      _ => 'Trending Packs',
    };
    return count > 0 ? '$label ($count)' : label;
  }

  ({String icon, String message}) _emptyStateSpec() {
    return switch (_selectedTab) {
      0 => (icon: 'sticker', message: 'No sticker packs installed.'),
      1 => (icon: 'emoji', message: 'No custom emoji packs installed.'),
      2 => (icon: 'archive', message: 'No archived packs.'),
      _ => (icon: 'sticker', message: 'No trending packs available.'),
    };
  }

  Widget _buildThumbnail(ManagedStickerSet set) {
    final p = widget.palette;
    return Container(
      width: 40,
      height: 40,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
      ),
      child: set.thumbDocId != 0
          ? ValueListenableBuilder<int>(
              valueListenable: widget.store.docThumbByIdNotifier(set.thumbDocId),
              builder: (context, _, __) {
                final bytes = widget.store.docThumbById(set.thumbDocId);
                if (bytes != null) {
                  return Image.memory(
                    bytes,
                    width: 40,
                    height: 40,
                    cacheWidth: 80,
                    cacheHeight: 80,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                    gaplessPlayback: true,
                  );
                }
                return Center(
                  child: SolarIcon(
                    set.isEmoji ? 'emoji' : 'sticker',
                    size: 20,
                    color: p.textSecondary,
                  ),
                );
              },
            )
          : Center(
              child: SolarIcon(
                set.isEmoji ? 'emoji' : 'sticker',
                size: 20,
                color: p.textSecondary,
              ),
            ),
    );
  }

  Widget _buildPackRow(List<ManagedStickerSet> sets, int index) {
    final set = sets[index];
    final p = widget.palette;
    final ff = widget.fontFamily;
    final title = set.title.isNotEmpty ? set.title : set.shortName;
    final countLabel = '${set.count} ${set.isEmoji ? 'emoji' : 'stickers'}';
    final subtitle = set.shortName.isNotEmpty
        ? '$countLabel · @${set.shortName}'
        : countLabel;
    final isInstalledTab = _selectedTab == 0 || _selectedTab == 1;

    final Widget trailing;
    if (isInstalledTab) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _StickerIconAction(
            palette: p,
            tooltip: 'Move up',
            enabled: index > 0,
            onTap: () => _moveSet(
              sets,
              index,
              index - 1,
              isEmoji: set.isEmoji,
            ),
            child: Transform.rotate(
              angle: -math.pi / 2,
              child: SolarIcon(
                'chevron_right',
                size: 16,
                color: index > 0
                    ? p.textPrimary.withValues(alpha: 0.72)
                    : p.textMuted.withValues(alpha: 0.32),
              ),
            ),
          ),
          const SizedBox(width: 2),
          _StickerIconAction(
            palette: p,
            tooltip: 'Move down',
            enabled: index < sets.length - 1,
            onTap: () => _moveSet(
              sets,
              index,
              index + 1,
              isEmoji: set.isEmoji,
            ),
            child: Transform.rotate(
              angle: math.pi / 2,
              child: SolarIcon(
                'chevron_right',
                size: 16,
                color: index < sets.length - 1
                    ? p.textPrimary.withValues(alpha: 0.72)
                    : p.textMuted.withValues(alpha: 0.32),
              ),
            ),
          ),
          if (!set.isEmoji) ...<Widget>[
            const SizedBox(width: 2),
            _StickerIconAction(
              palette: p,
              tooltip: 'Archive',
              onTap: () => widget.store.archiveStickerSet(
                set.id,
                set.accessHash,
                isEmoji: false,
              ),
              child: SolarIcon('archive', size: 15, color: p.textSecondary),
            ),
          ],
          const SizedBox(width: 2),
          _StickerIconAction(
            palette: p,
            tooltip: 'Remove',
            danger: true,
            onTap: () => _confirmUninstall(set),
            child: SolarIcon('delete', size: 15, color: p.danger),
          ),
        ],
      );
    } else {
      trailing = ExteraTonalButton(
        palette: p,
        fontFamily: ff,
        label: 'Add',
        icon: 'add',
        height: 32,
        radius: 10,
        expanded: false,
        onTap: () => widget.store.installStickerSet(
          shortName: set.shortName,
          id: set.id,
          accessHash: set.accessHash,
          isEmoji: set.isEmoji,
        ),
      );
    }

    return ExteraSettingsRow(
      palette: p,
      fontFamily: ff,
      leading: _buildThumbnail(set),
      title: title,
      subtitle: subtitle,
      minHeight: 58,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      trailing: trailing,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final radius = cfg.sectionRadius;

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final sets = _activeSets(widget.store.stickerManager);
        final emptySpec = _emptyStateSpec();

        return ListView(
          key: const PageStorageKey<SettingsPageId>(
            SettingsPageId.stickersManager,
          ),
          padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
          children: <Widget>[
            ExteraSectionHeader(
              title: 'Add Pack by Short Name',
              palette: p,
              fontFamily: ff,
            ),
            ExteraSectionCard(
              palette: p,
              radius: radius,
              showDividers: false,
              padding: const EdgeInsets.all(14),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTextField(
                        controller: _shortNameController,
                        palette: p,
                        fontFamily: ff,
                        hintText: 'e.g. Animals',
                        prefixIcon: 'sticker',
                        onSubmitted: (_) => _installByShortName(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ExteraPrimaryButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Add',
                      icon: 'add',
                      height: 42,
                      radius: 14,
                      expanded: false,
                      onTap: _installByShortName,
                    ),
                  ],
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
              child: ExteraPillSelector<int>(
                palette: p,
                fontFamily: ff,
                value: _selectedTab,
                onChanged: (v) => setState(() => _selectedTab = v),
                options: const <({int value, String label})>[
                  (value: 0, label: 'Stickers'),
                  (value: 1, label: 'Emoji'),
                  (value: 2, label: 'Archived'),
                  (value: 3, label: 'Trending'),
                ],
              ),
            ),
            ExteraSectionHeader(
              title: _sectionTitle(sets.length),
              palette: p,
              fontFamily: ff,
            ),
            if (sets.isEmpty)
              ExteraSectionCard(
                palette: p,
                radius: radius,
                showDividers: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 28,
                ),
                children: <Widget>[
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: p.isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Center(
                          child: SolarIcon(
                            emptySpec.icon,
                            size: 24,
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        emptySpec.message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.2,
                          fontFamily: ff,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                ],
              )
            else
              ExteraSectionCard(
                palette: p,
                radius: radius,
                dividerIndent: 68,
                children: <Widget>[
                  for (var i = 0; i < sets.length; i++) _buildPackRow(sets, i),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _StickerIconAction extends StatefulWidget {
  const _StickerIconAction({
    required this.palette,
    required this.child,
    required this.onTap,
    required this.tooltip,
    this.enabled = true,
    this.danger = false,
  });

  final ExteraPalette palette;
  final Widget child;
  final VoidCallback onTap;
  final String tooltip;
  final bool enabled;
  final bool danger;

  @override
  State<_StickerIconAction> createState() => _StickerIconActionState();
}

class _StickerIconActionState extends State<_StickerIconAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final hoverBg = widget.danger
        ? p.danger.withValues(alpha: 0.14)
        : p.hoverRow;

    final button = MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: _hovered && widget.enabled ? hoverBg : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Center(child: widget.child),
        ),
      ),
    );
    return widget.enabled ? Tooltip(message: widget.tooltip, child: button) : button;
  }
}
