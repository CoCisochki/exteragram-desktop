import 'dart:math' as math;

import 'currency_converter_service.dart';

enum InlineCalcKind { math, unit, currency, timezone }

class InlineCalcResult {
  const InlineCalcResult({
    required this.kind, required this.expression, required this.value,
    required this.label, required this.insertText, required this.icon,
  });
  final InlineCalcKind kind;
  final String expression, value, label, insertText, icon;
}

class InlineResultsService {
  const InlineResultsService._();

  static final _dateLike = RegExp(r'^(?:\d{4}-\d{1,2}-\d{1,2}|\d{1,2}[/.]\d{1,2}[/.]\d{2,4})$');
  static final _phoneLike = RegExp(r'^\+?\d{1,3}(?:-\d{2,4}){2,}$');
  static final _tzQuery = RegExp(
    r'^(\d{1,2}):(\d{2})\s+([a-zA-Z]{3})\s+(?:to|in|->|=>)\s+([a-zA-Z]{3})$',
    caseSensitive: false,
  );
  static final _convQuery = RegExp(
    r'^([+-]?\d+(?:[.,]\d+)?)\s*([a-zA-Z°]{1,12}|[$€£₽₴₸₿])\s+(?:to|in|->|=>)\s+([a-zA-Z°]{1,12})$',
    caseSensitive: false,
  );
  static final _symCurrQuery = RegExp(
    r'^([$€£₽₴₸₿])\s*(\d+(?:[.,]\d+)?)\s+(?:to|in|->|=>)\s+([a-zA-Z]{3,4})$',
    caseSensitive: false,
  );
  static const _currSyms = {
    '\$': 'USD', '€': 'EUR', '£': 'GBP', '₽': 'RUB', '₴': 'UAH', '₸': 'KZT', '₿': 'BTC',
  };
  static const _tzOffsets = {
    'utc': 0, 'gmt': 0, 'msk': 180, 'est': -300,
    'edt': -240, 'pst': -480, 'cet': 60, 'ist': 330, 'jst': 540,
  };
  static const Map<String, (String, double, String)> _units = {
    'm': ('len', 1.0, 'm'), 'meter': ('len', 1.0, 'm'), 'meters': ('len', 1.0, 'm'),
    'km': ('len', 1000.0, 'km'), 'kilometer': ('len', 1000.0, 'km'), 'kilometers': ('len', 1000.0, 'km'),
    'cm': ('len', 0.01, 'cm'), 'centimeter': ('len', 0.01, 'cm'), 'centimeters': ('len', 0.01, 'cm'),
    'mi': ('len', 1609.344, 'mi'), 'mile': ('len', 1609.344, 'mi'), 'miles': ('len', 1609.344, 'mi'),
    'ft': ('len', 0.3048, 'ft'), 'foot': ('len', 0.3048, 'ft'), 'feet': ('len', 0.3048, 'ft'),
    'in': ('len', 0.0254, 'in'), 'inch': ('len', 0.0254, 'in'), 'inches': ('len', 0.0254, 'in'),
    'kg': ('mass', 1.0, 'kg'), 'g': ('mass', 0.001, 'g'),
    'lb': ('mass', 0.45359237, 'lb'), 'lbs': ('mass', 0.45359237, 'lb'), 'oz': ('mass', 0.028349523125, 'oz'),
    'b': ('data', 1.0, 'B'), 'kb': ('data', 1024.0, 'KB'), 'mb': ('data', 1048576.0, 'MB'),
    'gb': ('data', 1073741824.0, 'GB'), 'tb': ('data', 1099511627776.0, 'TB'),
    'l': ('vol', 1.0, 'L'), 'ml': ('vol', 0.001, 'ml'), 'gal': ('vol', 3.785411784, 'gal'),
  };
  static const _temps = {'c': '°C', '°c': '°C', 'f': '°F', '°f': '°F', 'k': 'K'};

  static List<InlineCalcResult> evaluate(String input, {bool includeCurrency = true}) {
    var expr = input.trim();
    if (expr.isEmpty || expr.length > 160 || expr.contains('\n') ||
        expr.startsWith('/') || expr.startsWith('@')) {
      return const [];
    }
    if (expr.endsWith('=')) {
      if (expr.length < 2 || '=!<>'.contains(expr[expr.length - 2])) return const [];
      expr = expr.substring(0, expr.length - 1).trimRight();
      if (expr.isEmpty) return const [];
    }
    final res = _evalTimezone(expr) ?? _evalUnit(expr) ??
        (includeCurrency ? _evalCurrency(expr) : null) ?? _evalMath(expr);
    return res == null ? const [] : [res];
  }

  static InlineCalcResult? _evalTimezone(String expr) {
    final m = _tzQuery.firstMatch(expr);
    if (m == null) return null;
    final h = int.tryParse(m.group(1)!), min = int.tryParse(m.group(2)!);
    final fk = m.group(3)!.toLowerCase(), tk = m.group(4)!.toLowerCase();
    final fo = _tzOffsets[fk], to = _tzOffsets[tk];
    if (h == null || min == null || fo == null || to == null || h > 23 || min > 59 || fk == tk) {
      return null;
    }
    final total = h * 60 + min - fo + to;
    final shift = (total / 1440).floor();
    final wrap = total - shift * 1440;
    final hh = (wrap ~/ 60).toString().padLeft(2, '0');
    final mm = (wrap % 60).toString().padLeft(2, '0');
    final tag = shift == 0 ? '' : ' (${shift > 0 ? '+$shift' : '$shift'}d)';
    final out = '$hh:$mm ${tk.toUpperCase()}$tag';
    return InlineCalcResult(kind: InlineCalcKind.timezone, expression: expr, value: out, label: out, insertText: out, icon: 'history');
  }

  static InlineCalcResult? _evalUnit(String expr) {
    final m = _convQuery.firstMatch(expr);
    if (m == null) return null;
    final amt = _parseNum(m.group(1)!);
    final fk = m.group(2)!.toLowerCase(), tk = m.group(3)!.toLowerCase();
    if (amt == null || !amt.isFinite) return null;
    final ft = _temps[fk], tt = _temps[tk];
    if (ft != null && tt != null) {
      if (ft == tt) return null;
      final c = switch (ft) { '°C' => amt, '°F' => (amt - 32) * 5 / 9, _ => amt - 273.15 };
      final v = switch (tt) { '°C' => c, '°F' => c * 9 / 5 + 32, _ => c + 273.15 };
      if (!v.isFinite) return null;
      final out = '${_fmt(v, v.abs() >= 1 ? 3 : 6)} $tt';
      return InlineCalcResult(kind: InlineCalcKind.unit, expression: expr, value: out, label: out, insertText: out, icon: 'speed');
    }
    final fu = _units[fk], tu = _units[tk];
    if (fu == null || tu == null || fu.$1 != tu.$1 || fu.$3 == tu.$3) return null;
    final v = amt * fu.$2 / tu.$2;
    if (!v.isFinite) return null;
    final out = '${_fmt(v, v.abs() >= 1 ? 3 : 6)} ${tu.$3}';
    return InlineCalcResult(kind: InlineCalcKind.unit, expression: expr, value: out, label: out, insertText: out, icon: 'speed');
  }

  static InlineCalcResult? _evalCurrency(String expr) {
    final sm = _symCurrQuery.firstMatch(expr);
    final m = sm == null ? _convQuery.firstMatch(expr) : null;
    final amt = sm != null ? _parseNum(sm.group(2)!) : (m != null ? _parseNum(m.group(1)!) : null);
    final rf = sm != null ? _currSyms[sm.group(1)!] : (m != null ? (_currSyms[m.group(2)!] ?? m.group(2)!) : null);
    final rt = sm != null ? sm.group(3)! : m?.group(3);
    if (amt == null || rf == null || rt == null) return null;
    final fromCode = CurrencyConverterService.normalizeCode(rf);
    final toCode = CurrencyConverterService.normalizeCode(rt);
    final svc = CurrencyConverterService.instance;
    if (fromCode == toCode || !svc.supports(fromCode) || !svc.supports(toCode)) return null;
    final v = svc.convert(amt, fromCode, toCode);
    if (v == null || !v.isFinite) return null;
    final out = CurrencyConverterService.formatCurrencyAmount(v, toCode);
    return InlineCalcResult(kind: InlineCalcKind.currency, expression: expr, value: out, label: '≈ $out', insertText: out, icon: 'filter_money');
  }

  static InlineCalcResult? _evalMath(String expr) {
    if (_dateLike.hasMatch(expr) || _phoneLike.hasMatch(expr)) return null;
    final norm = expr.replaceAll('×', '*').replaceAll('÷', '/').replaceAll('−', '-').replaceAll('–', '-');
    final parser = _MathParser(norm);
    final v = parser.parse();
    if (v == null || !parser.hasBinaryOp || !v.isFinite) return null;
    final out = _fmt(v, 6);
    return InlineCalcResult(kind: InlineCalcKind.math, expression: expr, value: out, label: '= $out', insertText: out, icon: 'emoji_symbols');
  }

  static double? _parseNum(String s) => double.tryParse(s.replaceAll(',', '.'));

  static String _fmt(double v, int maxDecimals) {
    if ((v - v.roundToDouble()).abs() < 1e-9 && v.abs() < 1e15) {
      final r = v.round();
      return r == 0 ? '0' : '$r';
    }
    var out = v.toStringAsFixed(maxDecimals);
    if (out.contains('.')) out = out.replaceFirst(RegExp(r'\.?0+$'), '');
    return out == '-0' ? '0' : out;
  }
}

class _MathParser {
  _MathParser(this._s);
  static const int _maxDepth = 32;
  final String _s;
  int _i = 0, _depth = 0;
  bool hasBinaryOp = false;

  double? parse() {
    final v = _expr();
    _skipWs();
    return (v == null || _i != _s.length || !v.isFinite) ? null : v;
  }

  void _skipWs() {
    while (_i < _s.length && (_s[_i] == ' ' || _s[_i] == '\t')) { _i++; }
  }

  String? _peek() { _skipWs(); return _i < _s.length ? _s[_i] : null; }

  double? _expr() {
    if (++_depth > _maxDepth) return null;
    final first = _term();
    if (first == null) return null;
    var acc = first;
    while (true) {
      final ch = _peek();
      if (ch != '+' && ch != '-') break;
      _i++;
      final rhs = _term();
      if (rhs == null) return null;
      hasBinaryOp = true;
      acc = ch == '+' ? acc + rhs : acc - rhs;
      if (!acc.isFinite) return null;
    }
    _depth--;
    return acc;
  }

  double? _term() {
    final first = _unary();
    if (first == null) return null;
    var acc = first;
    while (true) {
      final ch = _peek();
      if (ch != '*' && ch != '/' && ch != '%') break;
      _i++;
      final rhs = _unary();
      if (rhs == null) return null;
      hasBinaryOp = true;
      if (ch == '*') {
        acc *= rhs;
      } else {
        if (rhs == 0) return null;
        acc = ch == '/' ? acc / rhs : acc % rhs;
      }
      if (!acc.isFinite) return null;
    }
    return acc;
  }

  double? _unary() {
    final ch = _peek();
    if (ch == '+' || ch == '-') {
      _i++;
      final v = _unary();
      return v == null ? null : (ch == '-' ? -v : v);
    }
    return _power();
  }

  double? _power() {
    final base = _primary();
    if (base == null) return null;
    if (_peek() == '^') {
      _i++;
      final exp = _unary();
      if (exp == null || exp.abs() > 1000) return null;
      if ((base == 0 && exp < 0) || (base < 0 && exp != exp.roundToDouble())) return null;
      hasBinaryOp = true;
      final res = math.pow(base, exp).toDouble();
      return (!res.isFinite || res.abs() > 1e18) ? null : res;
    }
    return base;
  }

  double? _primary() {
    if (_peek() == '(') {
      _i++;
      final inner = _expr();
      if (inner == null || _peek() != ')') return null;
      _i++;
      return inner;
    }
    final start = _i;
    var hasDot = false;
    while (_i < _s.length) {
      final c = _s.codeUnitAt(_i);
      if (c >= 48 && c <= 57) { _i++; }
      else if (c == 46 && !hasDot) { hasDot = true; _i++; }
      else { break; }
    }
    final raw = _s.substring(start, _i);
    return (raw.isEmpty || raw == '.') ? null : double.tryParse(raw);
  }
}
