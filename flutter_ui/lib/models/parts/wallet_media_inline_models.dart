part of '../chat_models.dart';

class WalletTransferItem {
  const WalletTransferItem({
    this.id = '',
    this.hash = '',
    this.kind = '',
    this.status = '',
    this.incoming = false,
    this.amountNano = 0,
    this.feeNano = 0,
    this.counterparty = '',
    this.counterpartyName = '',
    this.comment = '',
    this.date = 0,
    this.pending = false,
    this.failed = false,
    this.stakingKind = '',
    this.nftAddress = '',
    this.nftName = '',
  });

  factory WalletTransferItem.fromJson(Map<String, dynamic> json) {
    final status = _parseString(json['status']);
    final statusLower = status.toLowerCase();
    return WalletTransferItem(
      id: _parseString(json['id']),
      hash: _parseString(json['hash']),
      kind: _parseString(json['kind']),
      status: status,
      incoming: _parseBool(json['incoming']),
      amountNano: parseUint64Id(json['amountNano']),
      feeNano: parseUint64Id(json['feeNano']),
      counterparty: _parseString(json['counterparty']),
      counterpartyName: _parseString(json['counterpartyName']),
      comment: _parseString(json['comment']),
      date: _parseInt(json['date']),
      pending: json['pending'] != null
          ? _parseBool(json['pending'])
          : (statusLower == 'pending'),
      failed: json['failed'] != null
          ? _parseBool(json['failed'])
          : (statusLower == 'failed'),
      stakingKind: _parseString(json['stakingKind']),
      nftAddress: _parseString(json['nftAddress']),
      nftName: _parseString(json['nftName']),
    );
  }

  final String id;
  final String hash;
  final String kind;
  final String status;
  final bool incoming;
  final int amountNano;
  final int feeNano;
  final String counterparty;
  final String counterpartyName;
  final String comment;
  final int date;
  final bool pending;
  final bool failed;
  final String stakingKind;
  final String nftAddress;
  final String nftName;
}

class WalletCollectibleItem {
  const WalletCollectibleItem({
    this.address = '',
    this.title = '',
    this.collectionTitle = '',
    this.description = '',
    this.imageUrl = '',
    this.slug = '',
    this.kind = '',
    this.docId = 0,
    this.giftId = 0,
    this.onSale = false,
    this.onCard = false,
    this.isGift = false,
  });

  factory WalletCollectibleItem.fromJson(Map<String, dynamic> json) {
    return WalletCollectibleItem(
      address: _parseString(json['address']),
      title: _parseString(json['title'] ?? json['name']),
      collectionTitle: _parseString(
          json['collectionTitle'] ?? json['collectionName']),
      description: _parseString(json['description']),
      imageUrl: _parseString(json['imageUrl']),
      slug: _parseString(json['slug']),
      kind: _parseString(json['kind']),
      docId: parseUint64Id(json['docId']),
      giftId: parseUint64Id(json['giftId']),
      onSale: _parseBool(json['onSale']),
      onCard: _parseBool(json['onCard']),
      isGift: _parseBool(json['isGift']),
    );
  }

  final String address;
  final String title;
  final String collectionTitle;
  final String description;
  final String imageUrl;
  final String slug;
  final String kind;
  final int docId;
  final int giftId;
  final bool onSale;
  final bool onCard;
  final bool isGift;

  String get name => title;
  String get collectionName => collectionTitle;
}

class TonConnectSessionItem {
  const TonConnectSessionItem({
    this.id = '',
    this.appName = '',
    this.appUrl = '',
    this.iconUrl = '',
    this.connectedAt = 0,
    this.status = '',
  });

  factory TonConnectSessionItem.fromJson(Map<String, dynamic> json) {
    return TonConnectSessionItem(
      id: _parseString(json['id']),
      appName: _parseString(json['appName'] ?? json['name']),
      appUrl: _parseString(json['appUrl'] ?? json['url']),
      iconUrl: _parseString(json['iconUrl']),
      connectedAt: _parseInt(json['connectedAt'] ?? json['date']),
      status: _parseString(json['status']),
    );
  }

  final String id;
  final String appName;
  final String appUrl;
  final String iconUrl;
  final int connectedAt;
  final String status;

  String get name => appName;
  String get url => appUrl;
  int get date => connectedAt;
}

class WalletOwnCardState {
  const WalletOwnCardState({
    this.address = '',
    this.balanceNano = 0,
    this.backgroundAddress = '',
    this.stickersComplete = true,
    this.stickers = const <Map<String, dynamic>>[],
    this.stickerAddresses = const <String>[],
  });

  const WalletOwnCardState.empty() : this();

  factory WalletOwnCardState.fromJson(Map<String, dynamic> json) {
    final rawStickers = _parseList(json['stickers']);
    final stickers = rawStickers
        .map(_parseMap)
        .whereType<Map<String, dynamic>>()
        .toList(growable: false);
    final rawAddrs = json['stickerAddresses'];
    final stickerAddresses = rawAddrs is List
        ? rawAddrs.map((e) => _parseString(e)).where((a) => a.isNotEmpty).toList(growable: false)
        : stickers
            .map((s) => _parseString(s['address']))
            .where((a) => a.isNotEmpty)
            .toList(growable: false);
    return WalletOwnCardState(
      address: _parseString(json['address']),
      balanceNano: parseUint64Id(json['balanceNano'] ?? json['balance']),
      backgroundAddress: _parseString(json['backgroundAddress']),
      stickersComplete: _parseBool(json['stickersComplete'], true),
      stickers: stickers,
      stickerAddresses: stickerAddresses,
    );
  }

  final String address;
  final int balanceNano;
  final String backgroundAddress;
  final bool stickersComplete;
  final List<Map<String, dynamic>> stickers;
  final List<String> stickerAddresses;
}

class WalletStakingInfo {
  const WalletStakingInfo({
    this.stakedNano = 0,
    this.availableNano = 0,
    this.pendingNano = 0,
    this.yearlyNano = 0,
    this.apr = 0.0,
    this.roundClosesAt = 0,
    this.halted = false,
    this.depositsClosed = false,
    this.error = '',
  });

  const WalletStakingInfo.empty() : this();

  factory WalletStakingInfo.fromJson(Map<String, dynamic> json) {
    return WalletStakingInfo(
      stakedNano: parseUint64Id(json['stakedNano']),
      availableNano: parseUint64Id(json['availableNano']),
      pendingNano: parseUint64Id(json['pendingNano']),
      yearlyNano: parseUint64Id(json['yearlyNano']),
      apr: (json['apr'] as num?)?.toDouble() ?? 0.0,
      roundClosesAt: (json['roundClosesAt'] as num?)?.toInt() ?? 0,
      halted: json['halted'] as bool? ?? false,
      depositsClosed: json['depositsClosed'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final int stakedNano;
  final int availableNano;
  final int pendingNano;
  final int yearlyNano;
  final double apr;
  final int roundClosesAt;
  final bool halted;
  final bool depositsClosed;
  final String error;
}

class TonConnectPendingRequest {
  const TonConnectPendingRequest({
    this.id = '',
    this.sessionId = '',
    this.kind = '',
    this.method = '',
    this.appName = '',
    this.appUrl = '',
    this.iconUrl = '',
    this.domain = '',
    this.recipient = '',
    this.amountNano = 0,
    this.feeNano = 0,
    this.comment = '',
    this.summary = '',
    this.validUntil = 0,
    this.messagesCount = 0,
    this.raw = const <String, dynamic>{},
  });

  factory TonConnectPendingRequest.fromJson(Map<String, dynamic> json) {
    return TonConnectPendingRequest(
      id: _parseString(json['id']),
      sessionId: _parseString(json['sessionId']),
      kind: _parseString(json['kind']),
      method: _parseString(json['method']),
      appName: _parseString(json['appName'] ?? json['name']),
      appUrl: _parseString(json['appUrl'] ?? json['url']),
      iconUrl: _parseString(json['iconUrl'] ?? json['icon']),
      domain: _parseString(json['domain']),
      recipient: _parseString(json['recipient']),
      amountNano: parseUint64Id(json['amountNano']),
      feeNano: parseUint64Id(json['feeNano']),
      comment: _parseString(json['comment']),
      summary: _parseString(json['summary']),
      validUntil: _parseInt(json['validUntil']),
      messagesCount: _parseInt(json['messagesCount']),
      raw: json,
    );
  }

  final String id;
  final String sessionId;
  final String kind;
  final String method;
  final String appName;
  final String appUrl;
  final String iconUrl;
  final String domain;
  final String recipient;
  final int amountNano;
  final int feeNano;
  final String comment;
  final String summary;
  final int validUntil;
  final int messagesCount;
  final Map<String, dynamic> raw;
}

typedef WalletStateInfo = WalletState;

class WalletState {
  const WalletState({
    this.available = false,
    this.ready = false,
    this.locked = false,
    this.status = '',
    this.custodyMode = '',
    this.signingReady = false,
    this.vaultUnlocked = false,
    this.backupEnabled = false,
    this.canExportPhrase = false,
    this.canEnableBackup = false,
    this.address = '',
    this.addressFriendly = '',
    this.balanceNano = 0,
    this.fiatCurrency = '',
    this.tonUsdRate = 0.0,
    this.transfers = const <WalletTransferItem>[],
    this.historyHasNext = false,
    this.collectibles = const <WalletCollectibleItem>[],
    this.collectiblesHasNext = false,
    this.tonConnectSessions = const <TonConnectSessionItem>[],
    this.pendingTonConnect,
    this.pendingTonConnectList = const <TonConnectPendingRequest>[],
    this.ownCard,
    this.error = '',
  });

  const WalletState.empty() : this();

  factory WalletState.fromJson(Map<String, dynamic> json) {
    final rawTransfers = _parseList(json['transfers'] ?? json['history']);
    final rawCollectibles = _parseList(json['collectibles']);
    final rawSessions = _parseList(json['tonConnectSessions']);
    final status = _parseString(json['status'] ?? json['presence']);
    final statusLower = status.toLowerCase();
    final available = _parseBool(json['available']);
    final signingReady = _parseBool(json['signingReady']);
    final rawPending = json['pendingTonConnect'];
    TonConnectPendingRequest? pendingTc;
    List<TonConnectPendingRequest> pendingTcList =
        const <TonConnectPendingRequest>[];
    final pendingMap = _parseMap(rawPending);
    if (pendingMap != null) {
      pendingTc = TonConnectPendingRequest.fromJson(pendingMap);
      pendingTcList = <TonConnectPendingRequest>[pendingTc];
    } else if (rawPending is List) {
      pendingTcList = rawPending
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(TonConnectPendingRequest.fromJson)
          .toList(growable: false);
      if (pendingTcList.isNotEmpty) {
        pendingTc = pendingTcList.first;
      }
    }
    final ownCardMap = _parseMap(json['ownCard']);
    final address = _parseString(json['address']);
    return WalletState(
      available: available,
      ready: json['ready'] != null
          ? _parseBool(json['ready'])
          : (statusLower == 'ready' ||
              statusLower == 'active' ||
              (available && signingReady)),
      locked: json['locked'] != null
          ? _parseBool(json['locked'])
          : (statusLower == 'locked' || statusLower == 'vault_locked'),
      status: status,
      custodyMode: _parseString(json['custodyMode']),
      signingReady: signingReady,
      vaultUnlocked: _parseBool(json['vaultUnlocked']),
      backupEnabled: _parseBool(json['backupEnabled']),
      canExportPhrase: _parseBool(json['canExportPhrase']),
      canEnableBackup: _parseBool(json['canEnableBackup']),
      address: address,
      addressFriendly: _parseString(json['addressFriendly'], address),
      balanceNano: parseUint64Id(json['balanceNano']),
      fiatCurrency: _parseString(json['fiatCurrency']),
      tonUsdRate: _parseDouble(json['tonUsdRate'] ?? json['fiatRate']),
      transfers: rawTransfers
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(WalletTransferItem.fromJson)
          .toList(growable: false),
      historyHasNext: _parseBool(json['historyHasNext']),
      collectibles: rawCollectibles
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(WalletCollectibleItem.fromJson)
          .toList(growable: false),
      collectiblesHasNext: _parseBool(json['collectiblesHasNext']),
      tonConnectSessions: rawSessions
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(TonConnectSessionItem.fromJson)
          .toList(growable: false),
      pendingTonConnect: pendingTc,
      pendingTonConnectList: pendingTcList,
      ownCard: ownCardMap != null
          ? WalletOwnCardState.fromJson(ownCardMap)
          : null,
      error: _parseString(json['error']),
    );
  }

  final bool available;
  final bool ready;
  final bool locked;
  final String status;
  final String custodyMode;
  final bool signingReady;
  final bool vaultUnlocked;
  final bool backupEnabled;
  final bool canExportPhrase;
  final bool canEnableBackup;
  final String address;
  final String addressFriendly;
  final int balanceNano;
  final String fiatCurrency;
  final double tonUsdRate;
  final List<WalletTransferItem> transfers;
  final bool historyHasNext;
  final List<WalletCollectibleItem> collectibles;
  final bool collectiblesHasNext;
  final List<TonConnectSessionItem> tonConnectSessions;
  final TonConnectPendingRequest? pendingTonConnect;
  final List<TonConnectPendingRequest> pendingTonConnectList;
  final WalletOwnCardState? ownCard;
  final String error;

  String get presence => status;
  double get fiatRate => tonUsdRate;
  List<WalletTransferItem> get history => transfers;
  double get balanceTon => balanceNano / 1000000000.0;
}

class VideoViewerState {
  const VideoViewerState({
    this.active = false,
    this.peerId = 0,
    this.msgId = 0,
    this.docId = 0,
    this.fileName = '',
    this.caption = '',
    this.localPath = '',
    this.playing = false,
    this.paused = false,
    this.stopped = true,
    this.muted = false,
    this.loop = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.speed = 1.0,
    this.volume = 1.0,
    this.width = 0,
    this.height = 0,
    this.buffering = false,
    this.error = '',
  });

  const VideoViewerState.inactive() : this();

  factory VideoViewerState.fromJson(Map<String, dynamic> json) {
    return VideoViewerState(
      active: json['active'] as bool? ?? false,
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      docId: parseUint64Id(json['docId']),
      fileName: json['fileName'] as String? ?? '',
      caption: json['caption'] as String? ?? '',
      localPath: json['localPath'] as String? ?? '',
      playing: json['playing'] as bool? ?? false,
      paused: json['paused'] as bool? ?? false,
      stopped: json['stopped'] as bool? ?? true,
      muted: json['muted'] as bool? ?? false,
      loop: json['loop'] as bool? ?? false,
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
      volume: (json['volume'] as num?)?.toDouble() ?? 1.0,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      buffering: json['buffering'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final bool active;
  final int peerId;
  final int msgId;
  final int docId;
  final String fileName;
  final String caption;
  final String localPath;
  final bool playing;
  final bool paused;
  final bool stopped;
  final bool muted;
  final bool loop;
  final int positionMs;
  final int durationMs;
  final double speed;
  final double volume;
  final int width;
  final int height;
  final bool buffering;
  final String error;
}

class AudioPlayerState {
  const AudioPlayerState({
    this.type = '',
    this.active = false,
    this.peerId = 0,
    this.msgId = 0,
    this.docId = 0,
    this.title = '',
    this.performer = '',
    this.isVoice = false,
    this.playing = false,
    this.paused = false,
    this.stopped = true,
    this.positionMs = 0,
    this.durationMs = 0,
    this.speed = 1.0,
    this.canNext = false,
    this.canPrev = false,
  });

  const AudioPlayerState.stopped() : this();

  factory AudioPlayerState.fromJson(Map<String, dynamic> json) {
    final stopped = json['stopped'] as bool? ?? true;
    final playing = json['playing'] as bool? ?? false;
    final paused = json['paused'] as bool? ?? false;
    final isVoice = json['isVoice'] as bool? ?? false;
    return AudioPlayerState(
      type: json['type'] as String? ?? (isVoice ? 'voice' : ''),
      active: json['active'] as bool? ?? (!stopped || playing || paused),
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      docId: parseUint64Id(json['docId']),
      title: json['title'] as String? ?? '',
      performer: json['performer'] as String? ?? '',
      isVoice: isVoice,
      playing: playing,
      paused: paused,
      stopped: stopped,
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
      canNext: json['canNext'] as bool? ?? false,
      canPrev: json['canPrev'] as bool? ?? false,
    );
  }

  final String type;
  final bool active;
  final int peerId;
  final int msgId;
  final int docId;
  final String title;
  final String performer;
  final bool isVoice;
  final bool playing;
  final bool paused;
  final bool stopped;
  final int positionMs;
  final int durationMs;
  final double speed;
  final bool canNext;
  final bool canPrev;
}

class TodoItemData {
  const TodoItemData({
    required this.id,
    this.title = '',
    this.completed = false,
    this.completedByPeerId = 0,
    this.completedAt = 0,
  });

  factory TodoItemData.fromJson(Map<String, dynamic> json) {
    return TodoItemData(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title'] as String? ?? '',
      completed: json['completed'] as bool? ?? false,
      completedByPeerId: parseUint64Id(json['completedByPeerId']),
      completedAt: (json['completedAt'] as num?)?.toInt() ?? 0,
    );
  }

  final int id;
  final String title;
  final bool completed;
  final int completedByPeerId;
  final int completedAt;

  TodoItemData copyWith({bool? completed}) {
    return TodoItemData(
      id: id,
      title: title,
      completed: completed ?? this.completed,
      completedByPeerId: completedByPeerId,
      completedAt: completedAt,
    );
  }
}

class TodoListData {
  const TodoListData({
    this.title = '',
    this.othersCanAppend = false,
    this.othersCanComplete = false,
    this.items = const <TodoItemData>[],
  });

  factory TodoListData.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return TodoListData(
      title: json['title'] as String? ?? '',
      othersCanAppend: json['othersCanAppend'] as bool? ?? false,
      othersCanComplete: json['othersCanComplete'] as bool? ?? false,
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(TodoItemData.fromJson)
          .toList(growable: false),
    );
  }

  final String title;
  final bool othersCanAppend;
  final bool othersCanComplete;
  final List<TodoItemData> items;

  TodoListData withItemCompleted(int todoId, bool completed) {
    return TodoListData(
      title: title,
      othersCanAppend: othersCanAppend,
      othersCanComplete: othersCanComplete,
      items: items
          .map((item) =>
              item.id == todoId ? item.copyWith(completed: completed) : item)
          .toList(growable: false),
    );
  }
}

class PaidMediaData {
  const PaidMediaData({
    this.starsAmount = 0,
    this.unlocked = false,
    this.mediaCount = 1,
    this.previewWidth = 0,
    this.previewHeight = 0,
    this.docIds = const <int>[],
    this.localPaths = const <String>[],
  });

  factory PaidMediaData.fromJson(Map<String, dynamic> json) {
    final rawDocIds = json['docIds'] as List<dynamic>? ?? const [];
    final rawPaths = json['localPaths'] as List<dynamic>? ?? const [];
    return PaidMediaData(
      starsAmount: (json['starsAmount'] as num?)?.toInt() ?? 0,
      unlocked: json['unlocked'] as bool? ?? false,
      mediaCount: (json['mediaCount'] as num?)?.toInt() ?? 1,
      previewWidth: (json['previewWidth'] as num?)?.toInt() ?? 0,
      previewHeight: (json['previewHeight'] as num?)?.toInt() ?? 0,
      docIds: rawDocIds
          .map(parseUint64Id)
          .where((id) => id != 0)
          .toList(growable: false),
      localPaths: rawPaths
          .map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList(growable: false),
    );
  }

  final int starsAmount;
  final bool unlocked;
  final int mediaCount;
  final int previewWidth;
  final int previewHeight;
  final List<int> docIds;
  final List<String> localPaths;

  PaidMediaData copyWith({
    int? starsAmount,
    bool? unlocked,
    int? mediaCount,
    int? previewWidth,
    int? previewHeight,
    List<int>? docIds,
    List<String>? localPaths,
  }) {
    return PaidMediaData(
      starsAmount: starsAmount ?? this.starsAmount,
      unlocked: unlocked ?? this.unlocked,
      mediaCount: mediaCount ?? this.mediaCount,
      previewWidth: previewWidth ?? this.previewWidth,
      previewHeight: previewHeight ?? this.previewHeight,
      docIds: docIds ?? this.docIds,
      localPaths: localPaths ?? this.localPaths,
    );
  }
}

class PollVoterItem {
  const PollVoterItem({
    required this.peerId,
    this.name = '',
    this.username = '',
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
    this.date = 0,
  });

  factory PollVoterItem.fromJson(Map<String, dynamic> json) {
    return PollVoterItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      date: (json['date'] as num?)?.toInt() ?? 0,
    );
  }

  final int peerId;
  final String name;
  final String username;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final int date;
}

class InlineBotResultItem {
  const InlineBotResultItem({
    required this.id,
    this.type = '',
    this.title = '',
    this.description = '',
    this.url = '',
    this.thumbUrl = '',
    this.sendText = '',
    this.docId = 0,
    this.width = 0,
    this.height = 0,
    this.duration = 0,
  });

  factory InlineBotResultItem.fromJson(Map<String, dynamic> json) {
    return InlineBotResultItem(
      id: json['id']?.toString() ?? '',
      type: json['type'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      url: json['url'] as String? ?? '',
      thumbUrl: json['thumbUrl'] as String? ?? '',
      sendText: json['sendText'] as String? ?? '',
      docId: parseUint64Id(json['docId']),
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      duration: (json['duration'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String type;
  final String title;
  final String description;
  final String url;
  final String thumbUrl;
  final String sendText;
  final int docId;
  final int width;
  final int height;
  final int duration;
}

class InlineBotResultsState {
  const InlineBotResultsState({
    this.peerId = 0,
    this.botId = 0,
    this.queryId = 0,
    this.botUsername = '',
    this.query = '',
    this.nextOffset = '',
    this.isGallery = false,
    this.switchPmText = '',
    this.switchPmParam = '',
    this.results = const <InlineBotResultItem>[],
    this.loading = false,
    this.error = '',
  });

  const InlineBotResultsState.empty() : this();

  factory InlineBotResultsState.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'] as List<dynamic>? ?? const [];
    return InlineBotResultsState(
      peerId: parseUint64Id(json['peerId']),
      botId: parseUint64Id(json['botId']),
      queryId: parseUint64Id(json['queryId']),
      botUsername: json['botUsername'] as String? ?? '',
      query: json['query'] as String? ?? '',
      nextOffset: json['nextOffset'] as String? ?? '',
      isGallery: json['isGallery'] as bool? ?? false,
      switchPmText: json['switchPmText'] as String? ?? '',
      switchPmParam: json['switchPmParam'] as String? ?? '',
      results: rawResults
          .whereType<Map<String, dynamic>>()
          .map(InlineBotResultItem.fromJson)
          .toList(growable: false),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final int peerId;
  final int botId;
  final int queryId;
  final String botUsername;
  final String query;
  final String nextOffset;
  final bool isGallery;
  final String switchPmText;
  final String switchPmParam;
  final List<InlineBotResultItem> results;
  final bool loading;
  final String error;
}

class FolderInviteInfo {
  const FolderInviteInfo({
    this.slug = '',
    this.title = '',
    this.filterId = 0,
    this.alreadyJoined = false,
    this.chatCount = 0,
    this.peerIds = const <int>[],
    this.peers = const <GlobalSearchPeer>[],
    this.error = '',
  });

  factory FolderInviteInfo.fromJson(Map<String, dynamic> json) {
    final rawIds = json['peerIds'] as List<dynamic>? ?? const [];
    final rawPeers = json['peers'] as List<dynamic>? ?? const [];
    return FolderInviteInfo(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      filterId: (json['filterId'] as num?)?.toInt() ?? 0,
      alreadyJoined: json['alreadyJoined'] as bool? ?? false,
      chatCount: (json['chatCount'] as num?)?.toInt() ?? 0,
      peerIds: rawIds
          .map(parseUint64Id)
          .where((id) => id != 0)
          .toList(growable: false),
      peers: rawPeers
          .whereType<Map<String, dynamic>>()
          .map(GlobalSearchPeer.fromJson)
          .toList(growable: false),
      error: json['error'] as String? ?? '',
    );
  }

  final String slug;
  final String title;
  final int filterId;
  final bool alreadyJoined;
  final int chatCount;
  final List<int> peerIds;
  final List<GlobalSearchPeer> peers;
  final String error;
}

class SavedSublistItem {
  const SavedSublistItem({
    required this.peerId,
    this.title = '',
    this.peerKind = 'user',
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
    this.isPinned = false,
    this.lastDate = 0,
    this.lastPreview = '',
    this.count = 0,
  });

  factory SavedSublistItem.fromJson(Map<String, dynamic> json) {
    return SavedSublistItem(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      peerKind: json['peerKind'] as String? ?? 'user',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      isPinned: json['isPinned'] as bool? ?? false,
      lastDate: (json['lastDate'] as num?)?.toInt() ?? 0,
      lastPreview: json['lastPreview'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }

  final int peerId;
  final String title;
  final String peerKind;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isPinned;
  final int lastDate;
  final String lastPreview;
  final int count;
}

class ScreenSourceItem {
  const ScreenSourceItem({
    required this.id,
    this.title = '',
    this.isWindow = false,
    this.hasAudio = false,
    this.width = 0,
    this.height = 0,
  });

  factory ScreenSourceItem.fromJson(Map<String, dynamic> json) {
    return ScreenSourceItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? json['name'] as String? ?? '',
      isWindow: json['isWindow'] as bool? ??
          ((json['type'] as String? ?? '') == 'window'),
      hasAudio: json['hasAudio'] as bool? ?? false,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String title;
  final bool isWindow;
  final bool hasAudio;
  final int width;
  final int height;
}

