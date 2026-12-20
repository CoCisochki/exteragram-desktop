import 'package:flutter/material.dart';

import '../state/chat_store.dart';
import 'settings/settings_routes.dart';
import 'settings/settings_shell.dart';

Future<void> showExteraSettingsModal(
  BuildContext context,
  ChatStore store, {
  String? initialPage,
  String? initialPrivacyRuleKey,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => ExteraSettingsShell(
      store: store,
      initialPage: initialPrivacyRuleKey != null
          ? SettingsPageId.privacyRuleEditor
          : resolveSettingsPageId(initialPage),
      initialPrivacyRuleKey: initialPrivacyRuleKey,
    ),
  );
}
