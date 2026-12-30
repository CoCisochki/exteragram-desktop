import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../widgets/addlist_dialog.dart';
import '../widgets/boosts_modal.dart';
import '../widgets/extera_settings_modal.dart';
import '../widgets/instant_view_modal.dart';
import '../widgets/mini_app_launcher.dart';
import '../widgets/peer_avatar.dart';
import '../widgets/profile_modal.dart';
import '../widgets/solar_icon.dart';
import '../widgets/star_gift_detail_modal.dart';
import '../widgets/sticker_pack_preview_modal.dart';
import '../widgets/wallet_modal.dart';
import 'url_launcher.dart';

/// Unified in-app router for Telegram deeplinks (`tg://`, `tc://`, `https://t.me/...`,
/// `<bot>.t.me/...`, `*.ton`), forwarding MTProto resolution to the C++ core and
/// displaying corresponding native-styled Flutter modals/views.
class TelegramDeeplinks {
  TelegramDeeplinks._();

  static final RegExp _subdomainTmeRe = RegExp(
    r'^(?:https?:\/\/)?[a-z0-9_]{2,}\.t\.me(?:\/|\?|#|$)',
    caseSensitive: false,
  );
  static final RegExp _tonSiteRe = RegExp(
    r'^(?:https?:\/\/)?[^\/@:]+\.ton(?:\/|$)',
    caseSensitive: false,
  );

  static bool isTelegramUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('tg://') ||
        lower.startsWith('tc://') ||
        lower.startsWith('tonsite://')) {
      return true;
    }
    final normalized = (lower.startsWith('http://') || lower.startsWith('https://'))
        ? trimmed
        : 'https://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri != null) {
      final host = uri.host.toLowerCase();
      if (host == 't.me' ||
          host == 'www.t.me' ||
          host == 'telegram.me' ||
          host == 'www.telegram.me' ||
          host == 'telegram.dog' ||
          host == 'www.telegram.dog') {
        return true;
      }
    }
    return _subdomainTmeRe.hasMatch(trimmed) || _tonSiteRe.hasMatch(trimmed);
  }

  static Future<bool> open(
    BuildContext? context,
    ChatStore store,
    String rawUrl,
  ) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (isTelegramUrl(trimmed)) {
      store.openTelegramUrl(trimmed);
      return true;
    }
    return launchOsExternalUrl(trimmed);
  }

  static void handleBridgeEvent(
    BuildContext context,
    ChatStore store,
    String kind,
    Map<String, dynamic> payload,
  ) {
    if (kind == 'chat_invite_info') {
      _showInviteJoinDialog(context, store, payload);
      return;
    }
    if (kind == 'deeplink_unique_gift') {
      final err = payload['error'] as String? ?? '';
      final rawGift = payload['gift'];
      if (err.isNotEmpty || rawGift is! Map<String, dynamic>) {
        store.showToast(
          err.isNotEmpty ? 'Gift unavailable: $err' : 'Collectible gift not found',
        );
        return;
      }
      final gift = StarGiftItem.fromJson(rawGift);
      StarGiftDetailModal.show(
        context,
        store,
        gift,
        peerId: store.session.selfId,
      );
      return;
    }
    if (kind != 'deeplink_action') {
      return;
    }
    final type = payload['type'] as String? ?? '';
    switch (type) {
      case 'sticker_set':
        final setName = payload['set'] as String? ?? '';
        if (setName.isNotEmpty) {
          showStickerPackPreviewModal(
            context,
            store,
            shortName: setName,
            autoLoad: false,
          );
        }
        break;
      case 'addlist':
        final slug = payload['slug'] as String? ?? '';
        if (slug.isNotEmpty) {
          showAddlistFolderDialog(context, store, slug);
        }
        break;
      case 'boost':
        final peerId = parseUint64Id(payload['peerId']);
        if (peerId != 0) {
          showBoostsModal(context, store, peerId);
        }
        break;
      case 'giftcode':
        final slug = payload['slug'] as String? ?? '';
        if (slug.isNotEmpty) {
          store.giftCodeAction(slug, apply: false);
          _showGiftCodeDialog(context, store, slug);
        }
        break;
      case 'open_profile':
        final peerId = parseUint64Id(payload['peerId']);
        if (peerId != 0) {
          showPeerProfileModal(context, store, peerId: peerId);
        }
        break;
      case 'mini_app':
        final peerId = parseUint64Id(payload['peerId']);
        final startParam = payload['startParam'] as String? ?? '';
        if (peerId != 0) {
          launchInlineWebApp(
            store,
            botPeerId: peerId,
            chatPeerId: store.activePeerId != 0 ? store.activePeerId : peerId,
            startParam: startParam,
          );
        }
        break;
      case 'bot_start':
        final peerId = parseUint64Id(payload['peerId']);
        final startParam = payload['startParam'] as String? ?? '';
        if (peerId != 0 && startParam.isNotEmpty) {
          final isBotPayload =
              payload['peerKind'] == 'bot' || payload['isBot'] == true;
          String? knownKind;
          if (store.peerInfo?.peerId == peerId) {
            knownKind = store.peerInfo!.peerKind;
          } else {
            for (final d in store.dialogs) {
              if (d.peerId == peerId) {
                knownKind = d.peerKind;
                break;
              }
            }
          }
          if (isBotPayload || knownKind == 'bot') {
            store.bridge.sendText(peerId, '/start $startParam');
          } else if (knownKind != null) {
            store.showToast('Refused /start: peer is not a bot');
          } else {
            _showBotStartConfirmDialog(context, store, peerId, startParam);
          }
        }
        break;
      case 'iv':
        final url = payload['url'] as String? ?? '';
        if (url.isNotEmpty) {
          InstantViewModal.show(context, store, url);
        }
        break;
      case 'share':
        _showShareLinkDialog(
          context,
          store,
          url: payload['url'] as String? ?? '',
          text: payload['text'] as String? ?? '',
        );
        break;
      case 'proxy':
        _showProxyConfirmDialog(context, store, payload);
        break;
      case 'invoice':
        final slug = payload['slug'] as String? ?? '';
        store.showToast(
          slug.isNotEmpty
              ? 'In-app invoices are not supported yet ($slug)'
              : 'In-app invoices are not supported yet',
        );
        break;
      case 'auction':
        final slug = payload['slug'] as String? ?? '';
        store.showToast(
          slug.isNotEmpty
              ? 'Gift auctions are not supported yet ($slug)'
              : 'Gift auctions are not supported yet',
        );
        break;
      case 'stars':
        showExteraSettingsModal(context, store, initialPage: 'stars');
        break;
      case 'premium':
        showExteraSettingsModal(context, store, initialPage: 'premium');
        break;
      case 'wallet':
        showWalletModal(context, store);
        break;
      case 'settings':
        showExteraSettingsModal(context, store);
        break;
      case 'invite_requested':
        store.showToast('Join request sent');
        break;
      case 'invite_webview':
        final botId = parseUint64Id(payload['botId']);
        if (botId != 0) {
          launchInlineWebApp(store, botPeerId: botId, chatPeerId: botId);
        }
        break;
      case 'external':
        final url = payload['url'] as String? ?? '';
        if (url.isNotEmpty) {
          unawaited(launchOsExternalUrl(url));
        }
        break;
      case 'error':
        final err = payload['error'] as String? ?? 'Action failed';
        store.showToast(err);
        break;
      default:
        break;
    }
  }

  static Future<void> _showInviteJoinDialog(
    BuildContext context,
    ChatStore store,
    Map<String, dynamic> info,
  ) {
    final p = store.palette;
    final c = store.config;
    final ff = ExteraTypography.fontFamily(c.fontMode);
    final hash = info['hash'] as String? ?? '';
    final title = info['title'] as String? ?? 'Telegram Chat';
    final about = info['about'] as String? ?? '';
    final count = (info['participantsCount'] as num?)?.toInt() ?? 0;
    final isChannel = info['isChannel'] as bool? ?? false;
    final isRequestNeeded = info['isRequestNeeded'] as bool? ?? false;
    final kindLabel = isChannel ? 'subscribers' : 'members';

    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: c,
        title: isChannel ? 'Channel Invite' : 'Group Invite',
        fontFamily: ff,
        width: 380,
        maxHeight: 380,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  isChannel ? 'channel' : 'group',
                  size: 26,
                  color: p.accent,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              if (count > 0) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  '$count $kindLabel',
                  style: TextStyle(
                    fontFamily: ff,
                    fontSize: 12.5,
                    color: p.textSecondary,
                  ),
                ),
              ],
              if (about.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  about,
                  textAlign: TextAlign.center,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                    fontSize: 13,
                    height: 1.35,
                    color: p.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Cancel',
                      height: 40,
                      onTap: () => Navigator.of(dlgCtx).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: ff,
                      label: isRequestNeeded
                          ? 'Request to Join'
                          : (isChannel ? 'Join Channel' : 'Join Group'),
                      height: 40,
                      onTap: () {
                        Navigator.of(dlgCtx).pop();
                        store.importChatInvite(hash);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _showShareLinkDialog(
    BuildContext context,
    ChatStore store, {
    required String url,
    required String text,
  }) {
    final p = store.palette;
    final c = store.config;
    final ff = ExteraTypography.fontFamily(c.fontMode);
    final payloadText = [
      if (text.trim().isNotEmpty) text.trim(),
      if (url.trim().isNotEmpty) url.trim(),
    ].join('\n');
    final peers = store.dialogs.take(40).toList(growable: false);

    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: c,
        title: 'Share Link',
        fontFamily: ff,
        width: 380,
        maxHeight: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.inBubble,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  payloadText,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: ff,
                    fontSize: 12.5,
                    color: p.textSecondary,
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: peers.length,
                itemBuilder: (ctx, idx) {
                  final d = peers[idx];
                  return InkWell(
                    onTap: () {
                      Navigator.of(dlgCtx).pop();
                      if (payloadText.isNotEmpty) {
                        store.bridge.sendText(d.peerId, payloadText);
                        store.showToast('Shared to ${d.title}');
                      }
                      store.openChat(d.peerId);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: <Widget>[
                          PeerAvatar(
                            size: 36,
                            colorIndex: d.colorIndex,
                            initials: d.initials,
                            avatarCorners: c.avatarCorners,
                            store: store,
                            peerId: d.peerId,
                            hasAvatar: d.hasAvatar,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              d.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: ff,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: ExteraTonalButton(
                palette: p,
                fontFamily: ff,
                label: 'Copy Link',
                height: 38,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: payloadText));
                  Navigator.of(dlgCtx).pop();
                  store.showToast('Copied to clipboard');
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _showBotStartConfirmDialog(
    BuildContext context,
    ChatStore store,
    int peerId,
    String startParam,
  ) {
    final p = store.palette;
    final c = store.config;
    final ff = ExteraTypography.fontFamily(c.fontMode);
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: c,
        title: 'Start Bot',
        fontFamily: ff,
        width: 360,
        maxHeight: 240,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Send "/start $startParam" to peer $peerId?',
                style: TextStyle(
                  fontFamily: ff,
                  fontSize: 13.5,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Cancel',
                      height: 38,
                      onTap: () => Navigator.of(dlgCtx).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Send',
                      height: 38,
                      onTap: () {
                        Navigator.of(dlgCtx).pop();
                        store.bridge.sendText(peerId, '/start $startParam');
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _showProxyConfirmDialog(
    BuildContext context,
    ChatStore store,
    Map<String, dynamic> data,
  ) {
    final p = store.palette;
    final c = store.config;
    final ff = ExteraTypography.fontFamily(c.fontMode);
    final kind = data['kind'] as String? ?? 'socks';
    final server = data['server'] as String? ?? '';
    final port = (data['port'] as num?)?.toInt() ?? 0;
    final user = data['user'] as String? ?? '';
    final pass = data['pass'] as String? ?? '';
    final secret = data['secret'] as String? ?? '';
    if (server.isEmpty || port <= 0) {
      store.showToast('Invalid proxy link');
      return Future<void>.value();
    }
    final isMtproto = kind == 'proxy' || secret.isNotEmpty;

    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: c,
        title: isMtproto ? 'Add MTProto Proxy' : 'Add SOCKS5 Proxy',
        fontFamily: ff,
        width: 360,
        maxHeight: 280,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Server: $server:$port',
                style: TextStyle(
                  fontFamily: ff,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Cancel',
                      height: 38,
                      onTap: () => Navigator.of(dlgCtx).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Connect',
                      height: 38,
                      onTap: () {
                        Navigator.of(dlgCtx).pop();
                        store.addProxy(
                          type: isMtproto ? 'mtproto' : 'socks5',
                          host: server,
                          port: port,
                          user: isMtproto ? '' : user,
                          password: isMtproto ? secret : pass,
                          enableNow: true,
                        );
                        store.showToast('Connecting proxy...');
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _showGiftCodeDialog(
    BuildContext context,
    ChatStore store,
    String slug,
  ) {
    final p = store.palette;
    final c = store.config;
    final ff = ExteraTypography.fontFamily(c.fontMode);
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => AnimatedBuilder(
        animation: store,
        builder: (_, __) {
          final info = store.giftCodeInfo;
          final ready = info != null && info.slug == slug;
          return ExteraDialogShell(
            palette: p,
            config: c,
            title: 'Telegram Premium Gift',
            fontFamily: ff,
            width: 360,
            maxHeight: 280,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (!ready)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: p.accent,
                        ),
                      ),
                    )
                  else if (info.error.isNotEmpty)
                    Text(
                      info.error,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: ff, color: p.danger),
                    )
                  else ...<Widget>[
                    Text(
                      '${info.months} ${info.months == 1 ? 'month' : 'months'} of Telegram Premium',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: ff,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    if (info.fromName.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        'From: ${info.fromName}',
                        style: TextStyle(
                          fontFamily: ff,
                          fontSize: 13,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Close',
                          height: 38,
                          onTap: () => Navigator.of(dlgCtx).pop(),
                        ),
                      ),
                      if (ready && info.error.isEmpty && info.usedDate == 0) ...<Widget>[
                        const SizedBox(width: 10),
                        Expanded(
                          child: ExteraPrimaryButton(
                            palette: p,
                            fontFamily: ff,
                            label: 'Redeem',
                            height: 38,
                              onTap: () {
                                Navigator.of(dlgCtx).pop();
                                store.giftCodeAction(slug, apply: true);
                              },
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
