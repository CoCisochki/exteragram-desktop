import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../bridge/native_bridge.dart';
import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/controllers/secret_chats_controller.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../extera_m3_controls.dart';
import '../peer_avatar.dart';
import '../solar_icon.dart';
import 'secret_key_fingerprint_dialog.dart';

Future<void> showSecretChatsModal(BuildContext context, ChatStore store, {int? initialStartUserId}) =>
    showExteraDialog<void>(
      context: context,
      builder: (_) => _SecretChatsModal(store: store, initialStartUserId: initialStartUserId),
    );

class _SecretChatsModal extends StatefulWidget {
  const _SecretChatsModal({required this.store, this.initialStartUserId});
  final ChatStore store;
  final int? initialStartUserId;

  @override
  State<_SecretChatsModal> createState() => _SecretChatsModalState();
}

class _SecretChatsModalState extends State<_SecretChatsModal> {
  static int _mediaPickSeq = 950000;
  late final SecretChatsController _ctrl;
  late final FocusNode _composerFocus;
  final TextEditingController _composerCtrl = TextEditingController();
  final TextEditingController _pickerSearchCtrl = TextEditingController();
  final ScrollController _msgScrollCtrl = ScrollController();
  StreamSubscription<BridgeJsonEvent>? _mediaPickSub;
  bool _pickingContact = false;
  int _lastMsgCount = 0;
  String? _lastChatId;

  @override
  void initState() {
    super.initState();
    _composerFocus = FocusNode(onKeyEvent: _handleComposerKey);
    _ctrl = SecretChatsController(store: widget.store, initialStartUserId: widget.initialStartUserId);
    _ctrl.addListener(_onStateChanged);
  }

  @override
  void dispose() {
    _mediaPickSub?.cancel();
    _ctrl.removeListener(_onStateChanged);
    _ctrl.dispose();
    _composerCtrl.dispose();
    _pickerSearchCtrl.dispose();
    _msgScrollCtrl.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  KeyEventResult _handleComposerKey(FocusNode _, KeyEvent event) {
    final hw = HardwareKeyboard.instance;
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
        !hw.isShiftPressed && !hw.isControlPressed && !hw.isMetaPressed) {
      _sendCurrent();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onStateChanged() {
    final chatId = _ctrl.selectedChatId, count = _ctrl.messages.length;
    if (chatId != _lastChatId || count > _lastMsgCount) {
      _lastChatId = chatId;
      _lastMsgCount = count;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_msgScrollCtrl.hasClients) return;
        _msgScrollCtrl.animateTo(_msgScrollCtrl.position.maxScrollExtent, duration: const Duration(milliseconds: 160), curve: Curves.easeOutCubic);
      });
    } else {
      _lastMsgCount = count;
    }
  }

  String _ff() => ExteraTypography.fontFamily(widget.store.config.fontMode);
  TextStyle _ts(Color c, double size, {FontWeight weight = FontWeight.w400}) =>
      TextStyle(color: c, fontSize: size, fontWeight: weight, fontFamily: _ff(), fontFamilyFallback: ExteraTypography.fallbackChain);

  DialogItem? _dialogForUser(int userId) {
    if (userId == 0) return null;
    for (final d in widget.store.dialogs) { if (d.peerId == userId) return d; }
    return null;
  }

  List<DialogItem> _filteredContacts() {
    final q = _pickerSearchCtrl.text.trim().toLowerCase();
    final seen = <int>{};
    return widget.store.dialogs
        .where((d) => d.peerKind == 'user' && !d.isSelf && d.peerId > 0 && seen.add(d.peerId) && (q.isEmpty || d.title.toLowerCase().contains(q)))
        .toList(growable: false);
  }

  String _formatClock(int unixSec) {
    if (unixSec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  void _sendCurrent() {
    final text = _composerCtrl.text;
    if (text.trim().isEmpty) return;
    _composerCtrl.clear();
    _ctrl.sendMessage(text);
    _composerFocus.requestFocus();
  }

  void _pickAndSendMedia() {
    if (_ctrl.selectedChat?.isReady != true) return;
    _mediaPickSub?.cancel();
    final reqId = ++_mediaPickSeq;
    _mediaPickSub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'file_picked') return;
      if ((event.payload['requestId'] as num?)?.toInt() != reqId) return;
      _mediaPickSub?.cancel();
      _mediaPickSub = null;
      final paths = (event.payload['paths'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<String>()
          .where((s) => s.trim().isNotEmpty)
          .toList(growable: false);
      if (!mounted || paths.isEmpty) return;
      final caption = _composerCtrl.text;
      if (caption.trim().isNotEmpty) _composerCtrl.clear();
      _ctrl.sendMedia(paths.first.trim(), caption: caption);
      _composerFocus.requestFocus();
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: false);
  }

  void _showPhotoPreview(SecretMessageItem msg) {
    if (!msg.hasLocalMedia) return;
    final p = widget.store.palette;
    showExteraDialog<void>(
      context: context,
      builder: (ctx) => ExteraDialogShell(
        palette: p, config: widget.store.config, title: msg.mediaName.isNotEmpty ? msg.mediaName : 'Photo',
        fontFamily: _ff(), width: 720, maxHeight: 620,
        headerActions: <Widget>[
          IconButton(
            tooltip: 'Open externally',
            onPressed: () => _ctrl.openMedia(msg),
            icon: SolarIcon('external', size: 18, color: p.iconSecondary),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Flexible(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(msg.mediaPath), fit: BoxFit.contain,
                  cacheWidth: 1376,
                  errorBuilder: (_, __, ___) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Image file unavailable', style: _ts(p.textMuted, 13)),
                  ),
                ),
              ),
            ),
            if (msg.text.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(msg.text, textAlign: TextAlign.center, style: _ts(p.textSecondary, 13)),
            ],
          ]),
        ),
      ),
    );
  }

  Future<void> _confirmClearHistory(SecretChatItem chat) async {
    if (await _showConfirm(title: 'Clear History', body: 'Delete all messages in this secret chat with ${chat.displayTitle}?', confirmLabel: 'Clear History') == true) _ctrl.clearHistory(chat.chatId);
  }

  Future<void> _confirmDiscardChat(SecretChatItem chat, {bool isDecline = false}) async {
    var deleteHistory = true;
    final ok = await _showConfirm(
      title: isDecline ? 'Decline Secret Chat' : 'End Secret Chat',
      body: isDecline ? 'Decline the encrypted chat request from ${chat.displayTitle}?' : 'End this secret chat with ${chat.displayTitle}?',
      confirmLabel: isDecline ? 'Decline' : 'End Chat', includeDeleteToggle: !isDecline, onToggleDelete: (v) => deleteHistory = v,
    );
    if (ok == true) _ctrl.discardChat(chat.chatId, deleteHistory: isDecline ? true : deleteHistory);
  }

  Future<bool?> _showConfirm({required String title, required String body, required String confirmLabel, bool includeDeleteToggle = false, ValueChanged<bool>? onToggleDelete}) {
    var checked = true; final p = widget.store.palette;
    return showExteraDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => ExteraDialogShell(
          palette: p, config: widget.store.config, title: title, fontFamily: _ff(), width: 396, maxHeight: includeDeleteToggle ? 290 : 250,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
              Text(body, style: _ts(p.textSecondary, 13.4).copyWith(height: 1.4)),
              if (includeDeleteToggle) ...<Widget>[
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () { setLocal(() => checked = !checked); onToggleDelete?.call(checked); },
                  child: Row(children: <Widget>[
                    Checkbox(value: checked, activeColor: p.danger, onChanged: (v) { final next = v ?? true; setLocal(() => checked = next); onToggleDelete?.call(next); }),
                    Expanded(child: Text('Delete local message history', style: _ts(p.textPrimary, 13.0))),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              Row(children: <Widget>[
                Expanded(child: ExteraTonalButton(palette: p, fontFamily: _ff(), label: 'Cancel', height: 40, onTap: () => Navigator.of(ctx).pop(false))),
                const SizedBox(width: 10),
                Expanded(child: ExteraDangerButton(palette: p, fontFamily: _ff(), label: confirmLabel, height: 40, onTap: () => Navigator.of(ctx).pop(true))),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _peerAvatar(double size, {required int peerId, required int colorIndex, required String initials, required bool hasAvatar}) =>
      PeerAvatar(size: size, colorIndex: colorIndex, initials: initials, avatarCorners: widget.store.config.avatarCorners, store: widget.store, peerId: peerId, hasAvatar: hasAvatar);

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette, bodyHeight = math.min(560.0, math.max(360.0, MediaQuery.sizeOf(context).height - 130));
    return ListenableBuilder(
      listenable: _ctrl,
      builder: (context, _) {
        final active = _ctrl.selectedChat;
        return ExteraDialogShell(
          palette: p, config: widget.store.config, title: 'Secret Chats', fontFamily: _ff(), width: 880, maxHeight: bodyHeight + 76,
          headerActions: <Widget>[IconButton(tooltip: 'Refresh', onPressed: _ctrl.loadingList ? null : _ctrl.refreshList, icon: SolarIcon('history', size: 18, color: p.iconSecondary))],
          child: SizedBox(
            height: bodyHeight,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
              SizedBox(width: 272, child: _buildLeftPane(p)),
              VerticalDivider(width: 1, thickness: 0.75, color: p.divider),
              Expanded(child: active == null ? _buildNoSelection(p) : _buildRightPane(p, active)),
            ]),
          ),
        );
      },
    );
  }

  Widget _buildLeftPane(ExteraPalette p) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: _pickingContact
                ? Row(children: <Widget>[
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () { _pickerSearchCtrl.clear(); setState(() => _pickingContact = false); },
                      icon: SolarIcon('back', size: 18, color: p.iconSecondary),
                    ),
                    Expanded(child: ExteraSearchBar(controller: _pickerSearchCtrl, palette: p, fontFamily: _ff(), hintText: 'Filter contacts', autofocus: true, onChanged: (_) => setState(() {}))),
                  ])
                : ExteraTonalButton(palette: p, fontFamily: _ff(), icon: 'add', label: 'New Secret Chat', height: 38, onTap: () => setState(() => _pickingContact = true)),
          ),
          Divider(height: 1, thickness: 0.75, color: p.divider),
          Expanded(child: _pickingContact ? _buildContactPicker(p) : _buildChatList(p)),
        ],
      );

  Widget _buildContactPicker(ExteraPalette p) {
    final contacts = _filteredContacts();
    if (contacts.isEmpty) {
      return Center(child: Padding(padding: const EdgeInsets.all(20), child: Text('No direct contacts found.', textAlign: TextAlign.center, style: _ts(p.textMuted, 13))));
    }
    return ListView.builder(
      itemCount: contacts.length,
      itemBuilder: (_, i) {
        final d = contacts[i];
        return ExteraSpringTap(
          onTap: () { _pickerSearchCtrl.clear(); setState(() => _pickingContact = false); _ctrl.requestSecretChat(d.peerId); },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: <Widget>[
              _peerAvatar(36, peerId: d.peerId, colorIndex: d.colorIndex, initials: d.initials, hasAvatar: d.hasAvatar),
              const SizedBox(width: 10),
              Expanded(child: Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(p.textPrimary, 13.5, weight: FontWeight.w500))),
              SolarIcon('privacy', size: 15, color: p.textMuted),
            ]),
          ),
        );
      },
    );
  }

  Widget _buildChatList(ExteraPalette p) {
    final chats = _ctrl.chats;
    if (_ctrl.loadingList && chats.isEmpty) {
      return Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)));
    }
    if (chats.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            SolarIcon('privacy', size: 34, color: p.textMuted),
            const SizedBox(height: 10),
            Text('No secret chats', style: _ts(p.textPrimary, 14, weight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text('Start one from the button above.', textAlign: TextAlign.center, style: _ts(p.textMuted, 12.2)),
          ]),
        ),
      );
    }
    return ListView.builder(itemCount: chats.length, itemBuilder: (_, i) => _buildChatRow(p, chats[i]));
  }

  Widget _buildChatRow(ExteraPalette p, SecretChatItem chat) {
    final d = _dialogForUser(chat.peerUserIdInt);
    final subtitle = chat.typing ? 'typing...' : chat.isRequested ? 'Encryption requested' : chat.isWaiting ? 'Waiting for peer...' : chat.isDiscarded ? 'Chat ended' : (chat.lastText.isNotEmpty ? chat.lastText : 'Encrypted chat');
    final subColor = (chat.typing || chat.isRequested) ? p.accent : (chat.isDiscarded ? p.danger : p.textSecondary);
    return ExteraSpringTap(
      pressScale: 0.985,
      onTap: () => _ctrl.selectChat(chat.chatId),
      child: Container(
        color: chat.chatId == _ctrl.selectedChatId ? p.selectedRowSoft : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(children: <Widget>[
          Stack(clipBehavior: Clip.none, children: <Widget>[
            _peerAvatar(40, peerId: chat.peerUserIdInt, colorIndex: d?.colorIndex ?? chat.peerUserIdInt.abs() % 7, initials: chat.initials, hasAvatar: d?.hasAvatar ?? false),
            Positioned(right: -2, bottom: -2, child: Container(padding: const EdgeInsets.all(2.5), decoration: BoxDecoration(color: chat.isReady ? p.accent : p.textMuted, shape: BoxShape.circle), child: SolarIcon('privacy', size: 10, color: chat.isReady ? p.onAccent : p.settingsCanvas))),
          ]),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Row(children: <Widget>[
                Expanded(child: Text(chat.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(p.textPrimary, 13.5, weight: FontWeight.w500))),
                if (chat.updatedAt > 0) ...<Widget>[const SizedBox(width: 6), Text(_formatClock(chat.updatedAt), style: _ts(p.textMuted, 11.2))],
              ]),
              const SizedBox(height: 2),
              Row(children: <Widget>[
                Expanded(child: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(subColor, 12.2))),
                if (chat.ttlSeconds > 0) ...<Widget>[
                  const SizedBox(width: 4), SolarIcon('autodelete', size: 12, color: p.textMuted), const SizedBox(width: 2),
                  Text(formatSecretTtl(chat.ttlSeconds, short: true), style: _ts(p.textMuted, 10.6)),
                ],
                if (chat.unreadCount > 0) ...<Widget>[
                  const SizedBox(width: 6),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5), decoration: BoxDecoration(color: p.unreadBadge, borderRadius: BorderRadius.circular(10)), child: Text('${chat.unreadCount}', style: _ts(p.onAccent, 10.8, weight: FontWeight.w600))),
                ],
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _buildNoSelection(ExteraPalette p) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Container(width: 60, height: 60, decoration: BoxDecoration(color: p.accentSoft, shape: BoxShape.circle), child: Center(child: SolarIcon('privacy', size: 28, color: p.accent))),
            const SizedBox(height: 14),
            Text('End-to-end encrypted chats', style: _ts(p.textPrimary, 15.5, weight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text('Messages are bound to this device and are not stored in the cloud.', textAlign: TextAlign.center, style: _ts(p.textSecondary, 13)),
          ]),
        ),
      );

  Widget _buildRightPane(ExteraPalette p, SecretChatItem chat) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildChatHeader(p, chat),
          Divider(height: 1, thickness: 0.75, color: p.divider),
          if (chat.isRequested) Expanded(child: _buildRequestedCard(p, chat))
          else if (chat.isWaiting) Expanded(child: _buildWaitingCard(p, chat))
          else ...<Widget>[
            Expanded(child: _buildTimeline(p, chat)),
            if (_ctrl.replyTo != null && chat.isReady) _buildReplyBar(p, _ctrl.replyTo!),
            Divider(height: 1, thickness: 0.75, color: p.divider),
            chat.isReady ? _buildComposer(p) : _buildDiscardedFooter(p, chat),
          ],
        ],
      );

  Widget _buildChatHeader(ExteraPalette p, SecretChatItem chat) {
    final d = _dialogForUser(chat.peerUserIdInt);
    final status = chat.typing ? 'typing...' : chat.isReady ? 'End-to-end encrypted' : chat.isRequested ? 'Incoming encryption request' : chat.isWaiting ? 'Waiting for peer' : 'Secret chat ended';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
      child: Row(children: <Widget>[
        _peerAvatar(36, peerId: chat.peerUserIdInt, colorIndex: d?.colorIndex ?? chat.peerUserIdInt.abs() % 7, initials: chat.initials, hasAvatar: d?.hasAvatar ?? false),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Row(children: <Widget>[
              SolarIcon('privacy', size: 14, color: chat.isReady ? p.accent : p.textMuted), const SizedBox(width: 5),
              Flexible(child: Text(chat.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(p.textPrimary, 14, weight: FontWeight.w600))),
            ]),
            Text(status, style: _ts(chat.typing ? p.accent : p.textSecondary, 11.8)),
          ]),
        ),
        if (chat.isReady) ...<Widget>[
          _buildTtlMenu(p, chat),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Encryption Key',
            onPressed: () => showSecretKeyFingerprintDialog(context, widget.store, peerTitle: chat.displayTitle, keyFingerprintHex: chat.keyFingerprintHex),
            icon: SolarIcon('settings_privacy', size: 18, color: p.iconSecondary),
          ),
          Builder(
            builder: (btnCtx) => IconButton(
              tooltip: 'More',
              icon: SolarIcon('more', size: 18, color: p.iconSecondary),
              onPressed: () async {
                final box = btnCtx.findRenderObject() as RenderBox?;
                final anchor = box != null
                    ? box.localToGlobal(Offset(box.size.width, box.size.height))
                    : Offset.zero;
                final cfg = widget.store.config;
                final v = await showExteraGlassMenu<String>(
                  context: btnCtx,
                  anchorGlobal: anchor,
                  palette: p,
                  surfaceStyle: cfg.glassSurfaceStyle,
                  outlineStyle: cfg.glassOutlineStyle,
                  menuStyle: cfg.messageMenuStyle,
                  fontFamily: _ff(),
                  options: <({
                    String value,
                    String label,
                    bool selected,
                    String? icon,
                  })>[
                    if (_ctrl.hasClearableMessages)
                      (
                        value: 'clear',
                        label: 'Clear History',
                        selected: false,
                        icon: 'delete',
                      ),
                    (
                      value: 'end',
                      label: 'End Secret Chat',
                      selected: false,
                      icon: 'close',
                    ),
                  ],
                );
                if (!mounted) return;
                if (v == 'clear') _confirmClearHistory(chat);
                if (v == 'end') _confirmDiscardChat(chat);
              },
            ),
          ),
        ],
      ]),
    );
  }

  Widget _buildTtlMenu(ExteraPalette p, SecretChatItem chat) => Builder(
        builder: (btnCtx) => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () async {
              final box = btnCtx.findRenderObject() as RenderBox?;
              final anchor = box != null
                  ? box.localToGlobal(Offset(box.size.width, box.size.height))
                  : Offset.zero;
              final cfg = widget.store.config;
              final ttl = await showExteraGlassMenu<int>(
                context: btnCtx,
                anchorGlobal: anchor,
                palette: p,
                surfaceStyle: cfg.glassSurfaceStyle,
                outlineStyle: cfg.glassOutlineStyle,
                menuStyle: cfg.messageMenuStyle,
                fontFamily: _ff(),
                options: kSecretTtlOptions
                    .map(
                      (sec) => (
                        value: sec,
                        label: formatSecretTtl(sec),
                        selected: sec == chat.ttlSeconds,
                        icon: sec == chat.ttlSeconds ? 'check' : null,
                      ),
                    )
                    .toList(growable: false),
              );
              if (ttl != null && mounted) _ctrl.setTtl(chat.chatId, ttl);
            },
            child: Tooltip(
              message: 'Self-destruct timer',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: chat.ttlSeconds > 0 ? p.accentSoft : p.searchBg, borderRadius: BorderRadius.circular(14)),
                child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                  SolarIcon('autodelete', size: 15, color: chat.ttlSeconds > 0 ? p.accent : p.iconSecondary), const SizedBox(width: 5),
                  Text(formatSecretTtl(chat.ttlSeconds, short: true), style: _ts(chat.ttlSeconds > 0 ? p.accent : p.textSecondary, 12.2, weight: FontWeight.w500)),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _buildStateCard(ExteraPalette p, {required Widget hero, required String title, required String body, Widget? primary, required Widget danger}) =>
      Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 360), margin: const EdgeInsets.all(24), padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(color: p.settingsCard, borderRadius: BorderRadius.circular(20)),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            hero, const SizedBox(height: 13),
            Text(title, textAlign: TextAlign.center, style: _ts(p.textPrimary, 15.2, weight: FontWeight.w600)), const SizedBox(height: 6),
            Text(body, textAlign: TextAlign.center, style: _ts(p.textSecondary, 12.9)), const SizedBox(height: 18),
            if (primary != null) ...<Widget>[primary, const SizedBox(height: 8)],
            danger,
          ]),
        ),
      );

  Widget _buildRequestedCard(ExteraPalette p, SecretChatItem chat) => _buildStateCard(
        p,
        hero: SolarIcon('two_step', size: 38, color: p.accent),
        title: chat.displayTitle,
        body: 'wants to start an encrypted secret chat on this device.',
        primary: ExteraPrimaryButton(palette: p, fontFamily: _ff(), icon: 'privacy', label: 'Accept Encryption', onTap: () => _ctrl.acceptChat(chat.chatId)),
        danger: ExteraDangerButton(palette: p, fontFamily: _ff(), label: 'Decline', onTap: () => _confirmDiscardChat(chat, isDecline: true)),
      );

  Widget _buildWaitingCard(ExteraPalette p, SecretChatItem chat) => _buildStateCard(
        p,
        hero: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.2, color: p.accent)),
        title: 'Waiting for ${chat.displayTitle}',
        body: 'Encryption activates after your contact comes online and accepts.',
        danger: ExteraDangerButton(palette: p, fontFamily: _ff(), label: 'Cancel Request', onTap: () => _ctrl.discardChat(chat.chatId, deleteHistory: true)),
      );

  Widget _buildTimeline(ExteraPalette p, SecretChatItem chat) {
    final msgs = _ctrl.messages;
    if (_ctrl.loadingMessages && msgs.isEmpty) {
      return Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)));
    }
    if (msgs.isEmpty) return Center(child: Text('No messages yet. History stays on this device.', style: _ts(p.textMuted, 12.8)));
    final byId = <String, SecretMessageItem>{for (final m in msgs) if (m.randomId.isNotEmpty) m.randomId: m};
    return ColoredBox(
      color: p.chatCanvas,
      child: ListView.builder(
        controller: _msgScrollCtrl, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), itemCount: msgs.length,
        itemBuilder: (_, i) => _SecretMessageRow(
          msg: msgs[i], replied: msgs[i].hasReply ? byId[msgs[i].replyToRandomId] : null,
          palette: p, fontFamily: _ff(), clock: _formatClock(msgs[i].date), nowSeconds: _ctrl.nowSeconds,
          onReply: chat.isReady ? () => _ctrl.setReplyTo(msgs[i]) : null,
          onCopy: () {
            final copyText = msgs[i].text.isNotEmpty ? msgs[i].text : msgs[i].mediaName;
            if (copyText.isEmpty) return;
            Clipboard.setData(ClipboardData(text: copyText));
            widget.store.showToast('Message copied');
          },
          onDelete: () => _ctrl.deleteMessages(chat.chatId, <String>[msgs[i].randomId]),
          onOpenMedia: () => msgs[i].isPhoto ? _showPhotoPreview(msgs[i]) : _ctrl.openMedia(msgs[i]),
        ),
      ),
    );
  }

  Widget _buildReplyBar(ExteraPalette p, SecretMessageItem reply) => Container(
        color: p.composerBg, padding: const EdgeInsets.fromLTRB(14, 7, 10, 7),
        child: Row(children: <Widget>[
          Container(width: 2.5, height: 28, decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 9),
          Expanded(child: Text(reply.text.isNotEmpty ? reply.text : (reply.mediaName.isNotEmpty ? reply.mediaName : 'Encrypted message'), maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(p.textSecondary, 12.4))),
          IconButton(tooltip: 'Cancel reply', onPressed: () => _ctrl.setReplyTo(null), icon: SolarIcon('close', size: 15, color: p.iconSecondary)),
        ]),
      );

  Widget _buildComposer(ExteraPalette p) {
    final canSend = _composerCtrl.text.trim().isNotEmpty;
    return Container(
      color: p.composerBg, padding: const EdgeInsets.fromLTRB(8, 8, 12, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: <Widget>[
        IconButton(
          tooltip: 'Attach file',
          onPressed: _pickAndSendMedia,
          icon: SolarIcon('attach', size: 19, color: p.iconSecondary),
        ),
        const SizedBox(width: 2),
        Expanded(
          child: Container(
            decoration: BoxDecoration(color: p.searchBg, borderRadius: BorderRadius.circular(18)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: TextField(
              controller: _composerCtrl, focusNode: _composerFocus, minLines: 1, maxLines: 5,
              onChanged: (v) { _ctrl.notifyTypingChanged(v); setState(() {}); },
              style: _ts(p.textPrimary, 13.8), cursorColor: p.accent,
              decoration: InputDecoration(hintText: 'Encrypted message', hintStyle: _ts(p.textMuted, 13.8), border: InputBorder.none, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 9)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ExteraSpringTap(
          enabled: canSend, onTap: _sendCurrent,
          child: Container(
            width: 38, height: 38,
            decoration: BoxDecoration(color: canSend ? p.accent : p.searchBg, shape: BoxShape.circle),
            child: Center(child: SolarIcon('send', size: 18, color: canSend ? p.onAccent : p.textMuted)),
          ),
        ),
      ]),
    );
  }

  Widget _buildDiscardedFooter(ExteraPalette p, SecretChatItem chat) => Container(
        color: p.composerBg, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: <Widget>[
          SolarIcon('block', size: 16, color: p.danger), const SizedBox(width: 8),
          Expanded(child: Text('This secret chat has ended.', style: _ts(p.textSecondary, 13))),
          ExteraDangerButton(palette: p, fontFamily: _ff(), label: 'Delete', height: 34, expanded: false, onTap: () => _ctrl.discardChat(chat.chatId, deleteHistory: true)),
        ]),
      );
}

class _SecretMessageRow extends StatefulWidget {
  const _SecretMessageRow({required this.msg, required this.replied, required this.palette, required this.fontFamily, required this.clock, required this.nowSeconds, required this.onReply, required this.onCopy, required this.onDelete, required this.onOpenMedia});
  final SecretMessageItem msg;
  final SecretMessageItem? replied;
  final ExteraPalette palette;
  final String fontFamily, clock;
  final ValueNotifier<int> nowSeconds;
  final VoidCallback? onReply;
  final VoidCallback onCopy, onDelete, onOpenMedia;
  @override State<_SecretMessageRow> createState() => _SecretMessageRowState();
}

class _SecretMessageRowState extends State<_SecretMessageRow> {
  bool _hovered = false;

  TextStyle _ts(Color c, double size, {FontWeight weight = FontWeight.w400}) =>
      TextStyle(color: c, fontSize: size, fontWeight: weight, fontFamily: widget.fontFamily, fontFamilyFallback: ExteraTypography.fallbackChain);

  Widget _miniBtn(String icon, String tooltip, Color color, VoidCallback onTap) => Tooltip(
        message: tooltip,
        child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12), child: Padding(padding: const EdgeInsets.all(5), child: SolarIcon(icon, size: 14, color: color))),
      );

  Widget _buildMedia(ExteraPalette p, SecretMessageItem m, Color meta) {
    if (m.isPhoto) {
      if (m.hasLocalMedia) {
        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: widget.onOpenMedia,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280, maxHeight: 280, minWidth: 120, minHeight: 80),
              child: Image.file(
                File(m.mediaPath), fit: BoxFit.cover,
                cacheWidth: 560,
                errorBuilder: (_, __, ___) => _mediaPill(p, m, meta, icon: 'photo', title: m.mediaName.isNotEmpty ? m.mediaName : 'Photo', subtitle: 'Unavailable', canOpen: false),
              ),
            ),
          ),
        );
      }
      return _mediaPill(p, m, meta, icon: 'photo', title: m.mediaName.isNotEmpty ? m.mediaName : 'Photo', subtitle: 'Downloading...', canOpen: false);
    }
    return _mediaPill(
      p, m, meta, icon: 'file',
      title: m.mediaName.isNotEmpty ? m.mediaName : 'Encrypted file',
      subtitle: m.hasLocalMedia ? m.formattedMediaSize : '${m.formattedMediaSize} - Downloading...',
      canOpen: m.hasLocalMedia,
    );
  }

  Widget _mediaPill(ExteraPalette p, SecretMessageItem m, Color meta, {required String icon, required String title, required String subtitle, required bool canOpen}) =>
      Container(
        constraints: const BoxConstraints(minWidth: 190, maxWidth: 320),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: (m.fromSelf ? p.outText : p.textPrimary).withValues(alpha: 0.08), borderRadius: BorderRadius.circular(11)),
        child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
          Container(width: 34, height: 34, decoration: BoxDecoration(color: p.accentSoft, shape: BoxShape.circle), child: Center(child: SolarIcon(icon, size: 17, color: p.accent))),
          const SizedBox(width: 9),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: <Widget>[
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(m.fromSelf ? p.outText : p.textPrimary, 12.8, weight: FontWeight.w500)),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(meta, 11.0)),
            ]),
          ),
          if (canOpen) ...<Widget>[
            const SizedBox(width: 8),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: widget.onOpenMedia,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(8)),
                child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                  SolarIcon('external', size: 12, color: p.accent), const SizedBox(width: 4),
                  Text('Open', style: _ts(p.accent, 11.4, weight: FontWeight.w600)),
                ]),
              ),
            ),
          ],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.palette, m = widget.msg;
    if (m.isService) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6), padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
          decoration: BoxDecoration(color: p.serviceBg, borderRadius: BorderRadius.circular(12)),
          child: Text(m.text, textAlign: TextAlign.center, style: _ts(p.serviceText, 11.8)),
        ),
      );
    }
    final meta = m.fromSelf ? p.outTime : p.inTime;
    final actions = _hovered
        ? Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
            if (widget.onReply != null) _miniBtn('reply', 'Reply', p.iconSecondary, widget.onReply!),
            if (m.text.isNotEmpty || m.mediaName.isNotEmpty) _miniBtn('copy', 'Copy', p.iconSecondary, widget.onCopy),
            _miniBtn('delete', 'Delete', p.danger, widget.onDelete),
          ])
        : const SizedBox.shrink();
    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 420), margin: const EdgeInsets.symmetric(vertical: 3), padding: const EdgeInsets.fromLTRB(11, 7, 11, 6),
      decoration: BoxDecoration(
        color: m.fromSelf ? p.outBubble : p.inBubble,
        borderRadius: BorderRadius.only(topLeft: const Radius.circular(14), topRight: const Radius.circular(14), bottomLeft: Radius.circular(m.fromSelf ? 14 : 5), bottomRight: Radius.circular(m.fromSelf ? 5 : 14)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: <Widget>[
        if (m.hasReply)
          Container(
            padding: const EdgeInsets.only(left: 7, bottom: 2), margin: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: m.fromSelf ? p.outReplyLine : p.inReplyLine, width: 2))),
            child: Text(widget.replied?.text.isNotEmpty == true ? widget.replied!.text : (widget.replied?.mediaName ?? 'Encrypted message'), maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(meta, 11.8)),
          ),
        if (m.hasMedia) ...<Widget>[
          _buildMedia(p, m, meta),
          if (m.text.isNotEmpty) const SizedBox(height: 5),
        ],
        if (m.text.isNotEmpty || !m.hasMedia)
          Text(m.text, style: _ts(m.fromSelf ? p.outText : p.textPrimary, 13.6).copyWith(height: 1.32)),
        const SizedBox(height: 3),
        Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
          if (m.expireAt > 0)
            ValueListenableBuilder<int>(
              valueListenable: widget.nowSeconds,
              builder: (_, now, __) {
                final rem = math.max(0, m.remainingSeconds(now));
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                    SolarIcon('autodelete', size: 11, color: p.danger), const SizedBox(width: 2.5),
                    Text(rem <= 0 ? '0s' : formatSecretTtl(rem, short: true), style: _ts(p.danger, 10.6, weight: FontWeight.w600)),
                  ]),
                );
              },
            )
          else if (m.ttlSeconds > 0)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                SolarIcon('autodelete', size: 11, color: meta), const SizedBox(width: 2),
                Text(formatSecretTtl(m.ttlSeconds, short: true), style: _ts(meta, 10.6)),
              ]),
            ),
          Text(widget.clock, style: _ts(meta, 10.8)),
          if (m.fromSelf) ...<Widget>[const SizedBox(width: 4), SolarIcon(m.readByPeer ? 'check_double' : 'check_single', size: 13, color: m.readByPeer ? p.outCheck : meta)],
        ]),
      ]),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true), onExit: (_) => setState(() => _hovered = false),
      child: Row(mainAxisAlignment: m.fromSelf ? MainAxisAlignment.end : MainAxisAlignment.start, children: m.fromSelf ? <Widget>[actions, const SizedBox(width: 6), bubble] : <Widget>[bubble, const SizedBox(width: 6), actions]),
    );
  }
}
