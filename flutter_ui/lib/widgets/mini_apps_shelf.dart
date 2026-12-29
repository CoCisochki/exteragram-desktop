import 'package:flutter/material.dart';

import '../state/chat_store.dart';
import '../state/controllers/mini_apps_controller.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'mini_app_launcher.dart';
import 'solar_icon.dart';

Color _hex(String raw, Color fallback) {
  final s = raw.trim();
  if (s.length == 7 && s.startsWith('#')) {
    final v = int.tryParse(s.substring(1), radix: 16);
    if (v != null) return Color(0xFF000000 | v);
  }
  return fallback;
}

class MiniAppsShelf extends StatefulWidget {
  const MiniAppsShelf({super.key, required this.store});
  final ChatStore store;

  @override
  State<MiniAppsShelf> createState() => _MiniAppsShelfState();
}

class _MiniAppsShelfState extends State<MiniAppsShelf> {
  late MiniAppsController _controller;
  String _lastThemeJson = '';

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void didUpdateWidget(covariant MiniAppsShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.shellTick.removeListener(_onShellTick);
      _controller.dispose();
      _initController();
    }
  }

  void _initController() { _controller = MiniAppsController(store: widget.store); _lastThemeJson = buildTelegramThemeParamsJson(widget.store.palette); widget.store.shellTick.addListener(_onShellTick); }

  @override
  void dispose() { widget.store.shellTick.removeListener(_onShellTick); _controller.dispose(); super.dispose(); }

  void _onShellTick() {
    final next = buildTelegramThemeParamsJson(widget.store.palette);
    if (next != _lastThemeJson) {
      _lastThemeJson = next;
      _controller.pushThemeParams(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[_controller, widget.store.shellTick]),
      builder: (context, _) {
        final tabs = _controller.tabs;
        final p = widget.store.palette;
        final font = ExteraTypography.fontFamily(widget.store.config.fontMode);
        return AnimatedSize(
          duration: ExteraMotion.duration(context, ExteraSprings.snappyDuration),
          curve: ExteraMotion.curve(context),
          alignment: Alignment.bottomCenter,
          child: tabs.isEmpty
              ? const SizedBox.shrink()
              : Container(
                  width: double.infinity,
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: p.headerBg,
                    border: Border(top: BorderSide(color: p.divider)),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              for (int i = 0; i < tabs.length; i++) ...<Widget>[
                                if (i > 0) const SizedBox(width: 6),
                                _MiniAppTabChip(
                                  key: ValueKey<String>(tabs[i].tabId),
                                  tab: tabs[i],
                                  palette: p,
                                  font: font,
                                  onRestore: () => _controller.restoreTab(tabs[i].tabId),
                                  onClose: () => _controller.closeTab(tabs[i].tabId),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (tabs.length >= 2) ...<Widget>[
                        const SizedBox(width: 8),
                        _ShelfActionPill(palette: p, font: font, onTap: _controller.closeAllTabs),
                      ],
                    ],
                  ),
                ),
        );
      },
    );
  }
}

class _MiniAppTabChip extends StatefulWidget {
  const _MiniAppTabChip({super.key, required this.tab, required this.palette, required this.font, required this.onRestore, required this.onClose});
  final MiniAppTab tab;
  final ExteraPalette palette;
  final String font;
  final VoidCallback onRestore, onClose;

  @override
  State<_MiniAppTabChip> createState() => _MiniAppTabChipState();
}

class _MiniAppTabChipState extends State<_MiniAppTabChip> {
  bool _hovered = false, _closeHovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final tab = widget.tab;
    final badgeBg = _hex(tab.headerColor, p.accent);
    final badgeFg = badgeBg.computeLuminance() > 0.55 ? const Color(0xFF10141B) : Colors.white;
    final bg = tab.minimized
        ? (_hovered ? p.elevatedBg : p.cardBg)
        : (_hovered ? p.accentSoft : p.accentSoft.withValues(alpha: 0.72));
    final border = tab.minimized ? p.divider : p.accent.withValues(alpha: _hovered ? 0.45 : 0.30);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() { _hovered = false; _closeHovered = false; }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onRestore,
        child: Tooltip(
          message: tab.minimized ? 'Restore ${tab.title}' : 'Focus ${tab.title}',
          waitDuration: const Duration(milliseconds: 500),
          child: AnimatedContainer(
            duration: ExteraMotion.duration(context, const Duration(milliseconds: 120)),
            height: 32, constraints: const BoxConstraints(maxWidth: 210),
            padding: const EdgeInsets.only(left: 6, right: 4),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: border)),
            child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Container(
                width: 20, height: 20, alignment: Alignment.center,
                decoration: BoxDecoration(color: badgeBg, shape: BoxShape.circle),
                child: SolarIcon('bot', size: 12, color: badgeFg),
              ),
              const SizedBox(width: 7),
              Flexible(child: Text(tab.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: p.textPrimary,
                  fontFamily: widget.font, fontFamilyFallback: ExteraTypography.fallbackChain))),
              const SizedBox(width: 5),
              SolarIcon(tab.minimized ? 'external' : 'minimize', size: 11, color: tab.minimized ? p.textMuted : p.accent),
              const SizedBox(width: 3),
              MouseRegion(
                onEnter: (_) => setState(() => _closeHovered = true),
                onExit: (_) => setState(() => _closeHovered = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque, onTap: widget.onClose,
                  child: Container(
                    width: 22, height: 22, alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle,
                      color: _closeHovered ? p.danger.withValues(alpha: 0.16) : Colors.transparent),
                    child: SolarIcon('close', size: 11, color: _closeHovered ? p.danger : p.textMuted),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ShelfActionPill extends StatefulWidget {
  const _ShelfActionPill({required this.palette, required this.font, required this.onTap});
  final ExteraPalette palette;
  final String font;
  final VoidCallback onTap;
  @override
  State<_ShelfActionPill> createState() => _ShelfActionPillState();
}

class _ShelfActionPillState extends State<_ShelfActionPill> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: ExteraMotion.duration(context, const Duration(milliseconds: 120)),
          height: 30, padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? p.danger.withValues(alpha: 0.14) : p.cardBg,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: _hovered ? p.danger.withValues(alpha: 0.42) : p.divider),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
            SolarIcon('clear', size: 12, color: _hovered ? p.danger : p.textSecondary),
            const SizedBox(width: 5),
            Text('Close all', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500,
              color: _hovered ? p.danger : p.textSecondary,
              fontFamily: widget.font, fontFamilyFallback: ExteraTypography.fallbackChain)),
          ]),
        ),
      ),
    );
  }
}
