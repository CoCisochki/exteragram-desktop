import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../../utils/url_launcher.dart';
import '../extera_m3_controls.dart';
import '../peer_avatar.dart';
import '../solar_icon.dart';
import '../star_gift_shop_modal.dart';
import '../wallet_modal.dart';
import 'business_security_extra_pages.dart';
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
    this.onExportData,
    this.scrollController,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ValueChanged<SettingsPageId> onNavigate;
  final VoidCallback onPickPhoto;
  final VoidCallback? onExportData;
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
    Widget? trailing,
    required VoidCallback onTap,
  }) {
    return ExteraSettingsRow(
      palette: palette,
      fontFamily: fontFamily,
      leading: _badge(icon, color),
      title: title,
      trailingText: trailingText,
      trailing: trailing,
      minHeight: 49.0,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      onTap: onTap,
    );
  }

  static String _formatGroupedInt(int value) {
    final s = value.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(s[i]);
    }
    return value < 0 ? '-${buf.toString()}' : buf.toString();
  }

  Future<void> _openSendGiftModal(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _SendGiftRecipientDialog(
        store: store,
        palette: palette,
        config: config,
        fontFamily: fontFamily,
        onOpenStars: () => onNavigate(SettingsPageId.stars),
      ),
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
              icon: 'translate',
              color: const Color(0xFF20C997),
              title: 'Spellcheck Dictionaries',
              onTap: () => onNavigate(SettingsPageId.spellcheckDictionaries),
            ),
            _row(
              icon: 'code',
              color: const Color(0xFF5C7CFA),
              title: 'Keyboard Shortcuts',
              onTap: () => onNavigate(SettingsPageId.hotkeys),
            ),
            _row(
              icon: 'download',
              color: const Color(0xFF399EF3),
              title: 'Export Telegram Data',
              onTap: onExportData ??
                  () => showFullAccountExportModal(context, store),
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
              trailing: store.premiumStars.isPremium
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Active',
                        style: TextStyle(
                          color: const Color(0xFF8B5CF6),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    )
                  : null,
              onTap: () => onNavigate(SettingsPageId.premium),
            ),
            _row(
              icon: 'settings_business',
              color: const Color(0xFF3B82F6),
              title: 'Telegram Business',
              onTap: () => onNavigate(SettingsPageId.business),
            ),
            _row(
              icon: 'settings_stars',
              color: const Color(0xFFF59E0B),
              title: 'My Stars',
              trailingText: store.premiumStars.starsBalance > 0
                  ? _formatGroupedInt(store.premiumStars.starsBalance)
                  : null,
              onTap: () => onNavigate(SettingsPageId.stars),
            ),
            _row(
              icon: 'filter_money',
              color: const Color(0xFF0098EA),
              title: 'TON Wallet',
              trailingText: (store.walletState.available &&
                      store.walletState.balanceNano > 0)
                  ? '${store.walletState.balanceTon.toStringAsFixed(2)} TON'
                  : null,
              onTap: () => showWalletModal(context, store),
            ),
            _row(
              icon: 'gift',
              color: const Color(0xFFFF4D6D),
              title: 'Send a Gift',
              onTap: () => _openSendGiftModal(context),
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
                const url = 'https://telegram.org/privacy';
                unawaited(
                  openExternalUrl(url).then((ok) {
                    if (!ok) {
                      Clipboard.setData(const ClipboardData(text: url));
                      store.showToast('Privacy Policy link copied');
                    }
                  }),
                );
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

class _SendGiftRecipientDialog extends StatefulWidget {
  const _SendGiftRecipientDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onOpenStars,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final VoidCallback onOpenStars;

  @override
  State<_SendGiftRecipientDialog> createState() =>
      _SendGiftRecipientDialogState();
}

class _SendGiftRecipientDialogState extends State<_SendGiftRecipientDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.store.loadContacts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<({int peerId, String title, int colorIndex, String initials, bool hasAvatar})>
      _collectRecipients(String q) {
    final seen = <int>{};
    final out = <({
      int peerId,
      String title,
      int colorIndex,
      String initials,
      bool hasAvatar,
    })>[];
    final selfId = widget.store.session.selfId;

    void addPeer({
      required int peerId,
      required String title,
      required int colorIndex,
      required String initials,
      required bool hasAvatar,
    }) {
      if (peerId == 0 || peerId == selfId || !seen.add(peerId)) {
        return;
      }
      if (q.isNotEmpty && !title.toLowerCase().contains(q)) {
        return;
      }
      out.add((
        peerId: peerId,
        title: title,
        colorIndex: colorIndex,
        initials: initials,
        hasAvatar: hasAvatar,
      ));
    }

    for (final d in widget.store.dialogs) {
      if (d.peerKind != 'user') {
        continue;
      }
      addPeer(
        peerId: d.peerId,
        title: d.title,
        colorIndex: d.colorIndex,
        initials: d.initials,
        hasAvatar: d.hasAvatar,
      );
    }
    for (final c in widget.store.contacts) {
      addPeer(
        peerId: c.peerId,
        title: c.name,
        colorIndex: c.colorIndex,
        initials: c.initials,
        hasAvatar: c.hasAvatar,
      );
    }
    if (q.length >= 2) {
      for (final g in widget.store.globalSearchResults) {
        if (g.peerKind != 'user') {
          continue;
        }
        addPeer(
          peerId: g.peerId,
          title: g.title,
          colorIndex: g.colorIndex,
          initials: g.initials,
          hasAvatar: g.hasAvatar,
        );
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final fontFamily = widget.fontFamily;
    final q = _query.trim().toLowerCase();
    final selfId = widget.store.session.selfId;
    final selfName = widget.store.session.selfName.trim().isNotEmpty
        ? widget.store.session.selfName.trim()
        : 'Myself';

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final users = _collectRecipients(q);

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Send a Gift',
          width: 400,
          maxHeight: 560,
          fontFamily: fontFamily,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                child: ExteraSearchBar(
                  controller: _searchCtrl,
                  palette: p,
                  fontFamily: fontFamily,
                  hintText: 'Search contacts',
                  onChanged: (val) {
                    setState(() => _query = val);
                    widget.store.searchGlobalDebounced(val);
                  },
                  onClear: () {
                    setState(() => _query = '');
                    widget.store.searchGlobalDebounced('');
                  },
                ),
              ),
              ExteraSectionCard(
                palette: p,
                radius: cfg.sectionRadius,
                margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                children: <Widget>[
                  if (selfId != 0)
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: fontFamily,
                      leading: ExteraIconBadge(
                        icon: 'gift',
                        color: const Color(0xFFFF4D6D),
                        palette: p,
                        style: cfg.settingsIconStyle,
                      ),
                      title: 'Gift to Myself',
                      subtitle: 'Send a Star Gift to your own profile',
                      onTap: () {
                        final navCtx = Navigator.of(context).context;
                        Navigator.of(context).pop();
                        showSendStarGiftModal(
                          navCtx,
                          widget.store,
                          peerId: selfId,
                          peerTitle: selfName,
                        );
                      },
                    ),
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    leading: ExteraIconBadge(
                      icon: 'settings_premium',
                      color: const Color(0xFF8B5CF6),
                      palette: p,
                      style: cfg.settingsIconStyle,
                    ),
                    title: 'Gift Telegram Premium',
                    subtitle: 'Open @PremiumBot',
                    onTap: () {
                      Navigator.of(context).pop();
                      unawaited(openExternalUrl('https://t.me/PremiumBot'));
                    },
                  ),
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    leading: ExteraIconBadge(
                      icon: 'settings_stars',
                      color: const Color(0xFFF59E0B),
                      palette: p,
                      style: cfg.settingsIconStyle,
                    ),
                    title: 'View My Stars & Gifts',
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onOpenStars();
                    },
                  ),
                ],
              ),
              Flexible(
                child: users.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 26),
                        child: Text(
                          q.isEmpty
                              ? 'Recent user chats will appear here.'
                              : 'No matching users found.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.0,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                        itemCount: users.length,
                        itemBuilder: (context, index) {
                          final d = users[index];
                          return ExteraSettingsRow(
                            palette: p,
                            fontFamily: fontFamily,
                            leading: PeerAvatar(
                              size: 36,
                              colorIndex: d.colorIndex,
                              initials: d.initials,
                              store: widget.store,
                              peerId: d.peerId,
                              hasAvatar: d.hasAvatar,
                              avatarCorners: cfg.avatarCorners,
                            ),
                            title: d.title,
                            trailing: const SolarIcon(
                              'gift',
                              size: 17,
                              color: Color(0xFFFF4D6D),
                            ),
                            minHeight: 50,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            onTap: () {
                              final navCtx = Navigator.of(context).context;
                              Navigator.of(context).pop();
                              showSendStarGiftModal(
                                navCtx,
                                widget.store,
                                peerId: d.peerId,
                                peerTitle: d.title,
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
