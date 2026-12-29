import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';

class _Slot {
  _Slot(this.id, this.raw, this.onDecoded, this.onError);
  final int id;
  String? raw;
  final void Function(dynamic) onDecoded;
  final void Function(Object, StackTrace)? onError;
  bool done = false;
  dynamic result;
  (Object, StackTrace)? failure;
}

void _jsonWorkerEntry(SendPort mainPort) {
  final inbox = ReceivePort();
  mainPort.send(inbox.sendPort);
  inbox.listen((dynamic msg) {
    if (msg == null) { inbox.close(); return; }
    if (msg is List<dynamic> && msg.length == 2) {
      final id = msg[0];
      final raw = msg[1];
      if (id is! int || raw is! String) {
        if (id is int) {
          mainPort.send(<dynamic>[
            id,
            false,
            'Invalid JSON worker payload',
            '${StackTrace.current}',
          ]);
        }
        return;
      }
      try {
        mainPort.send(<dynamic>[id, true, jsonDecode(raw)]);
      } on Object catch (err, st) {
        mainPort.send(<dynamic>[id, false, '$err', '$st']);
      }
    }
  });
}

class JsonWorker {
  JsonWorker({this.syncThresholdChars = 24576});

  final int syncThresholdChars;
  final Queue<_Slot> _queue = Queue<_Slot>();
  final Map<int, _Slot> _pending = <int, _Slot>{};
  ReceivePort? _rxPort;
  StreamSubscription<dynamic>? _rxSub;
  SendPort? _txPort;
  Isolate? _isolate;
  bool _spawning = false, _failed = false, _draining = false, _disposed = false;
  int _nextId = 1;

  Future<dynamic> decode(String raw) {
    final c = Completer<dynamic>();
    decodeOrdered(raw, c.complete, onError: c.completeError);
    return c.future;
  }

  // Preserves strict FIFO order across synchronous and offloaded payloads.
  void decodeOrdered(String raw, void Function(dynamic) onDecoded,
      {void Function(Object, StackTrace)? onError}) {
    if (_disposed) { onError?.call(StateError('JsonWorker disposed'), StackTrace.current); return; }
    final useSync = raw.length < syncThresholdChars || _failed;
    if (useSync && _queue.isEmpty && !_draining) { _runSync(raw, onDecoded, onError); return; }
    final slot = _Slot(useSync ? 0 : _nextId++, raw, onDecoded, onError);
    _queue.addLast(slot);
    if (!useSync) { _pending[slot.id] = slot; _dispatch(slot); }
  }

  void _runSync(String raw, void Function(dynamic) ok, void Function(Object, StackTrace)? err) {
    try { ok(jsonDecode(raw)); } on Object catch (e, st) { err?.call(e, st); }
  }

  void _dispatch(_Slot slot) {
    if (_txPort case final port?) { port.send(<dynamic>[slot.id, slot.raw]); return; }
    if (_spawning) return;
    _spawning = true;
    final rx = _rxPort = ReceivePort();
    _rxSub = rx.listen(_onMessage);
    Isolate.spawn(_jsonWorkerEntry, rx.sendPort, onExit: rx.sendPort, debugName: 'tg_json_worker')
        .then<void>((iso) { if (_disposed) { iso.kill(priority: Isolate.immediate); } else { _isolate = iso; } })
        .catchError((Object _) { _fallbackToSync(); });
  }

  void _onMessage(dynamic msg) {
    if (_disposed) return;
    if (msg is SendPort) {
      _txPort = msg;
      for (final s in _queue) { if (s.id != 0 && !s.done && s.raw != null) msg.send(<dynamic>[s.id, s.raw]); }
      return;
    }
    if (msg == null) { _fallbackToSync(); return; }
    if (msg is! List<dynamic> || msg.length < 3) return;
    final id = msg[0];
    final ok = msg[1];
    if (id is! int || ok is! bool) return;
    final slot = _pending.remove(id);
    if (slot == null) return;
    slot.raw = null; slot.done = true;
    if (ok) { slot.result = msg[2]; } else {
      final st = msg.length >= 4 ? StackTrace.fromString('${msg[3]}') : StackTrace.current;
      slot.failure = (FormatException('${msg[2]}'), st);
    }
    _drain();
  }

  void _fallbackToSync() {
    if (_disposed) return;
    _failed = true;
    _shutdownWorker();
    for (final s in _pending.values) {
      final raw = s.raw; s.raw = null; s.done = true;
      if (raw == null) continue;
      try { s.result = jsonDecode(raw); } on Object catch (e, st) { s.failure = (e, st); }
    }
    _pending.clear();
    _drain();
  }

  void _drain() {
    if (_draining || _disposed) return;
    _draining = true;
    try {
      while (_queue.isNotEmpty && !_disposed) {
        final head = _queue.first;
        if (head.id != 0 && !head.done) break;
        _queue.removeFirst();
        if (head.id == 0) {
          final raw = head.raw ?? '';
          head.raw = null;
          _runSync(raw, head.onDecoded, head.onError);
        } else if (head.failure != null) {
          final failure = head.failure!;
          head.onError?.call(failure.$1, failure.$2);
        } else {
          try {
            head.onDecoded(head.result);
          } on Object catch (e, st) {
            head.onError?.call(e, st);
          }
        }
      }
    } finally { _draining = false; }
  }

  void _shutdownWorker() {
    final port = _txPort;
    _txPort = null;
    if (port != null) { port.send(null); } else { _isolate?.kill(priority: Isolate.immediate); }
    _isolate = null;
    _rxSub?.cancel(); _rxSub = null;
    _rxPort?.close(); _rxPort = null;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final err = StateError('JsonWorker disposed');
    final dropped = _queue.toList();
    _queue.clear(); _pending.clear();
    for (final s in dropped) { s.raw = null; s.onError?.call(err, StackTrace.current); }
    _shutdownWorker();
  }
}
