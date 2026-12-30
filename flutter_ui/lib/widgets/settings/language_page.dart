import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../extera_settings_modal.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

class LanguagePage extends StatefulWidget {
  const LanguagePage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.onNavigate,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ValueChanged<SettingsPageId>? onNavigate;

  @override
  State<LanguagePage> createState() => _LanguagePageState();
}

class _LanguagePageState extends State<LanguagePage> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.store.loadLanguages();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final core = widget.store.coreSettings;
    final q = _query.trim().toLowerCase();
    final allLangs = widget.store.languages;
    final langs = allLangs.where((l) {
      if (q.isEmpty) {
        return true;
      }
      return l.name.toLowerCase().contains(q) ||
          l.nativeName.toLowerCase().contains(q) ||
          l.id.toLowerCase().contains(q);
    }).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        if (q.isEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              dividerIndent: 58,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  leading: ExteraIconBadge(
                    icon: 'translate',
                    color: p.accent,
                    palette: p,
                    style: cfg.settingsIconStyle,
                    iconSize: 18,
                  ),
                  title: 'Translate Messages',
                  subtitle: 'exteraGram Preferences',
                  trailing: SolarIcon(
                    'chevron_right',
                    size: 16,
                    color: p.textMuted,
                  ),
                  onTap: () {
                    if (widget.onNavigate != null) {
                      widget.onNavigate!(SettingsPageId.exteraGeneral);
                    } else {
                      showExteraSettingsModal(
                        context,
                        widget.store,
                        initialPage: 'general',
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: ExteraSearchBar(
            controller: _search,
            palette: p,
            fontFamily: widget.fontFamily,
            hintText: 'Search languages',
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        if (q.isEmpty) ...<Widget>[
          ExteraSectionHeader(
            title: 'Translate Messages',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            dividerIndent: 58,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'translate',
                title: 'Show Translate Button',
                switchValue: core.translateButtonEnabled,
                md3Controls: cfg.md3Controls,
                transitionMode: cfg.transitionMode,
                onSwitchChanged: (v) =>
                    widget.store.setCoreBool('translateButtonEnabled', v),
              ),
              ExteraSettingsRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'translate',
                title: 'Translate Entire Chats',
                switchValue: core.translateChatEnabled,
                md3Controls: cfg.md3Controls,
                transitionMode: cfg.transitionMode,
                onSwitchChanged: (v) =>
                    widget.store.setCoreBool('translateChatEnabled', v),
              ),
            ],
          ),
        ],
        ExteraSectionHeader(
          title: 'Language',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: allLangs.isEmpty
              ? <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    child: Text(
                      'Loading languages...',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.5,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ]
              : langs.isEmpty
                  ? <Widget>[
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        child: Text(
                          'No matching languages.',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.5,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ]
                  : langs.map((l) {
                      final currentId = widget.store.currentLanguageId.trim();
                      final active = currentId.isNotEmpty
                          ? l.id == currentId
                          : l.isCurrent;
                      return ExteraSettingsRow(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        title: l.nativeName.isNotEmpty ? l.nativeName : l.name,
                        subtitle: l.name,
                        trailing: active
                            ? SolarIcon('check', size: 18, color: p.accent)
                            : null,
                        onTap: () {
                          widget.store.setLanguage(l.id);
                          widget.store
                              .showToast('Switched language to ${l.name}');
                        },
                      );
                    }).toList(growable: false),
        ),
      ],
    );
  }
}
