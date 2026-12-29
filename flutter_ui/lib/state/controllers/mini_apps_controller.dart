import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../bridge/native_bridge.dart';
import '../chat_store.dart';

class MiniAppButtonState {
  const MiniAppButtonState({
    this.visible = false,
    this.text = '',
    this.bgColor = '',
    this.textColor = '',
    this.active = true,
    this.progress = false,
    this.position = 'left',
  });

  final bool visible;
  final String text;
  final String bgColor;
  final String textColor;
  final bool active;
  final bool progress;
  final String position;

  factory MiniAppButtonState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const MiniAppButtonState();
    return MiniAppButtonState(
      visible: j['visible'] as bool? ?? false,
      text: j['text'] as String? ?? '',
      bgColor: j['bgColor'] as String? ?? '',
      textColor: j['textColor'] as String? ?? '',
      active: j['active'] as bool? ?? true,
      progress: j['progress'] as bool? ?? false,
      position: j['position'] as String? ?? 'left',
    );
  }
}

class MiniAppTab {
  const MiniAppTab({
    required this.tabId,
    required this.title,
    required this.url,
    required this.botPeerId,
    required this.bgColor,
    required this.headerColor,
    required this.minimized,
    required this.fullscreen,
    required this.closingConfirm,
    required this.backVisible,
    required this.settingsVisible,
    required this.mainButton,
    required this.secondaryButton,
  });

  final String tabId;
  final String title;
  final String url;
  final int botPeerId;
  final String bgColor;
  final String headerColor;
  final bool minimized;
  final bool fullscreen;
  final bool closingConfirm;
  final bool backVisible;
  final bool settingsVisible;
  final MiniAppButtonState mainButton;
  final MiniAppButtonState secondaryButton;

  static int _asInt(dynamic v) => v is int
      ? v
      : (v is num ? v.toInt() : (v is String ? int.tryParse(v) ?? 0 : 0));

  factory MiniAppTab.fromJson(Map<String, dynamic> j) => MiniAppTab(
        tabId: j['tabId'] as String? ?? '',
        title: (j['title'] as String? ?? '').trim().isNotEmpty
            ? (j['title'] as String).trim()
            : 'Mini App',
        url: j['url'] as String? ?? '',
        botPeerId: _asInt(j['botPeerId']),
        bgColor: j['bgColor'] as String? ?? '#17212b',
        headerColor: j['headerColor'] as String? ?? '#17212b',
        minimized: j['minimized'] as bool? ?? false,
        fullscreen: j['fullscreen'] as bool? ?? false,
        closingConfirm: j['closingConfirm'] as bool? ?? false,
        backVisible: j['backVisible'] as bool? ?? false,
        settingsVisible: j['settingsVisible'] as bool? ?? false,
        mainButton: MiniAppButtonState.fromJson(
          j['mainButton'] as Map<String, dynamic>?,
        ),
        secondaryButton: MiniAppButtonState.fromJson(
          j['secondaryButton'] as Map<String, dynamic>?,
        ),
      );
}

class MiniAppsController extends ChangeNotifier {
  MiniAppsController({required this.store}) {
    _sub = store.bridge.jsonStream.listen(_onBridgeEvent);
    requestSync();
  }

  final ChatStore store;
  StreamSubscription<BridgeJsonEvent>? _sub;
  List<MiniAppTab> _tabs = const <MiniAppTab>[];
  bool _disposed = false;

  List<MiniAppTab> get tabs => _tabs;
  bool get hasTabs => _tabs.isNotEmpty;
  int get minimizedCount => _tabs.where((t) => t.minimized).length;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _sendControl(Map<String, dynamic> payload) {
    store.bridge.messageExtraAction(<String, dynamic>{
      'action': 'webapp_control',
      ...payload,
    });
  }

  void requestSync() {
    _sendControl(const <String, dynamic>{'op': 'list'});
  }

  void restoreTab(String tabId) {
    if (tabId.isEmpty) return;
    _sendControl(<String, dynamic>{'op': 'restore', 'tabId': tabId});
  }

  void minimizeTab(String tabId) {
    if (tabId.isEmpty) return;
    _sendControl(<String, dynamic>{'op': 'minimize', 'tabId': tabId});
  }

  void closeTab(String tabId, {bool force = false}) {
    if (tabId.isEmpty) return;
    _sendControl(<String, dynamic>{
      'op': 'close',
      'tabId': tabId,
      'force': force,
    });
  }

  void closeAllTabs() {
    _sendControl(const <String, dynamic>{'op': 'close_all'});
  }

  void pushThemeParams(String themeParamsJson) {
    if (_tabs.isEmpty || themeParamsJson.isEmpty) return;
    dynamic decoded = themeParamsJson;
    try {
      decoded = jsonDecode(themeParamsJson);
    } catch (_) {}
    _sendControl(<String, dynamic>{
      'op': 'set_theme',
      'themeParams': decoded,
    });
  }

  void _onBridgeEvent(BridgeJsonEvent event) {
    if (_disposed || event.kind != 'webapp_tabs') return;
    final raw = event.payload['tabs'];
    if (raw is! List) return;
    _tabs = List<MiniAppTab>.unmodifiable(
      raw
          .whereType<Map<String, dynamic>>()
          .map(MiniAppTab.fromJson)
          .where((t) => t.tabId.isNotEmpty),
    );
    _emit();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
