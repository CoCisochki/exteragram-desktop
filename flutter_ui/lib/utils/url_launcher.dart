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

Future<bool> launchOsExternalUrl(String rawUrl) async {
  var url = rawUrl.trim();
  if (url.isEmpty) {
    return false;
  }
  if (!url.contains('://') &&
      !url.startsWith('mailto:') &&
      !url.startsWith('tg:')) {
    url = 'https://$url';
  }
  try {
    if (Platform.isWindows) {
      await Process.start(
        'cmd',
        <String>['/c', 'start', '', url],
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isMacOS) {
      await Process.start(
        'open',
        <String>[url],
        mode: ProcessStartMode.detached,
      );
    } else {
      await Process.start(
        'xdg-open',
        <String>[url],
        mode: ProcessStartMode.detached,
      );
    }
    return true;
  } on Object {
    return false;
  }
}
