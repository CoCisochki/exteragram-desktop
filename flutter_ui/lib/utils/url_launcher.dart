import 'dart:io';

Future<bool> openExternalUrl(String rawUrl) async {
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
