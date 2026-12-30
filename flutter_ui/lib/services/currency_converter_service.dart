import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/chat_models.dart';
import '../state/extera_config.dart';

class CurrencyMatch {
  const CurrencyMatch({
    required this.start,
    required this.end,
    required this.rawText,
    required this.sourceAmount,
    required this.sourceCurrency,
    required this.targetCurrency,
    required this.convertedAmount,
    required this.formattedResult,
  });

  final int start;
  final int end;
  final String rawText;
  final double sourceAmount;
  final String sourceCurrency;
  final String targetCurrency;
  final double convertedAmount;
  final String formattedResult; // e.g. '≈ ₽10 744' or '≈ $12.40'

  String get sourceCode => sourceCurrency;
  String get targetCode => targetCurrency;
  String get formatted => formattedResult;
}

class InlineEvalResult {
  const InlineEvalResult({
    required this.expressionStart,
    required this.expressionEnd,
    required this.expressionText,
    required this.formattedResult,
    required this.insertText,
  });

  final int expressionStart;
  final int expressionEnd;
  final String expressionText;
  final String formattedResult; // e.g. '₽8 350' or '500'
  final String insertText; // text replacing trailing '=' when Space/tap triggered
}

class CurrencyConverterService extends ChangeNotifier {
  CurrencyConverterService._() {
    _usdRates.addAll(_baselineUsdRates);
    _loadCacheSync();
    unawaited(Future<void>.microtask(ensureFresh));
  }

  static final CurrencyConverterService instance = CurrencyConverterService._();

  static const List<String> defaultCurrencyOptions = <String>[
    'auto',
    'USD',
    'RUB',
    'EUR',
    'UAH',
    'KZT',
    'GBP',
    'BYN',
    'TRY',
    'TON',
    'XTR',
  ];

  static const String _coinbaseUrl =
      'https://api.coinbase.com/v2/exchange-rates?currency=USD';
  static const Duration _httpTimeout = Duration(seconds: 6);
  static const Duration _refreshStaleAfter = Duration(minutes: 5);
  static const Duration _cacheMaxAge = Duration(hours: 24);
  static const Duration _retryCooldown = Duration(seconds: 30);
  static const double starsUsdRate = 0.013;

  static const Map<String, double> _baselineUsdRates = <String, double>{
    'USD': 1.0,
    'EUR': 1.08,
    'GBP': 1.27,
    'RUB': 1.0 / 90.0,
    'UAH': 1.0 / 41.5,
    'KZT': 1.0 / 500.0,
    'TRY': 1.0 / 35.0,
    'BYN': 1.0 / 3.27,
    'PLN': 1.0 / 4.0,
    'CNY': 1.0 / 7.25,
    'JPY': 1.0 / 152.0,
    'AED': 1.0 / 3.6725,
    'INR': 1.0 / 85.0,
    'ILS': 1.0 / 3.65,
    'CZK': 1.0 / 23.5,
    'CHF': 1.0 / 0.88,
    'CAD': 1.0 / 1.40,
    'AUD': 1.0 / 1.54,
    'KRW': 1.0 / 1400.0,
    'THB': 1.0 / 34.0,
    'VND': 1.0 / 25400.0,
    'GEL': 1.0 / 2.75,
    'AZN': 1.0 / 1.70,
    'AMD': 1.0 / 390.0,
    'UZS': 1.0 / 12800.0,
    'KGS': 1.0 / 87.0,
    'BRL': 1.0 / 5.8,
    'MXN': 1.0 / 20.0,
    'SGD': 1.0 / 1.34,
    'HKD': 1.0 / 7.78,
    'SEK': 1.0 / 10.8,
    'HUF': 1.0 / 385.0,
    'USDT': 1.0,
    'USDC': 1.0,
    'TON': 3.5,
    'BTC': 85000.0,
    'ETH': 2500.0,
    'SOL': 140.0,
    'XTR': starsUsdRate,
  };

  static const Set<String> _cryptoCodes = <String>{
    'TON',
    'BTC',
    'ETH',
    'USDT',
    'USDC',
    'SOL',
  };

  static const Set<String> _ambiguousLowercaseCodes = <String>{
    'TRY',
    'SOL',
    'GEL',
    'AMD',
    'ALL',
    'TOP',
    'SOS',
    'BOB',
    'CUP',
    'CAD',
    'MXN',
  };

  static const Map<String, String> _symbolToCode = <String, String>{
    r'$': 'USD',
    '€': 'EUR',
    '₽': 'RUB',
    '£': 'GBP',
    '₴': 'UAH',
    '₸': 'KZT',
    '₺': 'TRY',
    '¥': 'JPY',
    '₹': 'INR',
    '₪': 'ILS',
    '₩': 'KRW',
    '₾': 'GEL',
    '₼': 'AZN',
    '֏': 'AMD',
    '₫': 'VND',
    '฿': 'THB',
    '₿': 'BTC',
    '★': 'XTR',
    '⭐': 'XTR',
  };

  static const Map<String, String> _prefixDisplaySymbols = <String, String>{
    'USD': r'$',
    'EUR': '€',
    'RUB': '₽',
    'GBP': '£',
    'UAH': '₴',
    'KZT': '₸',
    'TRY': '₺',
    'JPY': '¥',
    'CNY': '¥',
    'INR': '₹',
    'ILS': '₪',
    'KRW': '₩',
    'GEL': '₾',
    'AZN': '₼',
    'AMD': '֏',
    'VND': '₫',
    'THB': '฿',
  };

  static const Map<String, String> _suffixDisplayLabels = <String, String>{
    'PLN': 'zł',
    'XTR': 'Stars',
  };

  static const Map<String, String> _wordToCode = <String, String>{
    // USD
    'usd': 'USD',
    'доллар': 'USD',
    'доллара': 'USD',
    'долларов': 'USD',
    'доллары': 'USD',
    'долларах': 'USD',
    'долл': 'USD',
    'бакс': 'USD',
    'бакса': 'USD',
    'баксов': 'USD',
    'баксы': 'USD',
    'баксах': 'USD',
    'dollar': 'USD',
    'dollars': 'USD',
    'buck': 'USD',
    'bucks': 'USD',
    // EUR
    'eur': 'EUR',
    'евро': 'EUR',
    'euro': 'EUR',
    'euros': 'EUR',
    // RUB
    'rub': 'RUB',
    'rur': 'RUB',
    'руб': 'RUB',
    'рубль': 'RUB',
    'рубля': 'RUB',
    'рублей': 'RUB',
    'рубли': 'RUB',
    'рублях': 'RUB',
    'р': 'RUB',
    'ruble': 'RUB',
    'rubles': 'RUB',
    'rouble': 'RUB',
    'roubles': 'RUB',
    // GBP
    'gbp': 'GBP',
    'фунт': 'GBP',
    'фунта': 'GBP',
    'фунтов': 'GBP',
    'фунты': 'GBP',
    'фунтах': 'GBP',
    'pound': 'GBP',
    'pounds': 'GBP',
    // UAH
    'uah': 'UAH',
    'грн': 'UAH',
    'гривна': 'UAH',
    'гривны': 'UAH',
    'гривен': 'UAH',
    'гривнах': 'UAH',
    'гривня': 'UAH',
    'гривні': 'UAH',
    'hryvnia': 'UAH',
    'hryvnias': 'UAH',
    // KZT
    'kzt': 'KZT',
    'тг': 'KZT',
    'тенге': 'KZT',
    'tenge': 'KZT',
    // TRY
    'лира': 'TRY',
    'лиры': 'TRY',
    'лир': 'TRY',
    'лирах': 'TRY',
    'lira': 'TRY',
    'liras': 'TRY',
    // CNY / JPY
    'cny': 'CNY',
    'rmb': 'CNY',
    'юань': 'CNY',
    'юаня': 'CNY',
    'юаней': 'CNY',
    'юани': 'CNY',
    'юанях': 'CNY',
    'yuan': 'CNY',
    'jpy': 'JPY',
    'иена': 'JPY',
    'иены': 'JPY',
    'иен': 'JPY',
    'иенах': 'JPY',
    'йена': 'JPY',
    'йены': 'JPY',
    'йен': 'JPY',
    'йенах': 'JPY',
    'yen': 'JPY',
    // PLN / BYN / other fiat
    'pln': 'PLN',
    'zł': 'PLN',
    'zl': 'PLN',
    'злотый': 'PLN',
    'злотого': 'PLN',
    'злотых': 'PLN',
    'злотые': 'PLN',
    'zloty': 'PLN',
    'zlotys': 'PLN',
    'byn': 'BYN',
    'aed': 'AED',
    'дирхам': 'AED',
    'дирхама': 'AED',
    'дирхамов': 'AED',
    'dirham': 'AED',
    'dirhams': 'AED',
    'inr': 'INR',
    'рупия': 'INR',
    'рупии': 'INR',
    'рупий': 'INR',
    'rupee': 'INR',
    'rupees': 'INR',
    'ils': 'ILS',
    'шекель': 'ILS',
    'шекеля': 'ILS',
    'шекелей': 'ILS',
    'shekel': 'ILS',
    'shekels': 'ILS',
    'czk': 'CZK',
    'kč': 'CZK',
    'chf': 'CHF',
    'франк': 'CHF',
    'франка': 'CHF',
    'франков': 'CHF',
    'franc': 'CHF',
    'francs': 'CHF',
    'aud': 'AUD',
    'krw': 'KRW',
    'thb': 'THB',
    'vnd': 'VND',
    'azn': 'AZN',
    'uzs': 'UZS',
    'сум': 'UZS',
    'сумов': 'UZS',
    'kgs': 'KGS',
    'сом': 'KGS',
    'сомов': 'KGS',
    'brl': 'BRL',
    'sgd': 'SGD',
    'hkd': 'HKD',
    'sek': 'SEK',
    'huf': 'HUF',
    // Crypto & Telegram Stars
    'ton': 'TON',
    'gram': 'TON',
    'grams': 'TON',
    'тон': 'TON',
    'тона': 'TON',
    'тонов': 'TON',
    'тонах': 'TON',
    'toncoin': 'TON',
    'toncoins': 'TON',
    'тонкоин': 'TON',
    'тонкоина': 'TON',
    'тонкоинов': 'TON',
    'btc': 'BTC',
    'биткоин': 'BTC',
    'биткоина': 'BTC',
    'биткоинов': 'BTC',
    'биткоины': 'BTC',
    'биткоинах': 'BTC',
    'биткойн': 'BTC',
    'биткойна': 'BTC',
    'биткойнов': 'BTC',
    'биткойны': 'BTC',
    'биткойнах': 'BTC',
    'bitcoin': 'BTC',
    'bitcoins': 'BTC',
    'eth': 'ETH',
    'эфир': 'ETH',
    'эфира': 'ETH',
    'эфиров': 'ETH',
    'эфириум': 'ETH',
    'эфириума': 'ETH',
    'эфириумов': 'ETH',
    'эфириумах': 'ETH',
    'ethereum': 'ETH',
    'ether': 'ETH',
    'usdt': 'USDT',
    'tether': 'USDT',
    'usdc': 'USDC',
    'solana': 'SOL',
    'солана': 'SOL',
    'соланы': 'SOL',
    'xtr': 'XTR',
    'star': 'XTR',
    'stars': 'XTR',
    'звезда': 'XTR',
    'звезды': 'XTR',
    'звёзды': 'XTR',
    'звезд': 'XTR',
    'звёзд': 'XTR',
    'звездах': 'XTR',
    'звёздах': 'XTR',
    'звездами': 'XTR',
    'звёздами': 'XTR',
    'звезду': 'XTR',
  };

  static const Set<String> _conversionWords = <String>{'to', 'in', 'в'};

  static final RegExp _urlRegex = RegExp(
    r'(?:https?|ftp)://\S+|t\.me/\S+',
    caseSensitive: false,
  );

  static final RegExp _currencySpanRegex = RegExp(
    r'(?:([$€₽£₴₸₺¥₹₪₩₾₼֏₫฿₿★⭐])\uFE0F?\s*(\d{1,3}(?:[ \u00A0]\d{3})+|\d+(?:[.,]\d+)*))'
    r'|(?:\b([A-Z]{3,4})\s+(\d{1,3}(?:[ \u00A0]\d{3})+|\d+(?:[.,]\d+)*)\b)'
    r'|(?:(\d{1,3}(?:[ \u00A0]\d{3})+|\d+(?:[.,]\d+)*)\s*(?:([$€₽£₴₸₺¥₹₪₩₾₼֏₫฿₿★⭐])\uFE0F?|([A-Za-z\u0400-\u04FFłč]+)\.?))',
  );

  final Map<String, double> _usdRates = <String, double>{};
  double _tonUsd = 0.0;
  int _ratesTimestampMs = 0;
  int _lastAttemptMs = 0;
  bool _inFlight = false;
  bool _notifyScheduled = false;

  void _scheduleNotifyListeners() {
    if (_notifyScheduled) {
      return;
    }
    _notifyScheduled = true;
    scheduleMicrotask(() {
      _notifyScheduled = false;
      notifyListeners();
    });
  }

  DateTime? get lastUpdatedAt => _ratesTimestampMs > 0
      ? DateTime.fromMillisecondsSinceEpoch(_ratesTimestampMs)
      : null;

  bool get isRefreshing => _inFlight;

  double get tonUsd => _tonUsd;

  set tonUsd(double value) {
    if (value.isFinite && value > 0) {
      final changed = (_tonUsd - value).abs() > 1e-9;
      _tonUsd = value;
      _usdRates['TON'] = value;
      if (changed) {
        _scheduleNotifyListeners();
      }
    }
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
          return File('$baseDir${sep}exteragram${sep}exchange_rates.json');
        }
      } else {
        final xdgCache = env['XDG_CACHE_HOME'];
        final home = env['HOME'];
        final xdgData = env['XDG_DATA_HOME'];
        final baseDir = (xdgCache != null && xdgCache.isNotEmpty)
            ? xdgCache
            : (home != null && home.isNotEmpty)
                ? '$home$sep.cache'
                : (xdgData != null && xdgData.isNotEmpty)
                    ? xdgData
                    : null;
        if (baseDir != null) {
          return File('$baseDir${sep}exteragram${sep}exchange_rates.json');
        }
      }
    } catch (_) {}
    return File(
      '${Directory.systemTemp.path}${sep}exteragram${sep}exchange_rates.json',
    );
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
      if (decoded is! Map<String, dynamic>) {
        return;
      }
      final ts = (decoded['timestampMs'] as num?)?.toInt() ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (ts <= 0 || nowMs - ts > _cacheMaxAge.inMilliseconds) {
        return;
      }
      final rawRates = decoded['usdRates'];
      if (rawRates is Map) {
        rawRates.forEach((k, v) {
          final code = normalizeCode('$k');
          if (code.isNotEmpty && v is num) {
            final d = v.toDouble();
            if (d.isFinite && d > 0) {
              _usdRates[code] = d;
            }
          }
        });
        _usdRates['USD'] = 1.0;
        _usdRates['XTR'] = starsUsdRate;
        if (_tonUsd > 0) {
          _usdRates['TON'] = _tonUsd;
        }
        _ratesTimestampMs = ts;
      }
    } catch (_) {}
  }

  Future<void> _saveCacheAsync() async {
    File? tmp;
    try {
      final file = _cacheFile();
      if (!file.parent.existsSync()) {
        await file.parent.create(recursive: true);
      }
      final payload = jsonEncode(<String, dynamic>{
        'timestampMs': _ratesTimestampMs,
        'usdRates': _usdRates,
      });
      tmp = File('${file.path}.tmp');
      await tmp.writeAsString(payload, flush: true);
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

  void ensureFresh({double? tonUsd, bool force = false}) {
    if (tonUsd != null && tonUsd > 0) {
      this.tonUsd = tonUsd;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (force ||
        _ratesTimestampMs == 0 ||
        nowMs - _ratesTimestampMs > _refreshStaleAfter.inMilliseconds) {
      unawaited(refresh(force: force));
    }
  }

  Future<bool> refresh({bool force = false}) async {
    if (_inFlight) {
      return false;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cooldownMs = force ? 3000 : _retryCooldown.inMilliseconds;
    if (_lastAttemptMs != 0 && nowMs - _lastAttemptMs < cooldownMs) {
      return false;
    }
    _inFlight = true;
    _lastAttemptMs = nowMs;
    _scheduleNotifyListeners();

    final client = HttpClient()..connectionTimeout = _httpTimeout;
    try {
      final req =
          await client.getUrl(Uri.parse(_coinbaseUrl)).timeout(_httpTimeout);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final res = await req.close().timeout(_httpTimeout);
      if (res.statusCode != HttpStatus.ok) {
        return false;
      }
      final body =
          await res.transform(utf8.decoder).join().timeout(_httpTimeout);
      if (body.isEmpty) {
        return false;
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return false;
      }
      final data = decoded['data'];
      if (data is! Map<String, dynamic>) {
        return false;
      }
      final rawRates = data['rates'];
      if (rawRates is! Map) {
        return false;
      }
      final next = Map<String, double>.from(_baselineUsdRates);
      var parsedCount = 0;
      rawRates.forEach((k, v) {
        final code = normalizeCode('$k');
        final val = double.tryParse('$v');
        if (code.isNotEmpty && val != null && val.isFinite && val > 0) {
          next[code] = 1.0 / val;
          parsedCount++;
        }
      });
      if (parsedCount == 0) {
        return false;
      }
      next['USD'] = 1.0;
      next['XTR'] = starsUsdRate;
      if (_tonUsd > 0) {
        next['TON'] = _tonUsd;
      }
      _usdRates
        ..clear()
        ..addAll(next);
      _ratesTimestampMs = DateTime.now().millisecondsSinceEpoch;
      unawaited(_saveCacheAsync());
      return true;
    } catch (_) {
      return false;
    } finally {
      _inFlight = false;
      client.close(force: true);
      _scheduleNotifyListeners();
    }
  }

  static String normalizeCode(String raw) {
    final clean = raw.trim().toUpperCase();
    if (clean == 'GRAM') {
      return 'TON';
    }
    if (clean == 'RUR') {
      return 'RUB';
    }
    return clean;
  }

  bool supports(String code) => _usdRates.containsKey(normalizeCode(code));

  double? usdRateOf(String code) {
    final norm = normalizeCode(code);
    if (norm == 'XTR') {
      return starsUsdRate;
    }
    if (norm == 'TON' && _tonUsd > 0) {
      return _tonUsd;
    }
    return _usdRates[norm];
  }

  double? convert(double amount, String fromCode, String toCode) {
    if (!amount.isFinite) {
      return null;
    }
    final fromNorm = normalizeCode(fromCode);
    final toNorm = normalizeCode(toCode);
    if (fromNorm == toNorm) {
      return amount;
    }
    final fromUsd = usdRateOf(fromNorm);
    final toUsd = usdRateOf(toNorm);
    if (fromUsd == null || toUsd == null || toUsd <= 0) {
      return null;
    }
    final result = amount * (fromUsd / toUsd);
    return result.isFinite ? result : null;
  }

  String resolveTargetCurrency(ExteraConfig cfg, {String? selfPhone}) {
    final configured = cfg.inlineDefaultCurrency.trim();
    if (configured.isNotEmpty && configured.toLowerCase() != 'auto') {
      final norm = normalizeCode(configured);
      if (supports(norm)) {
        return norm;
      }
    }
    final digits = (selfPhone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('77')) {
      return 'KZT';
    }
    if (digits.startsWith('7')) {
      return 'RUB';
    }
    if (digits.startsWith('380')) {
      return 'UAH';
    }
    return 'USD';
  }

  String? _resolveCurrencyWord(
    String rawWord, {
    required bool allowAmbiguousLowercase,
  }) {
    var clean = rawWord.trim();
    if (clean.endsWith('.')) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (clean.isEmpty) {
      return null;
    }
    final lower = clean.toLowerCase();
    final mapped = _wordToCode[lower];
    if (mapped != null) {
      return mapped;
    }
    final upper = normalizeCode(clean);
    if (!supports(upper)) {
      return null;
    }
    final isAllUpper =
        clean == clean.toUpperCase() && clean != clean.toLowerCase();
    if (_ambiguousLowercaseCodes.contains(upper) &&
        !isAllUpper &&
        !allowAmbiguousLowercase) {
      return null;
    }
    if (allowAmbiguousLowercase || isAllUpper || clean.length >= 3) {
      return upper;
    }
    return null;
  }

  List<CurrencyMatch> findMatchesInText(
    String text, {
    required String targetCurrency,
  }) {
    if (text.isEmpty) {
      return const <CurrencyMatch>[];
    }
    if (!_inFlight) {
      ensureFresh();
    }
    final normTarget = normalizeCode(targetCurrency);
    if (!supports(normTarget)) {
      return const <CurrencyMatch>[];
    }

    final urlRanges = <({int start, int end})>[
      for (final m in _urlRegex.allMatches(text)) (start: m.start, end: m.end),
    ];

    bool overlapsUrl(int s, int e) {
      for (final r in urlRanges) {
        if (s < r.end && e > r.start) {
          return true;
        }
      }
      return false;
    }

    final matches = <CurrencyMatch>[];
    var cursor = 0;

    for (final m in _currencySpanRegex.allMatches(text)) {
      final start = m.start;
      var end = m.end;
      if (start < cursor) {
        continue;
      }
      if (overlapsUrl(start, end)) {
        continue;
      }

      // Guard against message IDs (#1234), mentions (@u100), and timestamps (12:30).
      if (start > 0) {
        final prev = text[start - 1];
        if (prev == '#' || prev == '@' || prev == ':' || _isWordChar(prev)) {
          continue;
        }
      }
      if (end < text.length) {
        final next = text[end];
        if (next == ':' || _isWordChar(next)) {
          continue;
        }
      }

      String? sourceCode;
      String? numStr;

      if (m.group(1) != null && m.group(2) != null) {
        sourceCode = _symbolToCode[m.group(1)!];
        numStr = m.group(2)!;
        final numEnd = m.start + m.group(0)!.length;
        if (numEnd < text.length && text[numEnd] == ':') {
          continue;
        }
        if (sourceCode != null) {
          final tail = text.substring(end);
          final tailMatch = RegExp(r'^\s+([A-Za-z]{3,4})\b').firstMatch(tail);
          if (tailMatch != null) {
            final tailCode = _resolveCurrencyWord(
              tailMatch.group(1)!,
              allowAmbiguousLowercase: false,
            );
            if (tailCode == sourceCode) {
              end += tailMatch.end;
            }
          }
        }
      } else if (m.group(3) != null && m.group(4) != null) {
        sourceCode = _resolveCurrencyWord(
          m.group(3)!,
          allowAmbiguousLowercase: false,
        );
        numStr = m.group(4)!;
      } else if (m.group(5) != null) {
        numStr = m.group(5)!;
        if (m.group(6) != null) {
          sourceCode = _symbolToCode[m.group(6)!];
        } else if (m.group(7) != null) {
          final wordToken = m.group(7)!;
          sourceCode = _resolveCurrencyWord(
            wordToken,
            allowAmbiguousLowercase: false,
          );
          if (sourceCode != null && m.group(0)!.endsWith('.')) {
            final lowerWord = wordToken.toLowerCase();
            const dottedAbbr = <String>{'руб', 'р', 'грн', 'тг', 'долл'};
            if (!dottedAbbr.contains(lowerWord)) {
              end -= 1;
            }
          }
        }
      }

      if (sourceCode == null || numStr == null) {
        continue;
      }
      if (sourceCode == normTarget) {
        cursor = end;
        continue;
      }

      final amount = _parseFormattedNumber(numStr);
      if (amount == null || amount <= 0) {
        continue;
      }

      final converted = convert(amount, sourceCode, normTarget);
      if (converted == null || !converted.isFinite) {
        continue;
      }

      final rawText = text.substring(start, end);
      matches.add(
        CurrencyMatch(
          start: start,
          end: end,
          rawText: rawText,
          sourceAmount: amount,
          sourceCurrency: sourceCode,
          targetCurrency: normTarget,
          convertedAmount: converted,
          formattedResult: '≈ ${formatCurrencyAmount(converted, normTarget)}',
        ),
      );
      cursor = end;
    }

    return matches;
  }

  InlineEvalResult? evaluateComposerTrailingEquals(
    String text, {
    required String targetCurrency,
  }) {
    if (text.length < 2) {
      return null;
    }
    final trimmedRight = text.trimRight();
    if (trimmedRight.length < 2 || !trimmedRight.endsWith('=')) {
      return null;
    }
    final eqIdx = trimmedRight.length - 1;
    final prevChar = trimmedRight[eqIdx - 1];
    if (prevChar == '=' || prevChar == '!' || prevChar == '<' || prevChar == '>') {
      return null;
    }
    if (!_inFlight) {
      ensureFresh();
    }

    final normTarget = normalizeCode(targetCurrency);
    final spacedBeforeEquals = prevChar == ' ' || prevChar == '\t';

    var start = _expressionStart(trimmedRight, eqIdx);
    while (start != null) {
      final candidate = trimmedRight.substring(start, eqIdx).trim();
      if (candidate.isNotEmpty && !_looksLikeDate(candidate)) {
        final formattedResult = _tryEvaluateExpression(
          candidate,
          targetCurrency: normTarget,
        );
        if (formattedResult != null) {
          final insert =
              spacedBeforeEquals ? '= $formattedResult' : '=$formattedResult';
          return InlineEvalResult(
            expressionStart: start,
            expressionEnd: trimmedRight.length,
            expressionText: trimmedRight.substring(start, trimmedRight.length),
            formattedResult: formattedResult,
            insertText: insert,
          );
        }
      }
      start = _nextCandidateStart(trimmedRight, start, eqIdx);
    }
    return null;
  }

  String? _tryEvaluateExpression(
    String expr, {
    required String targetCurrency,
  }) {
    final tokens = _tokenize(expr);
    if (tokens == null || tokens.isEmpty) {
      return null;
    }
    final parser = _ExprParser(tokens, this);
    final parsed = parser.parse();
    if (parsed == null) {
      return null;
    }

    var value = parsed.value;
    var unit = parsed.unit;
    final explicitTarget = parsed.explicitTarget;

    if (explicitTarget != null) {
      if (unit == null) {
        return null;
      }
      final converted = convert(value, unit, explicitTarget);
      if (converted == null) {
        return null;
      }
      value = converted;
      unit = explicitTarget;
    } else if (unit != null) {
      if (unit == targetCurrency) {
        if (!parsed.hasOperation) {
          return null;
        }
      } else if (supports(targetCurrency)) {
        final converted = convert(value, unit, targetCurrency);
        if (converted == null) {
          return null;
        }
        value = converted;
        unit = targetCurrency;
      }
    } else if (!parsed.hasOperation) {
      return null;
    }

    if (!value.isFinite) {
      return null;
    }

    if (unit != null) {
      return formatCurrencyAmount(value, unit);
    }
    return formatPlainNumber(value);
  }

  List<_ExprToken>? _tokenize(String expr) {
    final out = <_ExprToken>[];
    var i = 0;
    while (i < expr.length) {
      final ch = expr[i];
      if (ch == ' ' || ch == '\t' || ch == '\u00A0' || ch == '\uFE0F') {
        i++;
        continue;
      }
      if (ch == '(') {
        out.add(const _ExprToken(_TokKind.lparen));
        i++;
        continue;
      }
      if (ch == ')') {
        out.add(const _ExprToken(_TokKind.rparen));
        i++;
        continue;
      }
      if (ch == '+' ||
          ch == '-' ||
          ch == '−' ||
          ch == '*' ||
          ch == '×' ||
          ch == '·' ||
          ch == '/' ||
          ch == '÷' ||
          ch == '^' ||
          ch == '%') {
        final normOp = switch (ch) {
          '−' => '-',
          '×' || '·' => '*',
          '÷' => '/',
          _ => ch,
        };
        out.add(_ExprToken(_TokKind.op, text: normOp));
        i++;
        continue;
      }
      final symCode = _symbolToCode[ch];
      if (symCode != null) {
        out.add(_ExprToken(_TokKind.currency, text: symCode));
        i++;
        continue;
      }
      if (_isDigit(ch)) {
        final start = i;
        while (i < expr.length) {
          final c = expr[i];
          if (_isDigit(c) || c == '.' || c == ',') {
            i++;
          } else if ((c == ' ' || c == '\u00A0') &&
              i + 3 < expr.length &&
              _isDigit(expr[i + 1]) &&
              _isDigit(expr[i + 2]) &&
              _isDigit(expr[i + 3]) &&
              (i + 4 >= expr.length || !_isDigit(expr[i + 4]))) {
            i++;
          } else {
            break;
          }
        }
        final numVal = _parseFormattedNumber(expr.substring(start, i));
        if (numVal == null) {
          return null;
        }
        out.add(_ExprToken(_TokKind.number, number: numVal));
        continue;
      }
      if (_isLetter(ch)) {
        final start = i;
        while (i < expr.length && (_isLetter(expr[i]) || expr[i] == '.')) {
          i++;
        }
        final rawWord = expr.substring(start, i);
        final lower = rawWord.replaceAll('.', '').toLowerCase();
        if (_conversionWords.contains(lower)) {
          out.add(_ExprToken(_TokKind.conversion, text: lower));
          continue;
        }
        final code = _resolveCurrencyWord(
          rawWord,
          allowAmbiguousLowercase: true,
        );
        if (code == null) {
          return null;
        }
        out.add(_ExprToken(_TokKind.currency, text: code));
        continue;
      }
      return null;
    }
    return out;
  }

  static int? _expressionStart(String text, int equalsIdx) {
    final limit = math.max(0, equalsIdx - 96);
    var idx = equalsIdx - 1;
    while (idx >= limit && _isExpressionChar(text[idx])) {
      idx--;
    }
    var start = idx + 1;
    while (start < equalsIdx && _isBlank(text[start])) {
      start++;
    }
    if (start >= equalsIdx) {
      return null;
    }
    if (start > 0 && (_isWordChar(text[start - 1]) || text[start - 1] == ':')) {
      return null;
    }
    return start;
  }

  static int? _nextCandidateStart(String text, int from, int end) {
    var idx = from;
    while (idx < end) {
      final c = text[idx];
      idx++;
      if (c == '(') {
        return idx;
      }
      if (_isBlank(c)) {
        while (idx < end && _isBlank(text[idx])) {
          idx++;
        }
        return idx < end ? idx : null;
      }
    }
    return null;
  }

  static bool _looksLikeDate(String s) {
    return RegExp(r'^\d{1,4}([./-])\d{1,2}\1\d{2,4}$').hasMatch(s);
  }

  static double? _parseFormattedNumber(String raw) {
    final s = raw.replaceAll(RegExp(r'[ \u00A0\u202F]'), '');
    if (s.isEmpty) {
      return null;
    }
    final hasComma = s.contains(',');
    final hasDot = s.contains('.');
    if (hasComma && hasDot) {
      final lastComma = s.lastIndexOf(',');
      final lastDot = s.lastIndexOf('.');
      if (lastComma > lastDot) {
        return double.tryParse(s.replaceAll('.', '').replaceAll(',', '.'));
      }
      return double.tryParse(s.replaceAll(',', ''));
    }
    if (hasComma) {
      final parts = s.split(',');
      if (parts.length > 2) {
        final validThousands = parts.skip(1).every((p) => p.length == 3);
        return validThousands ? double.tryParse(parts.join()) : null;
      }
      if (parts[1].length == 3 &&
          parts[0].length <= 3 &&
          parts[0] != '0') {
        return double.tryParse(parts.join());
      }
      return double.tryParse(s.replaceAll(',', '.'));
    }
    if (hasDot) {
      final parts = s.split('.');
      if (parts.length > 2) {
        final validThousands = parts.skip(1).every((p) => p.length == 3);
        return validThousands ? double.tryParse(parts.join()) : null;
      }
    }
    return double.tryParse(s);
  }

  static String formatCurrencyAmount(double amount, String code) {
    final norm = normalizeCode(code);
    if (norm == 'XTR') {
      return '${formatGroupedInt(amount.round())} Stars';
    }
    final absVal = amount.abs();
    int decimals;
    if (_cryptoCodes.contains(norm)) {
      if (absVal >= 1000) {
        decimals = 2;
      } else if (absVal >= 1) {
        decimals = 4;
      } else if (absVal >= 0.01) {
        decimals = 5;
      } else {
        decimals = 6;
      }
    } else {
      if (absVal >= 100) {
        decimals = 0;
      } else if (absVal >= 1) {
        decimals = 2;
      } else if (absVal >= 0.01) {
        decimals = 3;
      } else {
        decimals = 4;
      }
    }
    final formattedNum = _formatDouble(amount, maxDecimals: decimals);
    final prefixSym = _prefixDisplaySymbols[norm];
    if (prefixSym != null) {
      return '$prefixSym$formattedNum';
    }
    final suffixLabel = _suffixDisplayLabels[norm] ?? norm;
    return '$formattedNum $suffixLabel';
  }

  static String formatPlainNumber(double value) {
    if ((value - value.roundToDouble()).abs() < 1e-9 &&
        value.abs() < 1e15) {
      return formatGroupedInt(value.round());
    }
    return _formatDouble(value, maxDecimals: 6);
  }

  static String _formatDouble(double value, {required int maxDecimals}) {
    if (!value.isFinite) {
      return '0';
    }
    final isNeg = value < 0;
    final absVal = value.abs();
    final factor = math.pow(10, maxDecimals).toDouble();
    final scaled = (absVal * factor).roundToDouble();
    final rounded = scaled.isFinite ? (scaled / factor) : absVal;
    if (!rounded.isFinite || rounded >= 9e18) {
      return value.toStringAsExponential(2);
    }
    final fixed = rounded.toStringAsFixed(maxDecimals);
    final dotIdx = fixed.indexOf('.');
    final intStr = dotIdx >= 0 ? fixed.substring(0, dotIdx) : fixed;
    final intPart = int.tryParse(intStr);
    if (intPart == null) {
      return value.toStringAsExponential(2);
    }
    final groupedInt =
        formatGroupedInt(isNeg && intPart > 0 ? -intPart : intPart);
    final prefix = (isNeg && intPart == 0 && rounded > 0) ? '-' : '';
    if (dotIdx < 0) {
      return '$prefix$groupedInt';
    }
    var frac = fixed.substring(dotIdx + 1);
    while (frac.endsWith('0')) {
      frac = frac.substring(0, frac.length - 1);
    }
    if (frac.isEmpty) {
      return '$prefix$groupedInt';
    }
    return '$prefix$groupedInt.$frac';
  }

  static bool _isBlank(String c) => c == ' ' || c == '\t' || c == '\u00A0';

  static bool _isDigit(String c) {
    final code = c.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }

  static bool _isLetter(String c) {
    final code = c.codeUnitAt(0);
    return (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        (code >= 0x0400 && code <= 0x04FF) ||
        c == 'ł' ||
        c == 'č';
  }

  static bool _isWordChar(String c) => _isDigit(c) || _isLetter(c) || c == '_';

  static bool _isExpressionChar(String c) {
    return _isWordChar(c) ||
        c == '.' ||
        c == ',' ||
        _isBlank(c) ||
        c == '(' ||
        c == ')' ||
        c == '+' ||
        c == '-' ||
        c == '−' ||
        c == '*' ||
        c == '×' ||
        c == '·' ||
        c == '/' ||
        c == '÷' ||
        c == '^' ||
        c == '%' ||
        c == '\uFE0F' ||
        _symbolToCode.containsKey(c);
  }
}

enum _TokKind { number, op, lparen, rparen, currency, conversion }

class _ExprToken {
  const _ExprToken(this.kind, {this.number = 0.0, this.text = ''});

  final _TokKind kind;
  final double number;
  final String text;
}

class _ExprValue {
  const _ExprValue(
    this.value, {
    this.unit,
    this.isPercent = false,
    this.hasOperation = false,
    this.explicitTarget,
  });

  final double value;
  final String? unit;
  final bool isPercent;
  final bool hasOperation;
  final String? explicitTarget;
}

class _ExprParser {
  _ExprParser(this.tokens, this.service);

  final List<_ExprToken> tokens;
  final CurrencyConverterService service;
  int pos = 0;

  _ExprToken? get _peek => pos < tokens.length ? tokens[pos] : null;

  _ExprValue? parse() {
    final left = _parseAddSub();
    if (left == null) {
      return null;
    }
    String? explicitTarget;
    if (_peek?.kind == _TokKind.conversion) {
      pos++;
      final targetTok = _peek;
      if (targetTok == null || targetTok.kind != _TokKind.currency) {
        return null;
      }
      pos++;
      explicitTarget = targetTok.text;
    }
    if (pos != tokens.length) {
      return null;
    }
    return _ExprValue(
      left.value,
      unit: left.unit,
      hasOperation: left.hasOperation || explicitTarget != null,
      explicitTarget: explicitTarget,
    );
  }

  _ExprValue? _parseAddSub() {
    final initial = _parseMulDiv();
    if (initial == null) {
      return null;
    }
    var acc = initial;
    while (_peek?.kind == _TokKind.op &&
        (_peek!.text == '+' || _peek!.text == '-')) {
      final op = _peek!.text;
      pos++;
      final rhs = _parseMulDiv();
      if (rhs == null) {
        return null;
      }
      final next = _combineAddSub(acc, rhs, isAdd: op == '+');
      if (next == null) {
        return null;
      }
      acc = next;
    }
    return acc;
  }

  _ExprValue? _combineAddSub(
    _ExprValue lhs,
    _ExprValue rhs, {
    required bool isAdd,
  }) {
    if (rhs.isPercent && rhs.unit == null) {
      final delta = lhs.value * (rhs.value / 100.0);
      return _ExprValue(
        isAdd ? lhs.value + delta : lhs.value - delta,
        unit: lhs.unit,
        hasOperation: true,
      );
    }
    if (lhs.unit != null && rhs.unit != null) {
      final rhsVal = lhs.unit == rhs.unit
          ? rhs.value
          : service.convert(rhs.value, rhs.unit!, lhs.unit!);
      if (rhsVal == null) {
        return null;
      }
      return _ExprValue(
        isAdd ? lhs.value + rhsVal : lhs.value - rhsVal,
        unit: lhs.unit,
        hasOperation: true,
      );
    }
    final unit = lhs.unit ?? rhs.unit;
    return _ExprValue(
      isAdd ? lhs.value + rhs.value : lhs.value - rhs.value,
      unit: unit,
      hasOperation: true,
    );
  }

  _ExprValue? _parseMulDiv() {
    final initial = _parsePower();
    if (initial == null) {
      return null;
    }
    var acc = initial;
    while (_peek?.kind == _TokKind.op &&
        (_peek!.text == '*' || _peek!.text == '/')) {
      final op = _peek!.text;
      pos++;
      final rhs = _parsePower();
      if (rhs == null) {
        return null;
      }
      final rhsVal = rhs.isPercent ? rhs.value / 100.0 : rhs.value;
      if (op == '*') {
        if (acc.unit != null && rhs.unit != null) {
          return null;
        }
        acc = _ExprValue(
          acc.value * rhsVal,
          unit: acc.unit ?? rhs.unit,
          hasOperation: true,
        );
      } else {
        if (rhsVal == 0 || (rhs.unit != null && acc.unit == null)) {
          return null;
        }
        if (acc.unit != null && rhs.unit != null) {
          final converted = acc.unit == rhs.unit
              ? rhsVal
              : service.convert(rhsVal, rhs.unit!, acc.unit!);
          if (converted == null || converted == 0) {
            return null;
          }
          acc = _ExprValue(
            acc.value / converted,
            unit: null,
            hasOperation: true,
          );
        } else {
          acc = _ExprValue(
            acc.value / rhsVal,
            unit: acc.unit,
            hasOperation: true,
          );
        }
      }
    }
    return acc;
  }

  _ExprValue? _parsePower() {
    final base = _parseUnary();
    if (base == null) {
      return null;
    }
    if (_peek?.kind == _TokKind.op && _peek!.text == '^') {
      pos++;
      final exp = _parsePower();
      if (exp == null || base.unit != null || exp.unit != null) {
        return null;
      }
      final powVal = math.pow(base.value, exp.value).toDouble();
      if (!powVal.isFinite) {
        return null;
      }
      return _ExprValue(powVal, hasOperation: true);
    }
    return base;
  }

  _ExprValue? _parseUnary() {
    if (_peek?.kind == _TokKind.op &&
        (_peek!.text == '+' || _peek!.text == '-')) {
      final op = _peek!.text;
      pos++;
      final inner = _parseUnary();
      if (inner == null) {
        return null;
      }
      return _ExprValue(
        op == '-' ? -inner.value : inner.value,
        unit: inner.unit,
        isPercent: inner.isPercent,
        hasOperation: true,
      );
    }
    return _parsePrimary();
  }

  _ExprValue? _parsePrimary() {
    String? prefixUnit;
    if (_peek?.kind == _TokKind.currency) {
      prefixUnit = _peek!.text;
      pos++;
    }

    _ExprValue? core;
    final tok = _peek;
    if (tok == null) {
      return null;
    }
    if (tok.kind == _TokKind.number) {
      pos++;
      core = _ExprValue(tok.number, unit: prefixUnit);
    } else if (tok.kind == _TokKind.lparen) {
      pos++;
      final inner = _parseAddSub();
      if (inner == null || _peek?.kind != _TokKind.rparen) {
        return null;
      }
      pos++;
      if (prefixUnit != null && inner.unit != null && prefixUnit != inner.unit) {
        return null;
      }
      core = _ExprValue(
        inner.value,
        unit: prefixUnit ?? inner.unit,
        hasOperation: inner.hasOperation,
      );
    } else {
      return null;
    }

    if (_peek?.kind == _TokKind.op && _peek!.text == '%') {
      if (core.unit != null) {
        return null;
      }
      pos++;
      core = _ExprValue(
        core.value,
        isPercent: true,
        hasOperation: true,
      );
    }

    if (_peek?.kind == _TokKind.currency) {
      final suffixUnit = _peek!.text;
      if (core.unit != null && core.unit != suffixUnit) {
        return null;
      }
      pos++;
      core = _ExprValue(
        core.value,
        unit: suffixUnit,
        hasOperation: core.hasOperation,
      );
    }

    return core;
  }
}
