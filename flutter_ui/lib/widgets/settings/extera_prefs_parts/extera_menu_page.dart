part of '../extera_prefs_pages.dart';

class ExteraMenuPage extends StatelessWidget {
  const ExteraMenuPage({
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

  Future<void> _copySourceUrl() async {
    await Clipboard.setData(const ClipboardData(text: _kSourceCodeUrl));
    store.showToast('Source code link copied');
  }

  Future<void> _copyLink(String url, String toast) async {
    await Clipboard.setData(ClipboardData(text: url));
    store.showToast(toast);
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final radius = config.sectionRadius;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.exteraMenu),
      padding: _kPagePadding,
      children: <Widget>[
        _ExteraMenuHeroHeader(
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionHeader(
          title: 'Categories',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'settings',
              iconColor: p.textSecondary,
              title: 'General',
              onTap: () => onNavigate(SettingsPageId.exteraGeneral),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'palette',
              iconColor: p.textSecondary,
              title: 'Appearance',
              onTap: () => onNavigate(SettingsPageId.exteraAppearance),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'chat_bubble',
              iconColor: p.textSecondary,
              title: 'Chats',
              onTap: () => onNavigate(SettingsPageId.exteraChats),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'star',
              iconColor: p.textSecondary,
              title: 'Other',
              onTap: () => onNavigate(SettingsPageId.exteraOther),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Links',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              leading: ExteraIconBadge(
                icon: 'ghost',
                color: const Color(0xFF7C5CFF),
                palette: p,
                style: SettingsIconStyle.m3Circles,
                iconSize: 19,
              ),
              title: 'AyuGram Preferences',
              subtitle: 'Anti-delete, edit history and ghost mode',
              trailing: SolarIcon(
                'chevron_right',
                size: 17,
                color: p.textMuted,
              ),
              onTap: () => onNavigate(SettingsPageId.ayuPreferences),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'palette',
              iconColor: p.textSecondary,
              title: 'Theme Editor (.attheme)',
              trailingText: config.customThemeColors.isNotEmpty
                  ? 'Custom'
                  : null,
              trailing: config.customThemeColors.isEmpty
                  ? SolarIcon(
                      'chevron_right',
                      size: 17,
                      color: p.textMuted,
                    )
                  : null,
              onTap: () => onNavigate(SettingsPageId.themeEditor),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'group',
              iconColor: p.textSecondary,
              title: 'exteraCommunity',
              trailingText: '@exteraGram',
              onTap: () => _copyLink(
                _kCommunityUrl,
                'Community link copied',
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'translate',
              iconColor: p.textSecondary,
              title: 'Translate (Crowdin)',
              trailingText: 'Crowdin',
              onTap: () => _copyLink(
                _kCrowdinUrl,
                'Crowdin link copied',
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'code',
              iconColor: p.textSecondary,
              title: 'Source Code',
              trailingText: 'GitHub',
              onTap: _copySourceUrl,
            ),
          ],
        ),
      ],
    );
  }
}

class _ExteraMenuHeroHeader extends StatelessWidget {
  const _ExteraMenuHeroHeader({
    required this.palette,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFFEF473D), Color(0xFFE53935)],
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFFE53935).withValues(
                    alpha: p.isDark ? 0.34 : 0.22,
                  ),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Center(
              child: SolarIcon(
                'extera_filled',
                size: 44,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'exteraGram',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 22.0,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.35,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '13.4.6 (Desktop)',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}
