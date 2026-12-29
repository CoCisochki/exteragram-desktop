part of '../extera_prefs_pages.dart';

const EdgeInsets _kPagePadding = EdgeInsets.fromLTRB(0, 76, 0, 24);
const String _kSourceCodeUrl = 'https://github.com/exteraSquad/exteraGram';
const String _kCommunityUrl = 'https://t.me/exteraGram';
const String _kCrowdinUrl = 'https://crowdin.com/project/exteragram';

ExteraSettingsRow _switchRow({
  required ExteraPalette palette,
  required ExteraConfig config,
  required String? fontFamily,
  required String title,
  String? subtitle,
  required bool value,
  required ValueChanged<bool> onChanged,
}) {
  return ExteraSettingsRow(
    palette: palette,
    fontFamily: fontFamily,
    title: title,
    subtitle: subtitle,
    switchValue: value,
    md3Controls: config.md3Controls,
    transitionMode: config.transitionMode,
    onSwitchChanged: onChanged,
  );
}
