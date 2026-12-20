import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../extera_m3_controls.dart';
import '../peer_avatar.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

class SettingsRootPage extends StatelessWidget {
  const SettingsRootPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onNavigate,
    required this.onPickPhoto,
    this.scrollController,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ValueChanged<SettingsPageId> onNavigate;
  final VoidCallback onPickPhoto;
  final ScrollController? scrollController;

  static String _initials(String name) {
    final trimmed = name.trim();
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

  static String _formatPhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    return trimmed.startsWith('+') ? trimmed : '+$trimmed';
  }

  String _activeLanguageLabel() {
    for (final lang in store.languages) {
      if (lang.isCurrent || lang.id == store.currentLanguageId) {
        if (lang.name.isNotEmpty) {
          return lang.name;
        }
        if (lang.nativeName.isNotEmpty) {
          return lang.nativeName;
        }
      }
    }
    final id = store.currentLanguageId.trim();
    return id.isEmpty ? 'EN' : id.toUpperCase();
  }

  Future<void> _openPhotoMenu(BuildContext anchorContext) async {
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null) {
      return;
    }
    final anchor = box.localToGlobal(
      Offset(box.size.width * 0.5 + 96, box.size.height),
    );
    final choice = await showExteraGlassMenu<String>(
      context: anchorContext,
      anchorGlobal: anchor,
      palette: palette,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: fontFamily ?? ExteraTypography.systemFamily,
      width: 196,
      options: const <({String value, String label, bool selected, String? icon})>[
        (
          value: 'upload',
          label: 'Upload Photo',
          selected: false,
          icon: 'camera',
        ),
        (
          value: 'remove',
          label: 'Remove Photo',
          selected: false,
          icon: 'delete',
        ),
      ],
    );
    if (choice == 'upload') {
      onPickPhoto();
    } else if (choice == 'remove') {
      store.clearProfilePhoto();
    }
  }

  Widget _badge(String icon, Color color) {
    return ExteraIconBadge(
      icon: icon,
      color: color,
      palette: palette,
      style: config.settingsIconStyle,
    );
  }

  Widget _row({
    required String icon,
    required Color color,
    required String title,
    String? trailingText,
    required VoidCallback onTap,
  }) {
    return ExteraSettingsRow(
      palette: palette,
      fontFamily: fontFamily,
      leading: _badge(icon, color),
      title: title,
      trailingText: trailingText,
      minHeight: 49.0,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final session = store.session;
    final selfName =
        session.selfName.trim().isNotEmpty ? session.selfName.trim() : 'Account';

    final subtitleParts = <String>[];
    if (!config.hidePhoneNumber) {
      final phone = _formatPhone(session.selfPhone);
      if (phone.isNotEmpty) {
        subtitleParts.add(phone);
      }
    }
    final cleanUsername =
        session.selfUsername.trim().replaceFirst(RegExp(r'^@+'), '');
    if (cleanUsername.isNotEmpty) {
      subtitleParts.add('@$cleanUsername');
    }
    final subtitleText = subtitleParts.join(' • ');
    final devicesTrailing =
        store.sessions.isNotEmpty ? '${store.sessions.length}' : null;

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(0, 64, 0, 12),
      children: <Widget>[
        const SizedBox(height: 6),
        Center(
          child: Builder(
            builder: (avatarCtx) => MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _openPhotoMenu(avatarCtx),
                child: SizedBox(
                  width: 92,
                  height: 92,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      PeerAvatar(
                        size: 92,
                        colorIndex: session.selfColorIndex,
                        initials: _initials(selfName),
                        store: store,
                        peerId: session.selfId,
                        hasAvatar: session.selfId != 0,
                        avatarCorners: 28.0,
                      ),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: const Color(0xFF2EA6FF),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: p.settingsCanvas,
                              width: 2.0,
                            ),
                          ),
                          child: const Center(
                            child: SolarIcon(
                              'camera',
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            selfName,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 19.0,
              fontWeight: FontWeight.w500,
              height: 1.2,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
        if (subtitleText.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              subtitleText,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 13.0,
                height: 1.25,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          showDividers: false,
          children: <Widget>[
            _row(
              icon: 'extera_filled',
              color: const Color(0xFFE5484D),
              title: 'exteraGram Preferences',
              onTap: () => onNavigate(SettingsPageId.exteraMenu),
            ),
            _row(
              icon: 'ghost',
              color: const Color(0xFF7C5CFF),
              title: 'AyuGram Preferences',
              onTap: () => onNavigate(SettingsPageId.ayuPreferences),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          showDividers: false,
          children: <Widget>[
            _row(
              icon: 'settings_account',
              color: const Color(0xFF2EA6FF),
              title: 'Account',
              onTap: () => onNavigate(SettingsPageId.myAccount),
            ),
            _row(
              icon: 'settings_chat',
              color: const Color(0xFFF5A623),
              title: 'Chat Settings',
              onTap: () => onNavigate(SettingsPageId.chat),
            ),
            _row(
              icon: 'settings_privacy',
              color: const Color(0xFF34C759),
              title: 'Privacy and Security',
              onTap: () => onNavigate(SettingsPageId.privacy),
            ),
            _row(
              icon: 'settings_sounds',
              color: const Color(0xFFFF4D4F),
              title: 'Notifications and Sounds',
              onTap: () => onNavigate(SettingsPageId.notifications),
            ),
            _row(
              icon: 'settings_data',
              color: const Color(0xFF3B82F6),
              title: 'Data and Storage',
              onTap: () => onNavigate(SettingsPageId.localStorage),
            ),
            _row(
              icon: 'settings_folders',
              color: const Color(0xFF29B6F6),
              title: 'Chat Folders',
              onTap: () => onNavigate(SettingsPageId.manageFolders),
            ),
            _row(
              icon: 'settings_devices',
              color: const Color(0xFF22B8CF),
              title: 'Devices',
              trailingText: devicesTrailing,
              onTap: () => onNavigate(SettingsPageId.sessions),
            ),
            _row(
              icon: 'settings_power',
              color: const Color(0xFFFF9500),
              title: 'Power Saving',
              onTap: () => onNavigate(SettingsPageId.battery),
            ),
            _row(
              icon: 'settings_language',
              color: const Color(0xFF9C5BFF),
              title: 'Language',
              trailingText: _activeLanguageLabel(),
              onTap: () => onNavigate(SettingsPageId.language),
            ),
            _row(
              icon: 'settings_advanced',
              color: const Color(0xFF6B7B8C),
              title: 'Advanced',
              onTap: () => onNavigate(SettingsPageId.advanced),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          showDividers: false,
          children: <Widget>[
            _row(
              icon: 'settings_premium',
              color: const Color(0xFF8B5CF6),
              title: 'Telegram Premium',
              onTap: () => onNavigate(SettingsPageId.premium),
            ),
            _row(
              icon: 'settings_stars',
              color: const Color(0xFFF59E0B),
              title: 'Telegram Stars',
              onTap: () => onNavigate(SettingsPageId.stars),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Help',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          showDividers: false,
          children: <Widget>[
            _row(
              icon: 'settings_features',
              color: const Color(0xFF9C5BFF),
              title: 'Experimental Settings',
              onTap: () => onNavigate(SettingsPageId.experimental),
            ),
            _row(
              icon: 'settings_policy',
              color: const Color(0xFF34C759),
              title: 'Privacy Policy',
              onTap: () {
                Clipboard.setData(
                  const ClipboardData(text: 'https://telegram.org/privacy'),
                );
                store.showToast('Privacy Policy link copied');
              },
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Text(
            'exteraGram Desktop • v0.1.0',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textMuted,
              fontSize: 12.5,
              fontWeight: FontWeight.w400,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ],
    );
  }
}
