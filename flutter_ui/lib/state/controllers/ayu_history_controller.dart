import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';

import '../../bridge/native_bridge.dart';
import '../chat_store.dart';

class AyuHistoryEntry {
  const AyuHistoryEntry({
    required this.dialogId,
    required this.messageId,
    required this.fromId,
    required this.date,
    required this.eventTime,
    required this.kind,
    required this.peerTitle,
    required this.senderName,
    required this.text,
    required this.mediaType,
    required this.mediaLabel,
    required this.mediaHash,
    required this.mimeType,
    required this.localPath,
  });

  final int dialogId, messageId, fromId, date, eventTime;
  final String kind, peerTitle, senderName, text, mediaType, mediaLabel, mediaHash, mimeType, localPath;

  bool get isDeleted => kind == 'deleted';
  bool get hasMedia => localPath.isNotEmpty || mediaLabel.isNotEmpty || mediaHash.isNotEmpty;

  static int _asInt(dynamic v) =>
      v is int ? v : (v is num ? v.toInt() : (v is String ? int.tryParse(v) ?? 0 : 0));

  factory AyuHistoryEntry.fromJson(Map<String, dynamic> j) => AyuHistoryEntry(
        dialogId: _asInt(j['dialogId']),
        messageId: _asInt(j['messageId']),
        fromId: _asInt(j['fromId']),
        date: _asInt(j['date']),
        eventTime: _asInt(j['eventTime']),
        kind: j['kind'] as String? ?? 'deleted',
        peerTitle: j['peerTitle'] as String? ?? '',
        senderName: j['senderName'] as String? ?? '',
        text: j['text'] as String? ?? '',
        mediaType: j['mediaType'] as String? ?? '',
        mediaLabel: j['mediaLabel'] as String? ?? '',
        mediaHash: j['mediaHash'] as String? ?? '',
        mimeType: j['mimeType'] as String? ?? '',
        localPath: j['localPath'] as String? ?? '',
      );
}

class AyuHistoryController extends ChangeNotifier {
  AyuHistoryController({
    required this.store,
    int initialPeerId = 0,
    String initialPeerTitle = '',
  })  : _peerIdFilter = initialPeerId,
        _peerTitleFilter = initialPeerTitle {
    _sub = store.bridge.jsonStream.listen(_onBridgeEvent);
    refresh();
  }

  static const int pageSize = 50;
  static int _reqSeq = 1;
  static int _saveReqSeq =
      0x20000000 | (DateTime.now().microsecondsSinceEpoch & 0x0FFFFFFF);

  final ChatStore store;
  StreamSubscription<BridgeJsonEvent>? _sub;
  Timer? _debounce;
  String _kind = 'all', _query = '', _peerTitleFilter, _pendingFormat = '';
  int _peerIdFilter, _activeReqId = 0, _pendingSaveReqId = 0;
  List<AyuHistoryEntry> _rows = const <AyuHistoryEntry>[];
  bool _isLoading = false, _isLoadingMore = false, _isExporting = false;
  bool _hasMore = false, _disposed = false;
  String? _error, _statusMessage;

  String get kind => _kind;
  String get query => _query;
  int get peerIdFilter => _peerIdFilter;
  String get peerTitleFilter => _peerTitleFilter;
  List<AyuHistoryEntry> get rows => _rows;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get isExporting => _isExporting;
  bool get hasMore => _hasMore;
  String? get error => _error;
  String? get statusMessage => _statusMessage;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void setKind(String nextKind) {
    if (_kind == nextKind) return;
    _kind = nextKind;
    refresh();
  }

  void setQuery(String nextQuery) {
    final trimmed = nextQuery.trim();
    if (_query == trimmed) return;
    _query = trimmed;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), refresh);
  }

  void clearPeerFilter() {
    if (_peerIdFilter == 0) return;
    _peerIdFilter = 0;
    _peerTitleFilter = '';
    refresh();
  }

  void refresh() {
    _debounce?.cancel();
    _isLoading = true;
    _isLoadingMore = false;
    _error = null;
    _statusMessage = null;
    _emit();
    _requestPage(0);
  }

  void loadMore() {
    if (_isLoading || _isLoadingMore || !_hasMore) return;
    _isLoadingMore = true;
    _error = null;
    _emit();
    _requestPage(_rows.length);
  }

  void _requestPage(int offset) {
    final reqId = _reqSeq++;
    _activeReqId = reqId;
    store.bridge.ayuDbAction(jsonEncode(<String, dynamic>{
      'action': 'ayu_browse_history',
      'requestId': reqId,
      'kind': _kind,
      'dialogId': '$_peerIdFilter',
      'query': _query,
      'limit': pageSize,
      'offset': offset,
    }));
  }

  void pickAndExport(String format) {
    if (_isExporting) return;
    final fmt = format.toLowerCase();
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final scope = _peerIdFilter != 0 ? '_$_peerIdFilter' : '';
    final stamp = '${now.year}${two(now.month)}${two(now.day)}';
    _pendingSaveReqId = _saveReqSeq++;
    _pendingFormat = fmt;
    store.bridge.pickSavePath(_pendingSaveReqId, suggestedName: 'ayu_archive${scope}_$stamp.$fmt');
  }

  void exportArchive(String format, String path) {
    final cleanPath = path.trim();
    if (cleanPath.isEmpty || _isExporting) return;
    _isExporting = true;
    _error = null;
    _statusMessage = null;
    _emit();
    store.bridge.ayuDbAction(jsonEncode(<String, dynamic>{
      'action': 'ayu_export_archive',
      'format': format.toLowerCase(),
      'path': cleanPath,
      'dialogId': '$_peerIdFilter',
    }));
  }

  void _onBridgeEvent(BridgeJsonEvent event) {
    if (_disposed) return;
    final p = event.payload;
    if (event.kind == 'ayu_history_page') {
      if (AyuHistoryEntry._asInt(p['requestId']) != _activeReqId) return;
      final offset = AyuHistoryEntry._asInt(p['offset']);
      final items = (p['items'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(AyuHistoryEntry.fromJson)
          .toList(growable: false);
      _rows = offset == 0
          ? items
          : List<AyuHistoryEntry>.unmodifiable(<AyuHistoryEntry>[..._rows, ...items]);
      _hasMore = p['hasMore'] as bool? ?? false;
      _isLoading = false;
      _isLoadingMore = false;
      _emit();
    } else if (event.kind == 'save_path_picked' && _pendingSaveReqId != 0) {
      if (AyuHistoryEntry._asInt(p['requestId']) != _pendingSaveReqId) return;
      final fmt = _pendingFormat;
      _pendingSaveReqId = 0;
      _pendingFormat = '';
      final path = (p['path'] as String? ?? '').trim();
      if (path.isNotEmpty && fmt.isNotEmpty) exportArchive(fmt, path);
    } else if (event.kind == 'ayu_db_result' && p['action'] == 'ayu_export_archive') {
      _isExporting = false;
      if (p['ok'] as bool? ?? false) {
        final count = AyuHistoryEntry._asInt(p['count']);
        _statusMessage = 'Exported $count entries (${(p['format'] as String? ?? '').toUpperCase()})';
        store.showToast(_statusMessage!);
      } else {
        _error = p['error'] as String? ?? 'Export failed';
      }
      _emit();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
