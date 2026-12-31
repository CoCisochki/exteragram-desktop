import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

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

typedef _ShellExecuteWNative = IntPtr Function(
  Pointer<Void> hwnd,
  Pointer<Utf16> lpOperation,
  Pointer<Utf16> lpFile,
  Pointer<Utf16> lpParameters,
  Pointer<Utf16> lpDirectory,
  Int32 nShowCmd,
);
typedef _ShellExecuteWDart = int Function(
  Pointer<Void> hwnd,
  Pointer<Utf16> lpOperation,
  Pointer<Utf16> lpFile,
  Pointer<Utf16> lpParameters,
  Pointer<Utf16> lpDirectory,
  int nShowCmd,
);

const int _kSwShowNormal = 1;
_ShellExecuteWDart? _shellExecuteW;

bool _shellExecuteOpenUrl(String url) {
  final fn = _shellExecuteW ??= DynamicLibrary.open('shell32.dll')
      .lookupFunction<_ShellExecuteWNative, _ShellExecuteWDart>(
    'ShellExecuteW',
  );
  Pointer<Utf16> opPtr = nullptr;
  Pointer<Utf16> urlPtr = nullptr;
  try {
    opPtr = 'open'.toNativeUtf16();
    urlPtr = url.toNativeUtf16();
    final res = fn(
      nullptr,
      opPtr,
      urlPtr,
      nullptr,
      nullptr,
      _kSwShowNormal,
    );
    return res > 32;
  } finally {
    if (opPtr != nullptr) {
      calloc.free(opPtr);
    }
    if (urlPtr != nullptr) {
      calloc.free(urlPtr);
    }
  }
}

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
      return _shellExecuteOpenUrl(safeUrl);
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
