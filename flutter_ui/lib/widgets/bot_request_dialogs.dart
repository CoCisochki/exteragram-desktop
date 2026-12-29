import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'create_poll_modal.dart';
import 'peer_avatar.dart';

({double lat, double lon})? parseLocationLink(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  ({double lat, double lon})? valid(double? lat, double? lon) {
    if (lat == null || lon == null || !lat.isFinite || !lon.isFinite) {
      return null;
    }
    if (lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) return null;
    return (lat: lat, lon: lon);
  }

  ({double lat, double lon})? parsePair(String s) {
    final m = RegExp(r'(-?\d+(?:\.\d+)?)\s*[,\s]\s*(-?\d+(?:\.\d+)?)')
        .firstMatch(s);
    if (m == null) return null;
    return valid(double.tryParse(m.group(1)!), double.tryParse(m.group(2)!));
  }

  final direct = RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*[,\s]\s*(-?\d+(?:\.\d+)?)\s*$')
      .firstMatch(text);
  if (direct != null) {
    return valid(
      double.tryParse(direct.group(1)!),
      double.tryParse(direct.group(2)!),
    );
  }
  if (text.startsWith('geo:')) return parsePair(text.substring(4));
  final osmHash = RegExp(r'#map=\d+/(-?\d+(?:\.\d+)?)/(-?\d+(?:\.\d+)?)')
      .firstMatch(text);
  if (osmHash != null) {
    return valid(
      double.tryParse(osmHash.group(1)!),
      double.tryParse(osmHash.group(2)!),
    );
  }
  final gmapsData = RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)')
      .firstMatch(text);
  if (gmapsData != null) {
    return valid(
      double.tryParse(gmapsData.group(1)!),
      double.tryParse(gmapsData.group(2)!),
    );
  }
  final gmapsAt =
      RegExp(r'@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)').firstMatch(text);
  if (gmapsAt != null) {
    return valid(
      double.tryParse(gmapsAt.group(1)!),
      double.tryParse(gmapsAt.group(2)!),
    );
  }
  final uri = Uri.tryParse(text);
  if (uri != null) {
    final qp = uri.queryParameters;
    final mlat = double.tryParse(qp['mlat'] ?? '');
    final mlon = double.tryParse(qp['mlon'] ?? '');
    if (mlat != null && mlon != null) return valid(mlat, mlon);
    for (final key in const <String>['q', 'll', 'query', 'center']) {
      final v = qp[key];
      if (v != null && v.isNotEmpty) {
        final pair = parsePair(v);
        if (pair != null) return pair;
      }
    }
  }
  return null;
}

Future<void> showConfirmSharePhoneDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  int topicRootId = 0,
}) {
  final selfId = store.session.selfId;
  if (peerId == 0 || selfId == 0) {
    store.showToast('Phone number unavailable');
    return Future<void>.value();
  }
  final p = store.palette;
  final config = store.config;
  final fontFamily = ExteraTypography.fontFamily(config.fontMode);
  final style = TextStyle(
    color: p.textPrimary,
    fontFamily: fontFamily,
    fontFamilyFallback: ExteraTypography.fallbackChain,
    fontSize: 13.5,
  );
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => ExteraDialogShell(
      palette: p,
      config: config,
      title: 'Share Phone Number',
      width: 360,
      fontFamily: fontFamily,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Send your phone number to this chat?',
              style: style.copyWith(color: p.textSecondary),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: Text('Cancel',
                      style: style.copyWith(color: p.textSecondary)),
                ),
                const SizedBox(width: 8),
                TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: p.accent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                  onPressed: () {
                    Navigator.of(dialogCtx).pop();
                    store.sendContact(
                      peerId,
                      topicRootId: topicRootId,
                      targetUserId: selfId,
                    );
                  },
                  child: Text(
                    'Share',
                    style: style.copyWith(
                        color: p.onAccent, fontWeight: FontWeight.w600),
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

Future<void> showSendLocationDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  int topicRootId = 0,
}) {
  if (peerId == 0) return Future<void>.value();
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _SendLocationDialog(
      store: store,
      peerId: peerId,
      topicRootId: topicRootId,
    ),
  );
}

class _SendLocationDialog extends StatefulWidget {
  const _SendLocationDialog({
    required this.store,
    required this.peerId,
    required this.topicRootId,
  });

  final ChatStore store;
  final int peerId;
  final int topicRootId;

  @override
  State<_SendLocationDialog> createState() => _SendLocationDialogState();
}

class _SendLocationDialogState extends State<_SendLocationDialog> {
  final TextEditingController _linkCtrl = TextEditingController();
  final TextEditingController _latCtrl = TextEditingController();
  final TextEditingController _lonCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _linkCtrl.dispose();
    _latCtrl.dispose();
    _lonCtrl.dispose();
    super.dispose();
  }

  void _applyLink(String raw) {
    final parsed = parseLocationLink(raw);
    if (parsed == null) return;
    _latCtrl.text = parsed.lat.toStringAsFixed(6);
    _lonCtrl.text = parsed.lon.toStringAsFixed(6);
    if (_error != null) setState(() => _error = null);
  }

  void _submit() {
    var lat = double.tryParse(_latCtrl.text.trim());
    var lon = double.tryParse(_lonCtrl.text.trim());
    if ((lat == null || lon == null) && _linkCtrl.text.trim().isNotEmpty) {
      final parsed = parseLocationLink(_linkCtrl.text);
      if (parsed != null) {
        lat = parsed.lat;
        lon = parsed.lon;
      }
    }
    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat < -90.0 ||
        lat > 90.0 ||
        lon < -180.0 ||
        lon > 180.0) {
      setState(() => _error =
          'Enter valid latitude (-90..90) and longitude (-180..180)');
      return;
    }
    widget.store.sendLocation(
      widget.peerId,
      topicRootId: widget.topicRootId,
      lat: lat,
      lon: lon,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final style = TextStyle(
      color: p.textPrimary,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
      fontSize: 13.5,
    );
    InputDecoration deco(String hint) => InputDecoration(
          hintText: hint,
          hintStyle: style.copyWith(color: p.textMuted),
          filled: true,
          fillColor: p.searchBg,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none),
        );
    return ExteraDialogShell(
      palette: p,
      config: config,
      title: 'Send Location',
      width: 400,
      fontFamily: fontFamily,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _linkCtrl,
              onChanged: _applyLink,
              style: style,
              decoration: deco('Google Maps, OpenStreetMap, or geo: link'),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _latCtrl,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                        signed: true, decimal: true),
                    style: style,
                    decoration: deco('Latitude'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _lonCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                        signed: true, decimal: true),
                    style: style,
                    decoration: deco('Longitude'),
                  ),
                ),
              ],
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(_error!,
                  style: style.copyWith(color: p.danger, fontSize: 12.2)),
            ],
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('Cancel',
                      style: style.copyWith(color: p.textSecondary)),
                ),
                const SizedBox(width: 8),
                TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: p.accent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                  onPressed: _submit,
                  child: Text(
                    'Send',
                    style: style.copyWith(
                        color: p.onAccent, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showRequestPeerDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required int buttonId,
  int msgId = 0,
  String requestPeerType = '',
}) {
  if (peerId == 0) return Future<void>.value();
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _RequestPeerDialog(
      store: store,
      peerId: peerId,
      buttonId: buttonId,
      msgId: msgId,
      requestPeerType: requestPeerType,
    ),
  );
}

class _RequestPeerDialog extends StatefulWidget {
  const _RequestPeerDialog({
    required this.store,
    required this.peerId,
    required this.buttonId,
    required this.msgId,
    required this.requestPeerType,
  });

  final ChatStore store;
  final int peerId;
  final int buttonId;
  final int msgId;
  final String requestPeerType;

  @override
  State<_RequestPeerDialog> createState() => _RequestPeerDialogState();
}

class _RequestPeerDialogState extends State<_RequestPeerDialog> {
  final TextEditingController _queryCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  bool _matchesKind(DialogItem d) {
    final filter = widget.requestPeerType.trim().toLowerCase();
    if (filter.isEmpty) return true;
    final kind = d.peerKind.toLowerCase();
    if (filter.contains('user')) return kind == 'user';
    if (filter.contains('channel') || filter.contains('broadcast')) {
      return kind == 'channel';
    }
    if (filter.contains('chat') || filter.contains('group')) {
      return kind == 'group' || kind == 'chat' || kind == 'megagroup';
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final style = TextStyle(
      color: p.textPrimary,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
      fontSize: 13.5,
    );
    final typed = widget.store.dialogs.where(_matchesKind).toList();
    final source = typed.isNotEmpty ? typed : widget.store.dialogs;
    final items = source
        .where((d) => _query.isEmpty || d.title.toLowerCase().contains(_query))
        .toList(growable: false);

    return ExteraDialogShell(
      palette: p,
      config: config,
      title: 'Select Chat',
      width: 400,
      maxHeight: 520,
      fontFamily: fontFamily,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _queryCtrl,
              autofocus: true,
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              style: style,
              decoration: InputDecoration(
                hintText: 'Search chats',
                hintStyle: style.copyWith(color: p.textMuted),
                filled: true,
                fillColor: p.searchBg,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        'No matching chats',
                        textAlign: TextAlign.center,
                        style: style.copyWith(color: p.textMuted),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: items.length,
                      itemBuilder: (_, idx) {
                        final d = items[idx];
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            widget.store.sendBotRequestedPeer(
                              widget.peerId,
                              buttonId: widget.buttonId,
                              msgId: widget.msgId,
                              selectedPeerIds: <int>[d.peerId],
                            );
                            Navigator.of(context).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 7),
                            child: Row(
                              children: <Widget>[
                                PeerAvatar(
                                  size: 36,
                                  colorIndex: d.colorIndex,
                                  initials: d.initials,
                                  store: widget.store,
                                  peerId: d.peerId,
                                  hasAvatar: d.hasAvatar,
                                  isForum: d.isForum,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        d.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: style.copyWith(
                                            fontWeight: FontWeight.w500),
                                      ),
                                      Text(
                                        d.peerKind,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: style.copyWith(
                                            color: p.textMuted, fontSize: 11.8),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

void handleBotKeyboardRequestWithContext(
  BuildContext context,
  ChatStore store,
  ReplyKeyboardButtonModel button,
) {
  final peerId = store.activePeerId;
  final topicRootId = store.activeTopicRootId;
  switch (button.type) {
    case 'request_phone':
      showConfirmSharePhoneDialog(
        context,
        store,
        peerId: peerId,
        topicRootId: topicRootId,
      );
      break;
    case 'request_location':
      showSendLocationDialog(
        context,
        store,
        peerId: peerId,
        topicRootId: topicRootId,
      );
      break;
    case 'request_poll':
      if (button.isQuiz) {
        store.showToast('Bot requested a quiz poll');
      }
      showCreatePollModal(
        context,
        store,
        peerId,
        topicRootId: topicRootId,
      );
      break;
    case 'request_peer':
      showRequestPeerDialog(
        context,
        store,
        peerId: peerId,
        buttonId: button.buttonId,
        requestPeerType: button.requestPeerType,
      );
      break;
  }
}
