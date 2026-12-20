part of '../chat_store.dart';

extension ChatStoreSettings on ChatStore {
  void requestAyuStats() {
    bridge.getAyuStats();
  }

  void clearAyuMediaCache() {
    bridge.clearAyuMediaCache();
    showToast('Cleared deleted media cache');
  }

  void updateConfig(ExteraConfig Function(ExteraConfig current) updater) {
    final prev = _config;
    final next = updater(_config);
    if (next.themeMode != _config.themeMode &&
        ExteraPalette.of(next.themeMode).isDark) {
      _lastDarkTheme = next.themeMode;
    }
    _config = next;
    if (prev.sectionsSeparatedHeaders != next.sectionsSeparatedHeaders) {
      ExteraSectionHeader.separatedHeaders = next.sectionsSeparatedHeaders;
    }
    if (!listEquals(prev.ayuRegexFilters, next.ayuRegexFilters)) {
      _rebuildRegexCache();
    }
    if (prev.dialogsWidth != next.dialogsWidth) {
      dialogsWidthNotifier.value = next.dialogsWidth;
    }
    if (prev.ayuSaveDeletedMessages != next.ayuSaveDeletedMessages ||
        prev.ayuSaveDeletedMedia != next.ayuSaveDeletedMedia ||
        prev.ayuMediaCacheAuto != next.ayuMediaCacheAuto ||
        prev.ayuMediaCacheAutoGroups != next.ayuMediaCacheAutoGroups ||
        prev.ayuMediaQuotaMb != next.ayuMediaQuotaMb ||
        prev.ayuSaveEditHistory != next.ayuSaveEditHistory ||
        prev.ayuGhostEnabled != next.ayuGhostEnabled ||
        prev.ayuDontReadMessages != next.ayuDontReadMessages ||
        prev.ayuReadOnSendReply != next.ayuReadOnSendReply ||
        prev.ayuDontSendTyping != next.ayuDontSendTyping ||
        prev.ayuDontSendOnline != next.ayuDontSendOnline ||
        prev.ayuOfflineAfterSend != next.ayuOfflineAfterSend) {
      _syncAyuSettingsToBridge();
    }
    _scheduleConfigSave();
    _notifyShell();
  }

  void previewDialogsWidth(double width) {
    final clamped = width.clamp(72.0, 480.0);
    if ((dialogsWidthNotifier.value - clamped).abs() >= 0.5) {
      dialogsWidthNotifier.value = clamped;
    }
  }

  void setThemeMode(ExteraThemeMode mode) {
    updateConfig((c) => c.copyWith(themeMode: mode));
  }

  void toggleNightMode() {
    final isCurrentlyDark = palette.isDark;
    if (isCurrentlyDark) {
      if (ExteraPalette.of(_config.themeMode).isDark) {
        _lastDarkTheme = _config.themeMode;
      }
      setThemeMode(ExteraThemeMode.day);
    } else {
      setThemeMode(_lastDarkTheme);
    }
  }

  void resetConfig() {
    _config = ExteraConfig.defaults();
    dialogsWidthNotifier.value = _config.dialogsWidth;
    _rebuildRegexCache();
    _syncAyuSettingsToBridge();
    _saveTimer?.cancel();
    _config.saveSync();
    _notifyShell();
  }

  void openDrawer() {
    if (!_drawerOpen) {
      _drawerOpen = true;
      _notifyShell();
    }
  }

  void closeDrawer() {
    if (_drawerOpen) {
      _drawerOpen = false;
      _notifyShell();
    }
  }

  void toggleDrawer() {
    _drawerOpen = !_drawerOpen;
    _notifyShell();
  }

  void toggleInfoPanel() {
    _infoPanelOpen = !_infoPanelOpen;
    _notifyShell();
  }

  void showToast(String message) {
    _toastMessage = message;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 3), () {
      _toastMessage = null;
      _notifyShell();
    });
    _notifyShell();
  }

  void setCoreBool(String key, bool value) {
    bridge.setCoreSetting(key, value ? '1' : '0');
  }

  void setCoreInt(String key, int value) {
    bridge.setCoreSetting(key, '$value');
  }

  void setPowerSavingFlag(int bit, bool enabled) {
    final next = enabled
        ? (_coreSettings.powerSavingFlags & ~bit)
        : (_coreSettings.powerSavingFlags | bit);
    bridge.setCoreSetting('powerSavingFlags', '$next');
  }

  void updateProfile({
    required String firstName,
    required String lastName,
    required String bio,
    required String username,
  }) {
    bridge.updateProfile(<String, dynamic>{
      'firstName': firstName,
      'lastName': lastName,
      'bio': bio,
      'username': username,
    });
  }

  void loadPrivacy() => bridge.loadPrivacy();
  void terminateSession(String hashStr) => bridge.terminateSession(hashStr);
  void setPeerBlocked(int peerId, bool blocked) =>
      bridge.setPeerBlocked(peerId, blocked);
  void setGlobalTtl(int historyTtlSec, {int accountTtlDays = -1}) =>
      bridge.setGlobalTtl(historyTtlSec, accountTtlDays);

  void loadProxies() => bridge.loadProxies();

  void setProxyMode(String mode, {int selectedIdx = -1}) {
    bridge.saveProxy(<String, dynamic>{
      'modeOnly': true,
      'mode': mode,
      'selectedIdx': selectedIdx,
    });
  }

  void addProxy({
    required String type,
    required String host,
    required int port,
    String user = '',
    String password = '',
    bool enableNow = true,
  }) {
    bridge.saveProxy(<String, dynamic>{
      'type': type,
      'host': host,
      'port': port,
      'user': user,
      'password': password,
      'enableNow': enableNow,
    });
  }

  void deleteProxy(int index) => bridge.deleteProxy(index);

  void loadAccounts() => bridge.loadAccounts();
  void switchAccount(int index) => bridge.switchAccount(index);

  void loadStorage() => bridge.loadStorage();
  void clearStorage() => bridge.clearStorage();
  void loadLanguages() => bridge.loadLanguages();
  void setLanguage(String langId) => bridge.setLanguage(langId);

  void logout() => bridge.logout();
  void uploadProfilePhoto(String path) => bridge.uploadProfilePhoto(path);
  void clearProfilePhoto() => bridge.clearProfilePhoto();

  void loadNotifications() => bridge.loadNotifications();
  void setDefaultNotifyEnabled(String scope, bool enabled) {
    bridge.setNotificationSetting(<String, dynamic>{
      'action': 'default_mute',
      'scope': scope,
      'enabled': enabled,
    });
  }

  void clearNotifyExceptions(String scope) {
    bridge.setNotificationSetting(<String, dynamic>{
      'action': 'clear_exceptions',
      'scope': scope,
    });
  }

  void resetAllNotifications() {
    bridge.setNotificationSetting(<String, dynamic>{
      'action': 'reset_all',
    });
  }

  void loadExperimental() => bridge.loadExperimental();
  void setExperimentalOption(String id, bool value) =>
      bridge.setExperimental(id, value);
  void resetExperimentalOptions() => bridge.resetExperimental();

  void loadPrivacyRules() => bridge.loadPrivacyRules();
  void setPrivacyRule(PrivacyRuleState rule) {
    final next = Map<String, PrivacyRuleState>.from(_privacyRules);
    next[rule.key] = rule;
    _privacyRules = Map<String, PrivacyRuleState>.unmodifiable(next);
    _notify();
    bridge.setPrivacyRule(<String, dynamic>{
      'key': rule.key,
      'option': rule.option,
      'alwaysPeerIds':
          rule.alwaysPeerIds.map((e) => '$e').toList(growable: false),
      'neverPeerIds':
          rule.neverPeerIds.map((e) => '$e').toList(growable: false),
      'alwaysPremiums': rule.alwaysPremiums,
      'alwaysMiniapps': rule.alwaysMiniapps,
      'neverMiniapps': rule.neverMiniapps,
    });
  }

  void loadCloudPassword() => bridge.loadCloudPassword();
  void setCloudPassword({
    required String oldPassword,
    required String newPassword,
    String hint = '',
    String recoveryEmail = '',
    bool hasRecoveryEmail = false,
  }) {
    bridge.setCloudPassword(<String, dynamic>{
      'oldPassword': oldPassword,
      'newPassword': newPassword,
      'hint': hint,
      'recoveryEmail': recoveryEmail,
      'hasRecoveryEmail': hasRecoveryEmail,
    });
  }

  void confirmCloudEmail(String code) => bridge.confirmCloudEmail(code);
  void resendCloudEmail() => bridge.resendCloudEmail();
  void resetCloudPassword({bool cancel = false}) =>
      bridge.resetCloudPassword(cancel: cancel);

  void loadPasscodeState() => bridge.loadPasscodeState();
  void setLocalPasscode(String oldCode, String newCode) =>
      bridge.setLocalPasscode(oldCode, newCode);
  void lockPasscode() => bridge.lockPasscode();
  void unlockPasscode(String code) => bridge.unlockPasscode(code);

  void authStartQr() {
    bridge.authStartQr();
  }

  void authSwitchToPhone() {
    _nativeAuth = NativeAuthState(
      step: 'phone',
      phone: _nativeAuth.phone,
    );
    _notifyShell();
  }

  void authSendPhone(String phone) => bridge.authSendPhone(phone);
  void authSendCode(String code) => bridge.authSendCode(code);
  void authResendCode() => bridge.authResendCode();
  void authSendPassword(String password) => bridge.authSendPassword(password);
  void authCancel() {
    bridge.authCancel();
    _addingAccount = false;
    _nativeAuth = const NativeAuthState.initial();
    _notifyShell();
  }

  void beginAddAccountFlow() {
    _addingAccount = true;
    _drawerOpen = false;
    _nativeAuth = const NativeAuthState.initial();
    _notifyShell();
  }

  void loadStickerManager() => bridge.loadStickerManager();
  void installStickerSet({
    String shortName = '',
    String id = '0',
    String accessHash = '0',
    bool isEmoji = false,
  }) {
    bridge.stickerSetAction(<String, dynamic>{
      'action': 'install',
      'shortName': shortName,
      'id': id,
      'accessHash': accessHash,
      'isEmoji': isEmoji,
    });
  }

  void archiveStickerSet(String id, String accessHash, {bool isEmoji = false}) {
    bridge.stickerSetAction(<String, dynamic>{
      'action': 'archive',
      'id': id,
      'accessHash': accessHash,
      'isEmoji': isEmoji,
    });
  }

  void uninstallStickerSet(
    String id,
    String accessHash, {
    bool isEmoji = false,
  }) {
    bridge.stickerSetAction(<String, dynamic>{
      'action': 'uninstall',
      'id': id,
      'accessHash': accessHash,
      'isEmoji': isEmoji,
    });
  }

  void reorderStickerSets(List<String> ids, {bool isEmoji = false}) {
    bridge.stickerSetAction(<String, dynamic>{
      'action': 'reorder',
      'order': ids,
      'isEmoji': isEmoji,
    });
  }
}
