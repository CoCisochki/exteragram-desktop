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
    this.underlyingStatus,
    this.number,
  });

  final ExteraBadgeStatus status;
  final int documentId;
  final String text;
  final ExteraBadgeStatus? underlyingStatus;
  final int? number;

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
  static const String _profileDetailUrlPrefix =
      'https://api.exteragram.app/api/v1/profiles/';
  static const Duration _timeout = Duration(seconds: 8);
  static const Duration _profileDetailTtl = Duration(minutes: 10);
  static const int _maxProfileDetailsCache = 512;
  static const int _bareMask = 0xFFFFFFFFFFFF;

  final ValueNotifier<int> badgesTick = ValueNotifier<int>(0);

  Set<int> _developers = <int>{};
  Set<int> _officialChannels = <int>{};
  Set<int> _supporters = <int>{};
  Set<int> _supporterChannels = <int>{};
  Map<int, ({int documentId, String text})> _customBadges =
      <int, ({int documentId, String text})>{};
  final Map<
      (int, bool),
      ({
        String status,
        String type,
        int? number,
        int documentId,
        String text,
        bool deleted,
        DateTime fetchedAt,
      })> _profileDetails = <(int, bool),
      ({
        String status,
        String type,
        int? number,
        int documentId,
        String text,
        bool deleted,
        DateTime fetchedAt,
      })>{};
  final Map<(int, bool), Future<void>> _inflightProfileDetails =
      <(int, bool), Future<void>>{};
  final Set<HttpClient> _detailClients = <HttpClient>{};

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
    final sep = Platform.pathSeparator;
    try {
      final env = Platform.environment;
      if (Platform.isWindows) {
        final localAppData = env['LOCALAPPDATA'];
        final appData = env['APPDATA'];
        final userProfile = env['USERPROFILE'];
        final baseDir = (localAppData != null && localAppData.isNotEmpty)
            ? localAppData
            : (appData != null && appData.isNotEmpty)
                ? appData
                : (userProfile != null && userProfile.isNotEmpty)
                    ? '$userProfile${sep}AppData${sep}Local'
                    : null;
        if (baseDir != null) {
          return File('$baseDir${sep}exteragram${sep}extera_badges_cache.json');
        }
      } else {
        final xdgData = env['XDG_DATA_HOME'];
        final home = env['HOME'];
        final baseDir = (xdgData != null && xdgData.isNotEmpty)
            ? xdgData
            : (home != null && home.isNotEmpty)
                ? '$home$sep.local${sep}share'
                : null;
        if (baseDir != null) {
          return File('$baseDir${sep}exteragram${sep}extera_badges_cache.json');
        }
      }
    } catch (_) {}
    return File(
      '${Directory.systemTemp.path}${sep}exteragram${sep}extera_badges_cache.json',
    );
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
    File? tmp;
    try {
      final file = _cacheFile();
      if (!file.parent.existsSync()) {
        await file.parent.create(recursive: true);
      }
      tmp = File('${file.path}.tmp');
      await tmp.writeAsString(body, flush: true);
      await tmp.rename(file.path);
    } catch (_) {
      if (tmp != null) {
        try {
          if (await tmp.exists()) {
            await tmp.delete();
          }
        } catch (_) {}
      }
    }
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

  void _putProfileDetail(
    (int, bool) key,
    ({
      String status,
      String type,
      int? number,
      int documentId,
      String text,
      bool deleted,
      DateTime fetchedAt,
    }) value,
  ) {
    _profileDetails.remove(key);
    _profileDetails[key] = value;
    while (_profileDetails.length > _maxProfileDetailsCache) {
      _profileDetails.remove(_profileDetails.keys.first);
    }
  }

  Future<void> fetchProfileDetail(int bareId, {bool isChannel = false}) {
    if (_disposed || bareId <= 0) {
      return Future<void>.value();
    }
    final key = (bareId, isChannel);
    final cached = _profileDetails[key];
    if (cached != null &&
        DateTime.now().difference(cached.fetchedAt) < _profileDetailTtl) {
      return Future<void>.value();
    }
    final existing = _inflightProfileDetails[key];
    if (existing != null) {
      return existing;
    }
    final future = _runFetchProfileDetail(bareId, isChannel);
    _inflightProfileDetails[key] = future;
    return future.whenComplete(() {
      if (identical(_inflightProfileDetails[key], future)) {
        _inflightProfileDetails.remove(key);
      }
    });
  }

  Future<void> _runFetchProfileDetail(int bareId, bool isChannel) async {
    if (_disposed) {
      return;
    }
    final client = HttpClient()..connectionTimeout = _timeout;
    _detailClients.add(client);
    try {
      final req = await client
          .getUrl(Uri.parse('$_profileDetailUrlPrefix$bareId'))
          .timeout(_timeout);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.headers.set(HttpHeaders.userAgentHeader, 'exteraGram-Desktop');
      final res = await req.close().timeout(_timeout);
      if (res.statusCode == HttpStatus.notFound) {
        if (!_disposed) {
          _putProfileDetail((bareId, isChannel), (
            status: '',
            type: '',
            number: null,
            documentId: 0,
            text: '',
            deleted: false,
            fetchedAt: DateTime.now(),
          ));
        }
        return;
      }
      if (res.statusCode != HttpStatus.ok) {
        return;
      }
      final body = await res.transform(utf8.decoder).join().timeout(_timeout);
      if (_disposed || body.isEmpty) {
        return;
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        return;
      }
      final status =
          (decoded['status'] ?? '').toString().trim().toUpperCase();
      final type = (decoded['type'] ?? '').toString().trim().toUpperCase();
      final rawNumber = decoded['number'];
      final int? number = rawNumber is int
          ? rawNumber
          : (rawNumber is num
              ? rawNumber.toInt()
              : int.tryParse(rawNumber?.toString().trim() ?? ''));
      final rawBadge = decoded['badge'];
      var docId = 0;
      var text = '';
      if (rawBadge is Map) {
        docId = parseUint64Id(rawBadge['documentId'] ?? rawBadge['docId']);
        text = (rawBadge['text'] ?? '').toString().trim();
      }
      final deleted = decoded['deleted'] == true;
      final resolvedIsChannel = type == 'CHAT'
          ? true
          : (type == 'USER' ? false : isChannel);
      _putProfileDetail((bareId, resolvedIsChannel), (
        status: status,
        type: type,
        number: number,
        documentId: docId,
        text: text,
        deleted: deleted,
        fetchedAt: DateTime.now(),
      ));
      _bump();
    } catch (_) {
      // Ignore network/timeout failures offline.
    } finally {
      _detailClients.remove(client);
      client.close(force: true);
    }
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

    final detail = _profileDetails[(bareId, isChannelPeer)];
    if (detail != null && detail.deleted) {
      return null;
    }
    final detailMatchesKind = detail == null ||
        detail.type.isEmpty ||
        (detail.type == 'USER' && isUserPeer) ||
        (detail.type == 'CHAT' && isChannelPeer);
    final activeDetail = detailMatchesKind ? detail : null;
    final detailStatus = activeDetail?.status ?? '';

    final isDev = isUserPeer &&
        (_developers.contains(bareId) || detailStatus == 'DEVELOPER');
    final isOfficial = isChannelPeer &&
        (_officialChannels.contains(bareId) || detailStatus == 'DEVELOPER');
    final isSup = isUserPeer &&
        (_supporters.contains(bareId) || detailStatus == 'SUPPORTER');
    final isSupCh = isChannelPeer &&
        (_supporterChannels.contains(bareId) || detailStatus == 'SUPPORTER');

    final ExteraBadgeStatus? underlyingStatus = isDev
        ? ExteraBadgeStatus.developer
        : (isOfficial
            ? ExteraBadgeStatus.officialChannel
            : (isSup
                ? ExteraBadgeStatus.supporter
                : (isSupCh ? ExteraBadgeStatus.supporterChannel : null)));
    final number = activeDetail?.number;

    final compactCustom = _customBadges[bareId];
    final matchesOppositeUser = isChannelPeer &&
        !isOfficial &&
        !isSupCh &&
        (_developers.contains(bareId) || _supporters.contains(bareId));
    final matchesOppositeChannel = isUserPeer &&
        !isDev &&
        !isSup &&
        (_officialChannels.contains(bareId) ||
            _supporterChannels.contains(bareId));
    final allowCompactCustom = compactCustom != null &&
        !matchesOppositeUser &&
        !matchesOppositeChannel;

    final defaultDocId =
        (isDev || isOfficial) ? devBadgeDocId : supporterBadgeDocId;
    final detailHasCustom = activeDetail != null &&
        (activeDetail.text.isNotEmpty ||
            (activeDetail.documentId != 0 &&
                activeDetail.documentId != defaultDocId));

    if (allowCompactCustom || detailHasCustom) {
      final customDocId = (activeDetail != null && activeDetail.documentId != 0)
          ? activeDetail.documentId
          : (allowCompactCustom ? compactCustom.documentId : 0);
      final customText = (activeDetail != null && activeDetail.text.isNotEmpty)
          ? activeDetail.text
          : (allowCompactCustom ? compactCustom.text : '');
      final docId = customDocId != 0 ? customDocId : defaultDocId;
      final fallbackText = switch (underlyingStatus) {
        ExteraBadgeStatus.developer => 'exteraGram Developer',
        ExteraBadgeStatus.officialChannel => 'Official exteraGram Channel',
        ExteraBadgeStatus.supporter => 'exteraGram Supporter',
        ExteraBadgeStatus.supporterChannel => 'exteraGram Supporter Channel',
        _ => 'Verified exteraGram Badge',
      };
      return ExteraBadgeInfo(
        status: ExteraBadgeStatus.custom,
        documentId: docId,
        text: customText.isNotEmpty ? customText : fallbackText,
        underlyingStatus: underlyingStatus,
        number: number,
      );
    }

    if (underlyingStatus != null) {
      final docId = (activeDetail != null && activeDetail.documentId != 0)
          ? activeDetail.documentId
          : defaultDocId;
      final text = switch (underlyingStatus) {
        ExteraBadgeStatus.officialChannel => 'Official exteraGram Channel',
        ExteraBadgeStatus.supporterChannel => 'exteraGram Supporter Channel',
        ExteraBadgeStatus.developer => 'exteraGram Developer',
        ExteraBadgeStatus.supporter => 'exteraGram Supporter',
        ExteraBadgeStatus.custom => 'exteraGram Custom Badge',
      };
      return ExteraBadgeInfo(
        status: underlyingStatus,
        documentId: docId,
        text: text,
        number: number,
      );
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
    for (final client in _detailClients.toList(growable: false)) {
      client.close(force: true);
    }
    _detailClients.clear();
    _inflightProfileDetails.clear();
    badgesTick.dispose();
  }
}
