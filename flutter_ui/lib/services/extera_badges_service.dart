import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/chat_models.dart';

enum ExteraBadgeStatus {
  developer,
  officialChannel,
  supporter,
  supporterChannel,
  custom,
}

class ExteraBadgeInfo {
  const ExteraBadgeInfo({
    required this.status,
    required this.documentId,
    required this.text,
  });

  final ExteraBadgeStatus status;
  final int documentId;
  final String text;

  bool get isDeveloper => status == ExteraBadgeStatus.developer;
  bool get isOfficialChannel => status == ExteraBadgeStatus.officialChannel;
  bool get isSupporter =>
      status == ExteraBadgeStatus.supporter ||
      status == ExteraBadgeStatus.supporterChannel;
  bool get isCustom => status == ExteraBadgeStatus.custom;

  String get title => switch (status) {
        ExteraBadgeStatus.developer => 'exteraGram Developer',
        ExteraBadgeStatus.officialChannel => 'Official exteraGram Channel',
        ExteraBadgeStatus.supporter => 'exteraGram Supporter',
        ExteraBadgeStatus.supporterChannel => 'exteraGram Supporter Channel',
        ExteraBadgeStatus.custom => 'exteraGram Custom Badge',
      };
}

class ExteraBadgesService {
  ExteraBadgesService();

  static const int devBadgeDocId = 5359407509327085568;
  static const int supporterBadgeDocId = 5391059537102927631;
  static const int trustedBadgeDocId = 5452008215409629764;

  static const String _compactUrl =
      'https://api.exteragram.app/api/v1/profiles/compact';
  static const Duration _timeout = Duration(seconds: 8);
  static const int _bareMask = 0xFFFFFFFFFFFF;

  final ValueNotifier<int> badgesTick = ValueNotifier<int>(0);

  Set<int> _developers = <int>{};
  Set<int> _officialChannels = <int>{};
  Set<int> _supporters = <int>{};
  Set<int> _supporterChannels = <int>{};
  Map<int, ({int documentId, String text})> _customBadges =
      <int, ({int documentId, String text})>{};

  bool _initialized = false;
  bool _disposed = false;
  HttpClient? _activeClient;

  static int peerIdToBareId(int peerId) {
    if (peerId == 0) {
      return 0;
    }
    if (peerId < 0) {
      final abs = -peerId;
      if (abs > 1000000000000) {
        return abs - 1000000000000;
      }
      return abs;
    }
    final shift = (peerId >> 48) & 0xFF;
    if (shift == 0x7F) {
      // FakeChatId sentinel in tdesktop must never map to a real bare ID.
      return 0;
    }
    // tdesktop packs user (0), chat (1), and channel (2) into high bits.
    if (shift == 0 || shift == 1 || shift == 2) {
      return peerId & _bareMask;
    }
    return peerId & _bareMask;
  }

  static File _cacheFile() {
    try {
      final env = Platform.environment;
      if (Platform.isWindows) {
        final localAppData = env['LOCALAPPDATA'] ?? env['APPDATA'];
        if (localAppData != null && localAppData.isNotEmpty) {
          return File('$localAppData\\teelegram-dev\\extera_badges_cache.json');
        }
      } else {
        final home = env['HOME'];
        if (home != null && home.isNotEmpty) {
          return File('$home/.local/share/teelegram-dev/extera_badges_cache.json');
        }
      }
    } catch (_) {}
    return File('${Directory.systemTemp.path}/extera_badges_cache.json');
  }

  void init() {
    if (_initialized || _disposed) {
      return;
    }
    _initialized = true;
    _loadCacheSync();
    unawaited(refresh());
  }

  void _loadCacheSync() {
    try {
      final file = _cacheFile();
      if (!file.existsSync()) {
        return;
      }
      final raw = file.readAsStringSync();
      if (raw.isEmpty) {
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && _applyPayload(decoded)) {
        _bump();
      }
    } catch (_) {
      // Offline or corrupted cache must never block app startup.
    }
  }

  Future<void> refresh() async {
    if (_disposed) {
      return;
    }
    final client = HttpClient()..connectionTimeout = _timeout;
    _activeClient = client;
    try {
      final req = await client.getUrl(Uri.parse(_compactUrl)).timeout(_timeout);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final res = await req.close().timeout(_timeout);
      if (res.statusCode != HttpStatus.ok) {
        return;
      }
      final body = await res.transform(utf8.decoder).join().timeout(_timeout);
      if (_disposed || body.isEmpty) {
        return;
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return;
      }
      if (_applyPayload(decoded)) {
        _bump();
      }
      unawaited(_writeCache(body));
    } catch (_) {
      // Ignore network/timeout failures offline.
    } finally {
      if (identical(_activeClient, client)) {
        _activeClient = null;
      }
      client.close(force: true);
    }
  }

  Future<void> _writeCache(String body) async {
    try {
      final file = _cacheFile();
      if (!file.parent.existsSync()) {
        await file.parent.create(recursive: true);
      }
      await file.writeAsString(body, flush: true);
    } catch (_) {}
  }

  bool _applyPayload(Map<String, dynamic> json) {
    final devs = _parseIdSet(json['developers']);
    final offCh = _parseIdSet(json['officialChannels']);
    final sups = _parseIdSet(json['supporters']);
    final supCh = _parseIdSet(json['supporterChannels']);
    final custom = <int, ({int documentId, String text})>{};

    final rawCustom = json['customBadges'];
    if (rawCustom is List) {
      for (final entry in rawCustom) {
        if (entry is! Map) {
          continue;
        }
        final id = peerIdToBareId(parseUint64Id(entry['id']));
        if (id == 0) {
          continue;
        }
        final badgeMap = entry['badge'] is Map ? entry['badge'] as Map : entry;
        final docId = parseUint64Id(
          badgeMap['documentId'] ?? badgeMap['docId'],
        );
        final text = (badgeMap['text'] ?? '').toString().trim();
        custom[id] = (documentId: docId, text: text);
      }
    }

    _developers = devs;
    _officialChannels = offCh;
    _supporters = sups;
    _supporterChannels = supCh;
    _customBadges = custom;
    return true;
  }

  Set<int> _parseIdSet(dynamic raw) {
    if (raw is! List) {
      return <int>{};
    }
    final out = <int>{};
    for (final item in raw) {
      final id = peerIdToBareId(parseUint64Id(item));
      if (id != 0) {
        out.add(id);
      }
    }
    return out;
  }

  ExteraBadgeInfo? badgeForPeer(int peerId, {bool isChannel = false}) {
    final bareId = peerIdToBareId(peerId);
    if (bareId == 0) {
      return null;
    }
    final shift = peerId > 0 ? ((peerId >> 48) & 0xFF) : -1;
    final isNegativeChannel = peerId < -1000000000000;
    // Basic groups (shift == 1 / negative non-channel IDs) and fake peers share
    // bare ID space with users and channels, so never match badge sets.
    if (shift == 1 || shift == 0x7F || (peerId < 0 && !isNegativeChannel)) {
      return null;
    }
    final isUserPeer = shift == 0 && !isChannel;
    final isChannelPeer = shift == 2 || isChannel || isNegativeChannel;
    if (!isUserPeer && !isChannelPeer) {
      return null;
    }

    final isDev = isUserPeer && _developers.contains(bareId);
    final isOfficial = isChannelPeer && _officialChannels.contains(bareId);
    final isSup = isUserPeer && _supporters.contains(bareId);
    final isSupCh = isChannelPeer && _supporterChannels.contains(bareId);

    final custom = _customBadges[bareId];
    if (custom != null) {
      final matchesOppositeUser = isChannelPeer &&
          !isOfficial &&
          !isSupCh &&
          (_developers.contains(bareId) || _supporters.contains(bareId));
      final matchesOppositeChannel = isUserPeer &&
          !isDev &&
          !isSup &&
          (_officialChannels.contains(bareId) ||
              _supporterChannels.contains(bareId));
      if (!matchesOppositeUser && !matchesOppositeChannel) {
        final docId = custom.documentId != 0
            ? custom.documentId
            : ((isDev || isOfficial) ? devBadgeDocId : supporterBadgeDocId);
        final fallbackText = isDev
            ? 'exteraGram Developer'
            : (isOfficial
                ? 'Official exteraGram Channel'
                : (isSup
                    ? 'exteraGram Supporter'
                    : (isSupCh
                        ? 'exteraGram Supporter Channel'
                        : 'Verified exteraGram Badge')));
        return ExteraBadgeInfo(
          status: ExteraBadgeStatus.custom,
          documentId: docId,
          text: custom.text.isNotEmpty ? custom.text : fallbackText,
        );
      }
    }

    if (isChannelPeer) {
      if (isOfficial) {
        return const ExteraBadgeInfo(
          status: ExteraBadgeStatus.officialChannel,
          documentId: devBadgeDocId,
          text: 'Official exteraGram Channel',
        );
      }
      if (isSupCh) {
        return const ExteraBadgeInfo(
          status: ExteraBadgeStatus.supporterChannel,
          documentId: supporterBadgeDocId,
          text: 'exteraGram Supporter Channel',
        );
      }
      return null;
    }

    if (isUserPeer) {
      if (isDev) {
        return const ExteraBadgeInfo(
          status: ExteraBadgeStatus.developer,
          documentId: devBadgeDocId,
          text: 'exteraGram Developer',
        );
      }
      if (isSup) {
        return const ExteraBadgeInfo(
          status: ExteraBadgeStatus.supporter,
          documentId: supporterBadgeDocId,
          text: 'exteraGram Supporter',
        );
      }
    }
    return null;
  }

  void _bump() {
    if (!_disposed) {
      badgesTick.value++;
    }
  }

  void dispose() {
    _disposed = true;
    _activeClient?.close(force: true);
    _activeClient = null;
    badgesTick.dispose();
  }
}
