part of '../native_bridge.dart';

mixin _NativeBridgeSettings on _NativeBridgeBase {
  void setAyuSettings(Map<String, dynamic> payload) {
    final fn = _setAyuSettings;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = jsonEncode(payload).toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void getEditHistory(int peerId, int msgId) {
    if (_connected) {
      _getEditHistory?.call(peerId, msgId);
    }
  }

  void getAyuStats() {
    if (_connected) {
      _getAyuStats?.call();
    }
  }

  void clearAyuMediaCache() {
    if (_connected) {
      _clearAyuMediaCache?.call();
    }
  }

  void updateProfile(Map<String, dynamic> json) =>
      _callJsonFn(_updateProfile, json);

  void loadPrivacy() => _loadPrivacy?.call();
  void terminateSession(String hashStr) =>
      _callStringFn(_terminateSession, hashStr);
  void setPeerBlocked(int peerId, bool blocked) {
    if (_connected && peerId != 0) _setPeerBlocked?.call(peerId, blocked ? 1 : 0);
  }

  void setGlobalTtl(int historyTtlSec, int accountTtlDays) {
    if (_connected) _setGlobalTtl?.call(historyTtlSec, accountTtlDays);
  }

  void loadProxies() => _loadProxies?.call();
  void saveProxy(Map<String, dynamic> json) => _callJsonFn(_saveProxy, json);
  void deleteProxy(int index) {
    if (_connected && index >= 0) _deleteProxy?.call(index);
  }

  void loadAccounts() => _loadAccounts?.call();
  void switchAccount(int index) {
    if (_connected) _switchAccount?.call(index);
  }

  void loadStorage() => _loadStorage?.call();
  void clearStorage() => _clearStorage?.call();
  void loadLanguages() => _loadLanguages?.call();
  void setLanguage(String langId) => _callStringFn(_setLanguage, langId);

  void logout() {
    if (_connected) {
      _logout?.call();
    }
  }

  void uploadProfilePhoto(String path) =>
      _callStringFn(_uploadProfilePhoto, path);

  void clearProfilePhoto() {
    if (_connected) {
      _clearProfilePhoto?.call();
    }
  }

  void loadNotifications() {
    if (_connected) {
      _loadNotifications?.call();
    }
  }

  void setNotificationSetting(Map<String, dynamic> json) =>
      _callJsonFn(_setNotificationSetting, json);

  void loadExperimental() {
    if (_connected) {
      _loadExperimental?.call();
    }
  }

  void setExperimental(String id, bool value) {
    final fn = _setExperimental;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = id.toNativeUtf8();
    try {
      fn(ptr, value ? 1 : 0);
    } finally {
      calloc.free(ptr);
    }
  }

  void resetExperimental() {
    final fn = _setExperimental;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = '__reset__'.toNativeUtf8();
    try {
      fn(ptr, 0);
    } finally {
      calloc.free(ptr);
    }
  }

  void loadPrivacyRules() => _loadPrivacyRules?.call();
  void setPrivacyRule(Map<String, dynamic> json) =>
      _callJsonFn(_setPrivacyRule, json);

  void loadCloudPassword() => _loadCloudPassword?.call();
  void setCloudPassword(Map<String, dynamic> json) =>
      _callJsonFn(_setCloudPassword, json);
  void confirmCloudEmail(String code) => _callStringFn(_confirmCloudEmail, code);
  void resendCloudEmail() => _resendCloudEmail?.call();
  void resetCloudPassword({bool cancel = false}) {
    if (_connected) {
      _resetCloudPassword?.call(cancel ? 1 : 0);
    }
  }

  void loadPasscodeState() => _loadPasscodeState?.call();
  void setLocalPasscode(String oldCode, String newCode) {
    final fn = _setLocalPasscode;
    if (!_connected || fn == null) {
      return;
    }
    final oldPtr = oldCode.toNativeUtf8();
    final newPtr = newCode.toNativeUtf8();
    try {
      fn(oldPtr, newPtr);
    } finally {
      calloc.free(oldPtr);
      calloc.free(newPtr);
    }
  }

  void lockPasscode() => _lockPasscode?.call();
  void unlockPasscode(String code) => _callStringFn(_unlockPasscode, code);

  void authStartQr() => _authStartQr?.call();
  void authSendPhone(String phone) => _callStringFn(_authSendPhone, phone);
  void authSendCode(String code) => _callStringFn(_authSendCode, code);
  void authResendCode() => _authResendCode?.call();
  void authSendPassword(String password) =>
      _callStringFn(_authSendPassword, password);
  void authCancel() => _authCancel?.call();

  void storageAction(String jsonPayload) =>
      _callStringFn(_storageAction, jsonPayload);

  void proxyAction(String jsonPayload) =>
      _callStringFn(_proxyAction, jsonPayload);

  void setAutoLock(int seconds) {
    if (_connected) {
      _setAutoLock?.call(seconds);
    }
  }

  void cloudPasswordExtra(String jsonPayload) =>
      _callStringFn(_cloudPasswordExtra, jsonPayload);

  void loadWebsites() {
    if (_connected) {
      _loadWebsites?.call();
    }
  }

  void terminateWebsite(int hash, {bool blockBot = false}) {
    if (_connected && hash != 0) {
      _terminateWebsite?.call(hash, blockBot ? 1 : 0);
    }
  }

  void sensitiveContentAction(int action, {bool enabled = false}) {
    if (_connected) {
      _sensitiveContentAction?.call(action, enabled ? 1 : 0);
    }
  }

  void globalPrivacyAction(String jsonPayload) =>
      _callStringFn(_globalPrivacyAction, jsonPayload);

  void passkeysAction(String jsonPayload) =>
      _callStringFn(_passkeysAction, jsonPayload);

  void businessAction(String jsonPayload) =>
      _callStringFn(_businessAction, jsonPayload);

  void spellcheckAction(String jsonPayload) =>
      _callStringFn(_spellcheckAction, jsonPayload);

  void hotkeysAction(String jsonPayload) =>
      _callStringFn(_hotkeysAction, jsonPayload);

  void ayuDbAction(String jsonPayload) =>
      _callStringFn(_ayuDbAction, jsonPayload);

  void accountProfileAction(Map<String, dynamic> payload) =>
      _callJsonFn(_accountProfileAction, payload);

  void peerNotifyAction(Map<String, dynamic> payload) =>
      _callJsonFn(_peerNotifyAction, payload);

  void ringtonesAction(Map<String, dynamic> payload) =>
      _callJsonFn(_ringtonesAction, payload);

  void sessionSettingsAction(Map<String, dynamic> payload) =>
      _callJsonFn(_sessionSettingsAction, payload);
}
