part of '../extera_prefs_pages.dart';

class ExteraOtherPage extends StatelessWidget {
  const ExteraOtherPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onNavigate,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ValueChanged<SettingsPageId> onNavigate;

  (String icon, String label) _drawerItemMeta(DrawerMenuItemId id) {
    return switch (id) {
      DrawerMenuItemId.profile => ('profile', 'My Profile'),
      DrawerMenuItemId.newGroup => ('group', 'New Group'),
      DrawerMenuItemId.newChannel => ('channel', 'New Channel'),
      DrawerMenuItemId.contacts => ('contacts', 'Contacts'),
      DrawerMenuItemId.calls => ('calls', 'Calls'),
      DrawerMenuItemId.saved => ('saved', 'Saved Messages'),
      DrawerMenuItemId.ghostMode => ('ghost', 'Ghost Mode'),
      DrawerMenuItemId.settings => ('settings', 'Settings'),
    };
  }

  void _moveDrawerItem(int index, int delta) {
    final nextIndex = index + delta;
    if (nextIndex < 0 || nextIndex >= config.drawerItems.length) {
      return;
    }
    final list = List<DrawerMenuItemId>.of(config.drawerItems);
    final item = list.removeAt(index);
    list.insert(nextIndex, item);
    store.updateConfig(
      (c) => c.copyWith(drawerItems: List<DrawerMenuItemId>.unmodifiable(list)),
    );
  }

  void _toggleDrawerItem(DrawerMenuItemId id, bool visible) {
    if (id == DrawerMenuItemId.settings && !visible) {
      return;
    }
    final next = Set<DrawerMenuItemId>.of(config.hiddenDrawerItems);
    if (visible) {
      next.remove(id);
    } else {
      next.add(id);
    }
    store.updateConfig(
      (c) => c.copyWith(
        hiddenDrawerItems: Set<DrawerMenuItemId>.unmodifiable(next),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final radius = config.sectionRadius;
    final items = config.drawerItems;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.exteraOther),
      padding: _kPagePadding,
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Drawer & Badges',
          palette: p,
          fontFamily: fontFamily,
          padding: const EdgeInsets.fromLTRB(28, 6, 24, 6),
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Drawer Blur',
              value: config.drawerBlur,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(drawerBlur: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Show Chat Type Icons',
              value: config.showChatTypeIcons,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(showChatTypeIcons: v)),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Drawer Menu Items',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58,
          children: <Widget>[
            for (var i = 0; i < items.length; i++)
              _DrawerItemRow(
                palette: p,
                config: config,
                fontFamily: fontFamily,
                icon: _drawerItemMeta(items[i]).$1,
                label: _drawerItemMeta(items[i]).$2,
                visible: !config.hiddenDrawerItems.contains(items[i]),
                canDisable: items[i] != DrawerMenuItemId.settings,
                canMoveUp: i > 0,
                canMoveDown: i < items.length - 1,
                onMoveUp: () => _moveDrawerItem(i, -1),
                onMoveDown: () => _moveDrawerItem(i, 1),
                onToggle: (v) => _toggleDrawerItem(items[i], v),
              ),
          ],
        ),
        ExteraSectionCaption(
          text: 'Reorder or hide entries displayed in the navigation drawer.',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraOtherBackupSection(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        ),
      ],
    );
  }
}

class _DrawerItemRow extends StatelessWidget {
  const _DrawerItemRow({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.visible,
    required this.canDisable,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onToggle,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String icon;
  final String label;
  final bool visible;
  final bool canDisable;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 30,
            height: 30,
            child: Center(
              child: SolarIcon(
                icon,
                size: 20,
                color: visible ? p.textSecondary : p.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: visible ? p.textPrimary : p.textMuted,
                fontSize: 14.5,
                fontWeight: FontWeight.w400,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          _ReorderIconButton(
            palette: p,
            enabled: canMoveUp,
            onTap: onMoveUp,
            child: Transform.rotate(
              angle: math.pi,
              child: SolarIcon(
                'arrow_down',
                size: 16,
                color: canMoveUp
                    ? p.textSecondary
                    : p.textMuted.withValues(alpha: 0.35),
              ),
            ),
          ),
          const SizedBox(width: 2),
          _ReorderIconButton(
            palette: p,
            enabled: canMoveDown,
            onTap: onMoveDown,
            child: SolarIcon(
              'arrow_down',
              size: 16,
              color: canMoveDown
                  ? p.textSecondary
                  : p.textMuted.withValues(alpha: 0.35),
            ),
          ),
          const SizedBox(width: 8),
          ExteraM3Switch(
            palette: p,
            value: visible,
            md3: config.md3Controls,
            transitionMode: config.transitionMode,
            onChanged: canDisable ? onToggle : null,
          ),
        ],
      ),
    );
  }
}

class _ReorderIconButton extends StatefulWidget {
  const _ReorderIconButton({
    required this.palette,
    required this.enabled,
    required this.onTap,
    required this.child,
  });

  final ExteraPalette palette;
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_ReorderIconButton> createState() => _ReorderIconButtonState();
}

class _ReorderIconButtonState extends State<_ReorderIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: (widget.enabled && _hovered)
                ? widget.palette.hoverRow
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}
