import 'dart:async';
import 'dart:io';

typedef TelegramUrlInterceptor = Future<bool> Function(String rawUrl);

TelegramUrlInterceptor? telegramUrlInterceptor;

Future<bool> openExternalUrl(String rawUrl) async {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) {
    return false;
  }
  final interceptor = telegramUrlInterceptor;
  if (interceptor != null) {
    try {
      final handled = await interceptor(trimmed);
      if (handled) {
        return true;
      }
    } catch (_) {
      // Fall through to OS launcher if interceptor fails.
    }
  }
  return launchOsExternalUrl(trimmed);
}

const Set<String> _kAllowedExternalSchemes = <String>{
  'http',
  'https',
  'mailto',
  'tg',
};
final RegExp _kControlCharsRe = RegExp(r'[\x00-\x1F\x7F]');
final RegExp _kSchemePrefixRe = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');

Future<bool> launchOsExternalUrl(String rawUrl) async {
  var url = rawUrl.trim();
  if (url.isEmpty ||
      url.startsWith('-') ||
      _kControlCharsRe.hasMatch(url) ||
      url.contains('"') ||
      url.contains('`') ||
      url.contains(r'\')) {
    return false;
  }
  if (!_kSchemePrefixRe.hasMatch(url)) {
    url = 'https://$url';
  }
  final uri = Uri.tryParse(url);
  if (uri == null || !_kAllowedExternalSchemes.contains(uri.scheme)) {
    return false;
  }
  if ((uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isEmpty) {
    return false;
  }
  if (uri.scheme == 'mailto' && uri.path.isEmpty) {
    return false;
  }
  if (uri.scheme == 'tg' &&
      uri.host.isEmpty &&
      uri.path.isEmpty &&
      uri.query.isEmpty) {
    return false;
  }
  final safeUrl = uri.toString();
  if (safeUrl.isEmpty ||
      safeUrl.startsWith('-') ||
      _kControlCharsRe.hasMatch(safeUrl)) {
    return false;
  }
  try {
    if (Platform.isWindows) {
      await Process.start(
        'explorer.exe',
        <String>[safeUrl],
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isMacOS) {
      await Process.start(
        'open',
        <String>[safeUrl],
        mode: ProcessStartMode.detached,
      );
    } else {
      await Process.start(
        'xdg-open',
        <String>[safeUrl],
        mode: ProcessStartMode.detached,
      );
    }
    return true;
  } on Object {
    return false;
  }
}
