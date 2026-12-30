import 'dart:async';

import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../apple_emoji_atlas.dart';
import '../emoji_status_picker.dart';
import '../extera_m3_controls.dart';
import '../instant_view_modal.dart';
import '../peer_avatar.dart';
import '../peer_badges_row.dart';
import '../solar_icon.dart';
import '../star_gift_shop_modal.dart';
import '../wallet_modal.dart';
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

  String? _activeLanguageLabel() {
    if (store.languages.isEmpty) {
      return null;
    }
    final id = store.currentLanguageId.trim();
    if (id.isNotEmpty) {
      for (final lang in store.languages) {
        if (lang.id == id) {
          if (lang.name.isNotEmpty) {
            return lang.name;
          }
          if (lang.nativeName.isNotEmpty) {
            return lang.nativeName;
          }
          break;
        }
      }
      return id.toUpperCase();
    }
    for (final lang in store.languages) {
      if (lang.isCurrent) {
        if (lang.name.isNotEmpty) {
          return lang.name;
        }
        if (lang.nativeName.isNotEmpty) {
          return lang.nativeName;
        }
      }
    }
    return null;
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
    Widget? leading,
    String? icon,
    Color? color,
    required String title,
    String? trailingText,
    Widget? trailing,
    required VoidCallback onTap,
  }) {
    return ExteraSettingsRow(
      palette: palette,
      fontFamily: fontFamily,
      leading: leading ?? _badge(icon!, color!),
      title: title,
      trailingText: trailingText,
      trailing: trailing,
      minHeight: 50.0,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      onTap: onTap,
    );
  }

  static String _formatTonCompact(double ton) {
    if (ton > 0 && ton < 0.01) {
      return ton.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');
    }
    final formatted = ton.toStringAsFixed(2);
    return formatted.replaceFirst(RegExp(r'\.?0+$'), '');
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

  static String _formatStarsBalanceCompact(int whole, int nano) {
    final base = _formatGroupedInt(whole);
    if (nano <= 0) {
      return base;
    }
    final padded = nano.abs().toString().padLeft(9, '0');
    var frac = padded.substring(0, 4).replaceFirst(RegExp(r'0+$'), '');
    if (frac.isEmpty) {
      return base;
    }
    return '$base.$frac';
  }

  Future<void> _openSendGiftModal(BuildContext context) {
    return showExteraDialog<void>(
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
      padding: const EdgeInsets.fromLTRB(0, 72, 0, 14),
      children: <Widget>[
        const SizedBox(height: 4),
        Center(
          child: Builder(
            builder: (avatarCtx) => MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _openPhotoMenu(avatarCtx),
                child: SizedBox(
                  width: 88,
                  height: 88,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      PeerAvatar(
                        size: 88,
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
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: const Color(0xFF2EA6FF),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: p.settingsCanvas,
                              width: 2.5,
                            ),
                          ),
                          child: const Center(
                            child: SolarIcon(
                              'camera',
                              size: 15,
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
          child: Builder(
            builder: (_) {
              final selfProfile = session.selfId != 0
                  ? store.profileFor(session.selfId)
                  : null;
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Flexible(
                    child: RichText(
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 22.0,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                        children: buildAppleEmojiSpans(
                          selfName,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 22.0,
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                          emojiSize: 24.0,
                        ),
                      ),
                    ),
                  ),
                  if (session.selfId != 0) ...<Widget>[
                    const SizedBox(width: 5),
                    Builder(
                      builder: (badgeCtx) => PeerBadgesRow(
                        store: store,
                        peerId: session.selfId,
                        peerTitle: selfName,
                        size: 18.0,
                        isVerified: selfProfile?.isVerified ?? false,
                        isPremium:
                            selfProfile?.isPremium ?? session.selfIsPremium,
                        isScam: selfProfile?.isScam ?? false,
                        isFake: selfProfile?.isFake ?? false,
                        emojiStatusDocId: selfProfile?.emojiStatusDocId ?? 0,
                        color: p.accent,
                        onTapEmojiStatus: () {
                          final box =
                              badgeCtx.findRenderObject() as RenderBox?;
                          final anchor = box != null
                              ? box.localToGlobal(
                                  Offset(
                                    box.size.width * 0.5,
                                    box.size.height,
                                  ),
                                )
                              : const Offset(360, 180);
                          showEmojiStatusPicker(
                            context,
                            store,
                            anchorGlobal: anchor,
                            peerId: session.selfId,
                            currentDocId:
                                selfProfile?.emojiStatusDocId ?? 0,
                            currentCollectibleId:
                                selfProfile?.wornCollectibleFromStatus == true
                                    ? selfProfile!.wornCollectibleId
                                    : store.selfEmojiStatusCollectibleId,
                          );
                        },
                      ),
                    ),
                  ],
                ],
              );
            },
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
                fontSize: 13.5,
                height: 1.25,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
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
              title: 'Privacy & Security',
              onTap: () => onNavigate(SettingsPageId.privacy),
            ),
            _row(
              icon: 'settings_sounds',
              color: const Color(0xFFFF4D4F),
              title: 'Notifications',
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
              color: const Color(0xFF5C7CFA),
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
              leading: const _TonDiamondBadge(),
              title: 'Money',
              trailingText: (store.walletState.available &&
                      store.walletState.balanceNano > 0)
                  ? _formatTonCompact(store.walletState.balanceTon)
                  : null,
              onTap: () => showWalletModal(context, store),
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
              trailingText: (store.premiumStars.starsBalance > 0 ||
                      store.premiumStars.starsBalanceNano > 0)
                  ? _formatStarsBalanceCompact(
                      store.premiumStars.starsBalance,
                      store.premiumStars.starsBalanceNano,
                    )
                  : null,
              onTap: () => onNavigate(SettingsPageId.stars),
            ),
            _row(
              icon: 'settings_business',
              color: const Color(0xFFE5484D),
              title: 'Telegram Business',
              onTap: () => onNavigate(SettingsPageId.business),
            ),
            _row(
              icon: 'gift',
              color: const Color(0xFFF97316),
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
              icon: 'settings_ask',
              color: const Color(0xFFF5A623),
              title: 'Ask a Question',
              onTap: () {
                Navigator.of(context).pop();
                store.resolveUsername('Telegram');
                store.showToast('Opening @Telegram');
              },
            ),
            _row(
              icon: 'settings_faq',
              color: const Color(0xFF2EA6FF),
              title: 'Telegram FAQ',
              onTap: () => InstantViewModal.show(
                context,
                store,
                'https://telegram.org/faq',
              ),
            ),
            _row(
              icon: 'settings_features',
              color: const Color(0xFF9C5BFF),
              title: 'Telegram Features',
              onTap: () {
                Navigator.of(context).pop();
                store.resolveUsername('TelegramTips');
                store.showToast('Opening @TelegramTips');
              },
            ),
            _row(
              icon: 'settings_policy',
              color: const Color(0xFF34C759),
              title: 'Privacy Policy',
              onTap: () => InstantViewModal.show(
                context,
                store,
                'https://telegram.org/privacy',
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Display',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          showDividers: false,
          children: <Widget>[
            _InterfaceScaleSliderRow(
              store: store,
              palette: p,
              config: config,
              fontFamily: fontFamily,
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Text(
            'exteraGram Desktop 13.4.6',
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

class _InterfaceScaleSliderRow extends StatefulWidget {
  const _InterfaceScaleSliderRow({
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
  State<_InterfaceScaleSliderRow> createState() =>
      _InterfaceScaleSliderRowState();
}

class _InterfaceScaleSliderRowState extends State<_InterfaceScaleSliderRow> {
  double? _pending;
  Timer? _commitTimer;

  @override
  void dispose() {
    _commitTimer?.cancel();
    final pending = _pending;
    if (pending != null) {
      _pending = null;
      final store = widget.store;
      // Avoid notifying shell listeners synchronously during widget teardown.
      scheduleMicrotask(() {
        store.updateConfig((c) => c.copyWith(interfaceScale: pending));
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final val =
        (_pending ?? widget.config.interfaceScale).clamp(0.75, 3.0).toDouble();
    final pct = (val * 100).round();
    return ExteraSliderRow(
      palette: widget.palette,
      fontFamily: widget.fontFamily,
      title: 'Default Interface Scale',
      valueLabel: '$pct%',
      value: val,
      min: 0.75,
      max: 3.0,
      divisions: 9,
      md3Controls: widget.config.md3Controls,
      onChanged: (next) {
        final snapped = ((next * 4).round() / 4.0).clamp(0.75, 3.0).toDouble();
        setState(() => _pending = snapped);
        _commitTimer?.cancel();
        _commitTimer = Timer(const Duration(milliseconds: 180), () {
          if (!mounted) {
            return;
          }
          setState(() => _pending = null);
          widget.store.updateConfig((c) => c.copyWith(interfaceScale: snapped));
        });
      },
    );
  }
}

class _TonDiamondBadge extends StatelessWidget {
  const _TonDiamondBadge();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 28,
      height: 28,
      child: Center(
        child: CustomPaint(
          size: Size(22, 20),
          painter: _TonDiamondPainter(),
        ),
      ),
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

  List<({
    int peerId,
    String title,
    String subtitle,
    int colorIndex,
    String initials,
    bool hasAvatar,
  })> _collectRecipients(String q) {
    final seen = <int>{};
    final out = <({
      int peerId,
      String title,
      String subtitle,
      int colorIndex,
      String initials,
      bool hasAvatar,
    })>[];
    final selfId = widget.store.session.selfId;

    void addPeer({
      required int peerId,
      required String title,
      required String subtitle,
      required int colorIndex,
      required String initials,
      required bool hasAvatar,
    }) {
      if (peerId == 0 || peerId == selfId || !seen.add(peerId)) {
        return;
      }
      final trimmed = title.trim();
      if (trimmed.isEmpty) {
        return;
      }
      if (q.isNotEmpty && !trimmed.toLowerCase().contains(q)) {
        return;
      }
      out.add((
        peerId: peerId,
        title: trimmed,
        subtitle: subtitle,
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
        subtitle: d.isOnline ? 'online' : 'last seen recently',
        colorIndex: d.colorIndex,
        initials: d.initials,
        hasAvatar: d.hasAvatar,
      );
    }
    for (final c in widget.store.contacts) {
      addPeer(
        peerId: c.peerId,
        title: c.name,
        subtitle: c.isOnline ? 'online' : 'last seen recently',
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
          subtitle: 'last seen recently',
          colorIndex: g.colorIndex,
          initials: g.initials,
          hasAvatar: g.hasAvatar,
        );
      }
    }
    out.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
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
        : 'Yourself';

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final users = _collectRecipients(q);
        final grouped = <String,
            List<({
              int peerId,
              String title,
              String subtitle,
              int colorIndex,
              String initials,
              bool hasAvatar,
            })>>{};
        for (final u in users) {
          final first = u.title.characters.first.toUpperCase();
          final isLetter = RegExp(r'^[A-ZА-ЯЁ0-9]$').hasMatch(first);
          final key = isLetter ? first : '#';
          grouped.putIfAbsent(key, () => []).add(u);
        }
        final sortedKeys = grouped.keys.toList()
          ..sort((a, b) {
            if (a == '#') return 1;
            if (b == '#') return -1;
            return a.compareTo(b);
          });

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Send a Gift',
          width: 416,
          maxHeight: 600,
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
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                  children: <Widget>[
                    if (selfId != 0 &&
                        (q.isEmpty ||
                            selfName.toLowerCase().contains(q) ||
                            'yourself'.contains(q))) ...<Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
                        child: Text(
                          'This is You',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 13.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      ExteraSectionCard(
                        palette: p,
                        radius: 18,
                        margin: EdgeInsets.zero,
                        showDividers: false,
                        children: <Widget>[
                          ExteraSettingsRow(
                            palette: p,
                            fontFamily: fontFamily,
                            leading: PeerAvatar(
                              size: 40,
                              colorIndex: widget.store.session.selfColorIndex,
                              initials: SettingsRootPage._initials(selfName),
                              store: widget.store,
                              peerId: selfId,
                              hasAvatar: true,
                              avatarCorners: 999,
                            ),
                            title: selfName,
                            subtitle: 'buy yourself a gift',
                            minHeight: 58,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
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
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (q.isEmpty) ...<Widget>[
                      ExteraSectionCard(
                        palette: p,
                        radius: 18,
                        margin: const EdgeInsets.only(bottom: 10),
                        children: <Widget>[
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
                              widget.store.resolveUsername('PremiumBot');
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
                    ],
                    if (sortedKeys.isEmpty)
                      Padding(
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
                    else
                      for (final key in sortedKeys) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
                          child: Text(
                            key,
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 13.0,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        for (final d in grouped[key]!)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: ExteraSectionCard(
                              palette: p,
                              radius: 18,
                              margin: EdgeInsets.zero,
                              showDividers: false,
                              children: <Widget>[
                                ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  leading: PeerAvatar(
                                    size: 40,
                                    colorIndex: d.colorIndex,
                                    initials: d.initials,
                                    store: widget.store,
                                    peerId: d.peerId,
                                    hasAvatar: d.hasAvatar,
                                    avatarCorners: 999,
                                  ),
                                  title: d.title,
                                  subtitle: d.subtitle,
                                  trailing: SolarIcon(
                                    'more',
                                    size: 17,
                                    color: p.iconSecondary,
                                  ),
                                  minHeight: 56,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  onTap: () {
                                    final navCtx =
                                        Navigator.of(context).context;
                                    Navigator.of(context).pop();
                                    showSendStarGiftModal(
                                      navCtx,
                                      widget.store,
                                      peerId: d.peerId,
                                      peerTitle: d.title,
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 4),
                      ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
