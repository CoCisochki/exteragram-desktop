import 'dart:async';
import 'package:flutter/foundation.dart';

import '../../bridge/native_bridge.dart';
import '../../utils/url_launcher.dart';
import '../chat_store.dart';

const List<int> kSecretTtlOptions = <int>[0, 1, 5, 15, 30, 60, 3600, 86400, 604800];

String formatSecretMediaSize(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String formatSecretTtl(int seconds, {bool short = false}) {
  if (seconds <= 0) return 'Off';
  if (seconds < 60) return short ? '${seconds}s' : '$seconds ${seconds == 1 ? 'second' : 'seconds'}';
  if (seconds < 3600) { final m = seconds ~/ 60; return short ? '${m}m' : '$m ${m == 1 ? 'minute' : 'minutes'}'; }
  if (seconds < 86400) { final h = seconds ~/ 3600; return short ? '${h}h' : '$h ${h == 1 ? 'hour' : 'hours'}'; }
  if (seconds % 604800 == 0) { final w = seconds ~/ 604800; return short ? '${w}w' : '$w ${w == 1 ? 'week' : 'weeks'}'; }
  final d = seconds ~/ 86400; return short ? '${d}d' : '$d ${d == 1 ? 'day' : 'days'}';
}

int _asInt(dynamic v) => v is int ? v : (v is num ? v.toInt() : (v is String ? int.tryParse(v.trim()) ?? 0 : 0));
int _asUnixSec(dynamic v) { final n = _asInt(v); return n > 100000000000 ? n ~/ 1000 : n; }
String _asId(dynamic v) => v == null ? '' : v.toString().trim();

class SecretChatItem {
  const SecretChatItem({required this.chatId, required this.peerUserId, required this.peerTitle, required this.peerUsername, required this.isAdmin, required this.state, required this.ttlSeconds, required this.keyFingerprintHex, required this.unreadCount, required this.lastText, required this.updatedAt, required this.typing});
  final String chatId, peerUserId, peerTitle, peerUsername, state, keyFingerprintHex, lastText;
  final bool isAdmin, typing;
  final int ttlSeconds, unreadCount, updatedAt;

  bool get isWaiting => state == 'waiting';
  bool get isRequested => state == 'requested';
  bool get isReady => state == 'ready';
  bool get isDiscarded => state == 'discarded';
  int get peerUserIdInt => int.tryParse(peerUserId) ?? 0;

  String get displayTitle => peerTitle.trim().isNotEmpty
      ? peerTitle.trim()
      : (peerUsername.trim().isNotEmpty ? '@${peerUsername.trim()}' : (peerUserId.isNotEmpty ? 'User $peerUserId' : 'Secret Chat'));

  String get initials {
    final parts = displayTitle.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    String firstChar(String s) => String.fromCharCode(s.runes.first);
    return parts.length == 1
        ? firstChar(parts.first).toUpperCase()
        : '${firstChar(parts[0])}${firstChar(parts[1])}'.toUpperCase();
  }

  SecretChatItem copyWith({bool? typing}) => SecretChatItem(
        chatId: chatId, peerUserId: peerUserId, peerTitle: peerTitle, peerUsername: peerUsername,
        isAdmin: isAdmin, state: state, ttlSeconds: ttlSeconds, keyFingerprintHex: keyFingerprintHex,
        unreadCount: unreadCount, lastText: lastText, updatedAt: updatedAt, typing: typing ?? this.typing,
      );

  factory SecretChatItem.fromJson(Map<String, dynamic> j) => SecretChatItem(
        chatId: _asId(j['chatId']), peerUserId: _asId(j['peerUserId']),
        peerTitle: (j['peerTitle'] ?? j['peerName']) as String? ?? '',
        peerUsername: j['peerUsername'] as String? ?? '',
        isAdmin: j['isAdmin'] as bool? ?? false, state: j['state'] as String? ?? 'waiting',
        ttlSeconds: _asInt(j['ttlSeconds']),
        keyFingerprintHex: (j['keyFingerprintHex'] ?? j['visualFingerprintHex']) as String? ?? '',
        unreadCount: _asInt(j['unreadCount']), lastText: j['lastText'] as String? ?? '',
        updatedAt: _asUnixSec(j['updatedAt']), typing: j['typing'] as bool? ?? false,
      );
}

class SecretMessageItem {
  const SecretMessageItem({
    required this.randomId,
    required this.fromSelf,
    required this.text,
    required this.replyToRandomId,
    required this.date,
    required this.ttlSeconds,
    required this.expireAt,
    required this.isService,
    required this.readByPeer,
    this.mediaKind = '',
    this.mediaPath = '',
    this.mediaMime = '',
    this.mediaName = '',
    this.mediaSize = 0,
  });
  final String randomId, text, replyToRandomId, mediaKind, mediaPath, mediaMime, mediaName;
  final bool fromSelf, isService, readByPeer;
  final int date, ttlSeconds, expireAt, mediaSize;

  bool get hasReply => replyToRandomId.isNotEmpty && replyToRandomId != '0';
  bool get isPhoto => mediaKind == 'photo';
  bool get isFile => mediaKind == 'file';
  bool get hasMedia => isPhoto || isFile;
  bool get hasLocalMedia => hasMedia && mediaPath.isNotEmpty;
  String get formattedMediaSize => formatSecretMediaSize(mediaSize);
  int remainingSeconds(int nowSec) => expireAt <= 0 ? -1 : expireAt - nowSec;

  factory SecretMessageItem.fromJson(Map<String, dynamic> j) => SecretMessageItem(
        randomId: _asId(j['randomId']), fromSelf: j['fromSelf'] as bool? ?? false,
        text: j['text'] as String? ?? '', replyToRandomId: _asId(j['replyToRandomId']),
        date: _asUnixSec(j['date']), ttlSeconds: _asInt(j['ttlSeconds']), expireAt: _asUnixSec(j['expireAt']),
        isService: j['isService'] as bool? ?? false, readByPeer: j['readByPeer'] as bool? ?? false,
        mediaKind: j['mediaKind'] as String? ?? '', mediaPath: j['mediaPath'] as String? ?? '',
        mediaMime: j['mediaMime'] as String? ?? '', mediaName: j['mediaName'] as String? ?? '',
        mediaSize: _asInt(j['mediaSize']),
      );
}

class SecretChatsController extends ChangeNotifier {
  SecretChatsController({required this.store, int? initialStartUserId}) {
    _sub = store.bridge.jsonStream.listen(_onBridgeEvent);
    refreshList();
    if (initialStartUserId != null && initialStartUserId != 0) requestSecretChat(initialStartUserId);
  }

  final ChatStore store;
  final ValueNotifier<int> nowSeconds = ValueNotifier<int>(_unixNow());
  final Map<String, int> _lastReadByChat = <String, int>{};

  StreamSubscription<BridgeJsonEvent>? _sub;
  Timer? _ttlTimer, _typingIdleTimer, _typingRepeatTimer;
  List<SecretChatItem> _chats = const <SecretChatItem>[];
  List<SecretMessageItem> _messages = const <SecretMessageItem>[];
  String? _selectedChatId, _pendingSelectChatId, _error;
  SecretMessageItem? _replyTo;
  bool _loadingList = false, _loadingMessages = false, _isTypingSent = false, _disposed = false;

  static int _unixNow() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  List<SecretChatItem> get chats => _chats;
  List<SecretMessageItem> get messages => _messages;
  String? get selectedChatId => _selectedChatId;
  SecretMessageItem? get replyTo => _replyTo;
  bool get loadingList => _loadingList;
  bool get loadingMessages => _loadingMessages;
  String? get error => _error;
  bool get hasClearableMessages => _messages.any((m) => !m.isService && m.randomId.isNotEmpty);

  SecretChatItem? get selectedChat {
    final id = _selectedChatId;
    if (id == null) return null;
    for (final c in _chats) { if (c.chatId == id) return c; }
    return null;
  }

  void _emit() { if (!_disposed) notifyListeners(); }
  void _send(Map<String, dynamic> payload) => store.bridge.messageExtraAction(payload);

  void refreshList() { _loadingList = true; _error = null; _emit(); _send(<String, dynamic>{'action': 'secret_list'}); }
  void loadMessages(String chatId) { _loadingMessages = true; _emit(); _send(<String, dynamic>{'action': 'secret_messages', 'chatId': chatId}); }
  void selectChat(String chatId) {
    if (_selectedChatId == chatId) return;
    stopTyping(); _selectedChatId = chatId; _replyTo = null; _error = null; _messages = const <SecretMessageItem>[];
    _syncTtlTimer(); loadMessages(chatId);
  }
  void requestSecretChat(int userId) {
    if (userId != 0) { _error = null; _send(<String, dynamic>{'action': 'secret_request', 'userId': '$userId'}); }
  }
  void acceptChat(String chatId) => _send(<String, dynamic>{'action': 'secret_accept', 'chatId': chatId});
  void discardChat(String chatId, {required bool deleteHistory}) =>
      _send(<String, dynamic>{'action': 'secret_discard', 'chatId': chatId, 'deleteHistory': deleteHistory});
  void setTtl(String chatId, int ttlSeconds) =>
      _send(<String, dynamic>{'action': 'secret_set_ttl', 'chatId': chatId, 'ttlSeconds': ttlSeconds});
  void deleteMessages(String chatId, List<String> randomIds) {
    if (randomIds.isNotEmpty) _send(<String, dynamic>{'action': 'secret_delete', 'chatId': chatId, 'randomIds': randomIds});
  }
  void clearHistory(String chatId) =>
      deleteMessages(chatId, _messages.where((m) => !m.isService && m.randomId.isNotEmpty).map((m) => m.randomId).toList());
  void setReplyTo(SecretMessageItem? msg) { _replyTo = msg; _emit(); }

  void sendMessage(String text) {
    final chatId = _selectedChatId, clean = text.trimRight();
    if (chatId == null || clean.trim().isEmpty) return;
    final replyId = _replyTo?.randomId ?? '0';
    _replyTo = null; stopTyping(); _emit();
    _send(<String, dynamic>{'action': 'secret_send', 'chatId': chatId, 'text': clean, 'replyToRandomId': replyId.isEmpty ? '0' : replyId});
  }

  void sendMedia(String path, {String caption = '', bool? asPhoto}) {
    final chatId = _selectedChatId, cleanPath = path.trim();
    if (chatId == null || cleanPath.isEmpty) return;
    final replyId = _replyTo?.randomId ?? '0';
    _replyTo = null; stopTyping(); _emit();
    // Bridge routes only "secret_*" actions to SecretChats::HandleAction.
    _send(<String, dynamic>{
      'action': 'secret_send_media',
      'chatId': chatId,
      'path': cleanPath,
      if (caption.trim().isNotEmpty) 'caption': caption.trimRight(),
      if (asPhoto != null) 'asPhoto': asPhoto,
      'replyToRandomId': replyId.isEmpty ? '0' : replyId,
    });
  }

  Future<void> openMedia(SecretMessageItem msg) async {
    if (!msg.hasLocalMedia) return;
    final ok = await launchOsExternalUrl(Uri.file(msg.mediaPath).toString());
    if (!ok && !_disposed) store.showToast('Failed to open file');
  }

  void notifyTypingChanged(String text) {
    final chat = selectedChat;
    if (chat == null || !chat.isReady) return;
    if (text.trim().isEmpty) { stopTyping(); return; }
    _typingIdleTimer?.cancel();
    _typingIdleTimer = Timer(const Duration(milliseconds: 3500), stopTyping);
    if (!_isTypingSent) {
      _isTypingSent = true;
      _send(<String, dynamic>{'action': 'secret_typing', 'chatId': chat.chatId, 'typing': true});
      _typingRepeatTimer?.cancel();
      _typingRepeatTimer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (!_disposed && _selectedChatId == chat.chatId) _send(<String, dynamic>{'action': 'secret_typing', 'chatId': chat.chatId, 'typing': true});
      });
    }
  }

  void stopTyping() {
    _typingIdleTimer?.cancel(); _typingRepeatTimer?.cancel();
    if (!_isTypingSent) return;
    _isTypingSent = false;
    final id = _selectedChatId;
    if (id != null && !_disposed) _send(<String, dynamic>{'action': 'secret_typing', 'chatId': id, 'typing': false});
  }

  // Runs only while the active chat contains a message with an active countdown.
  void _syncTtlTimer() {
    if (!_messages.any((m) => m.expireAt > 0)) { _ttlTimer?.cancel(); _ttlTimer = null; return; }
    nowSeconds.value = _unixNow();
    _ttlTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) return;
      final now = _unixNow(); nowSeconds.value = now;
      final kept = _messages.where((m) => m.expireAt <= 0 || m.expireAt > now).toList(growable: false);
      if (kept.length != _messages.length) {
        _messages = kept; _syncTtlTimer(); _emit();
        if (_selectedChatId != null) _send(<String, dynamic>{'action': 'secret_flush', 'chatId': _selectedChatId!});
      }
    });
  }

  void _markReadIfNeeded(String chatId, List<SecretMessageItem> items) {
    final chat = selectedChat;
    if (chat == null || !chat.isReady) return;
    var maxDate = 0;
    for (final m in items) { if (!m.fromSelf && !m.isService && m.date > maxDate) maxDate = m.date; }
    if (maxDate > (_lastReadByChat[chatId] ?? 0)) {
      _lastReadByChat[chatId] = maxDate;
      _send(<String, dynamic>{'action': 'secret_read', 'chatId': chatId, 'maxDate': maxDate});
    }
  }

  void _onBridgeEvent(BridgeJsonEvent event) {
    if (_disposed) return;
    final p = event.payload;
    if (event.kind == 'secret_chats_list') {
      final list = (p['chats'] as List<dynamic>? ?? const <dynamic>[]).whereType<Map<String, dynamic>>().map(SecretChatItem.fromJson).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      _chats = List<SecretChatItem>.unmodifiable(list);
      _loadingList = false;
      final pending = _pendingSelectChatId;
      if (pending != null && list.any((c) => c.chatId == pending)) { _pendingSelectChatId = null; _selectedChatId = pending; loadMessages(pending); }
      else if (_selectedChatId == null && list.isNotEmpty) { _selectedChatId = list.first.chatId; loadMessages(list.first.chatId); }
      _emit();
    } else if (event.kind == 'secret_messages_page' && _asId(p['chatId']) == _selectedChatId) {
      final now = _unixNow();
      final list = (p['messages'] as List<dynamic>? ?? const <dynamic>[]).whereType<Map<String, dynamic>>().map(SecretMessageItem.fromJson)
          .where((m) => m.expireAt <= 0 || m.expireAt > now).toList()..sort((a, b) => a.date.compareTo(b.date));
      _messages = List<SecretMessageItem>.unmodifiable(list);
      _loadingMessages = false;
      _syncTtlTimer();
      _markReadIfNeeded(_selectedChatId!, list);
      _emit();
    } else if (event.kind == 'secret_chat_typing') {
      final chatId = _asId(p['chatId']), typing = p['typing'] as bool? ?? false;
      final idx = _chats.indexWhere((c) => c.chatId == chatId);
      if (idx >= 0 && _chats[idx].typing != typing) {
        _chats = List<SecretChatItem>.unmodifiable(List<SecretChatItem>.from(_chats)..[idx] = _chats[idx].copyWith(typing: typing));
        _emit();
      }
    } else if (event.kind == 'secret_chat_updated') {
      final raw = p['chat'];
      if (raw is! Map<String, dynamic>) { refreshList(); return; }
      final updated = SecretChatItem.fromJson(raw);
      final next = List<SecretChatItem>.from(_chats)..removeWhere((c) => c.chatId == updated.chatId)..add(updated)..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      _chats = List<SecretChatItem>.unmodifiable(next);
      if (updated.chatId == _selectedChatId) { loadMessages(updated.chatId); }
      else if (_pendingSelectChatId == updated.chatId) { _pendingSelectChatId = null; selectChat(updated.chatId); }
      _emit();
    } else if (event.kind == 'secret_action_result') {
      final ok = p['ok'] as bool? ?? false, action = p['action'] as String? ?? '', chatId = _asId(p['chatId']);
      if (!ok) { _error = (p['error'] as String? ?? 'Secret chat operation failed').trim(); store.showToast(_error!); _emit(); return; }
      _error = null;
      if (action == 'secret_request') { if (chatId.isNotEmpty) { _pendingSelectChatId = chatId; selectChat(chatId); } refreshList(); }
      else if (action == 'secret_accept' || action == 'secret_discard') { refreshList(); if (chatId.isNotEmpty && chatId == _selectedChatId) loadMessages(chatId); }
      else if (const <String>{'secret_send', 'secret_send_media', 'send_media', 'secret_set_ttl', 'secret_delete', 'secret_flush'}.contains(action)) {
        if (chatId == _selectedChatId && chatId.isNotEmpty) loadMessages(chatId);
        if (action == 'secret_send' || action == 'secret_send_media' || action == 'send_media' || action == 'secret_set_ttl') refreshList();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true; stopTyping();
    _ttlTimer?.cancel(); _typingIdleTimer?.cancel(); _typingRepeatTimer?.cancel();
    _sub?.cancel(); nowSeconds.dispose(); super.dispose();
  }
}
