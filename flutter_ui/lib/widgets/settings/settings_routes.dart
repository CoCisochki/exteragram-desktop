import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../extera_m3_controls.dart';
import '../glass_surface.dart';
import '../solar_icon.dart';

enum SettingsPageId {
  root,
  myAccount,
  notifications,
  privacy,
  privacyRuleEditor,
  twoStepVerification,
  passcodeLock,
  sessions,
  blockedUsers,
  autoDeleteTtl,
  chat,
  stickersManager,
  manageFolders,
  advanced,
  speakersAndCamera,
  proxy,
  localStorage,
  battery,
  experimental,
  language,
  exteraMenu,
  exteraGeneral,
  exteraAppearance,
  exteraChats,
  exteraOther,
  ayuPreferences,
  premium,
  stars,
  websites,
  passkeys,
  business,
  hotkeys,
  spellcheckDictionaries,
  themeEditor,
  localHiddenChats,
}

SettingsPageId resolveSettingsPageId(String? initialPage) {
  switch (initialPage?.trim().toLowerCase()) {
    case 'ayu':
    case 'ayugram':
    case 'ghost':
      return SettingsPageId.ayuPreferences;
    case 'extera':
    case 'exteragram':
      return SettingsPageId.exteraMenu;
    case 'general':
      return SettingsPageId.exteraGeneral;
    case 'appearance':
      return SettingsPageId.exteraAppearance;
    case 'chats':
      return SettingsPageId.exteraChats;
    case 'other':
      return SettingsPageId.exteraOther;
    case 'information':
    case 'account':
      return SettingsPageId.myAccount;
    case 'notifications':
      return SettingsPageId.notifications;
    case 'privacy':
      return SettingsPageId.privacy;
    case '2fa':
    case 'two_step':
    case 'cloud_password':
      return SettingsPageId.twoStepVerification;
    case 'passcode':
      return SettingsPageId.passcodeLock;
    case 'stickers':
    case 'emoji':
      return SettingsPageId.stickersManager;
    case 'sessions':
    case 'devices':
      return SettingsPageId.sessions;
    case 'blocked':
      return SettingsPageId.blockedUsers;
    case 'ttl':
      return SettingsPageId.autoDeleteTtl;
    case 'chat':
      return SettingsPageId.chat;
    case 'folders':
      return SettingsPageId.manageFolders;
    case 'advanced':
      return SettingsPageId.advanced;
    case 'calls':
    case 'speakers_camera':
    case 'devices_av':
      return SettingsPageId.speakersAndCamera;
    case 'proxy':
      return SettingsPageId.proxy;
    case 'local_storage':
    case 'storage':
      return SettingsPageId.localStorage;
    case 'battery':
      return SettingsPageId.battery;
    case 'experimental':
      return SettingsPageId.experimental;
    case 'language':
      return SettingsPageId.language;
    case 'premium':
      return SettingsPageId.premium;
    case 'stars':
    case 'credits':
      return SettingsPageId.stars;
    case 'websites':
    case 'connected_websites':
      return SettingsPageId.websites;
    case 'passkeys':
      return SettingsPageId.passkeys;
    case 'business':
    case 'telegram_business':
      return SettingsPageId.business;
    case 'hotkeys':
    case 'shortcuts':
      return SettingsPageId.hotkeys;
    case 'spellcheck':
    case 'spellcheck_dictionaries':
    case 'dictionaries':
      return SettingsPageId.spellcheckDictionaries;
    case 'theme_editor':
    case 'attheme':
      return SettingsPageId.themeEditor;
    case 'local_hidden_chats':
    case 'hidden_chats':
      return SettingsPageId.localHiddenChats;
    default:
      return SettingsPageId.root;
  }
}

String settingsPageTitle(SettingsPageId id) {
  switch (id) {
    case SettingsPageId.root:
      return 'Settings';
    case SettingsPageId.myAccount:
      return 'Account';
    case SettingsPageId.notifications:
      return 'Notifications and Sounds';
    case SettingsPageId.privacy:
      return 'Privacy and Security';
    case SettingsPageId.privacyRuleEditor:
      return 'Privacy Rule';
    case SettingsPageId.twoStepVerification:
      return 'Two-Step Verification';
    case SettingsPageId.passcodeLock:
      return 'Passcode Lock';
    case SettingsPageId.sessions:
      return 'Devices';
    case SettingsPageId.blockedUsers:
      return 'Blocked Users';
    case SettingsPageId.autoDeleteTtl:
      return 'Auto-Delete Messages';
    case SettingsPageId.chat:
      return 'Chat Settings';
    case SettingsPageId.stickersManager:
      return 'Stickers and Emoji';
    case SettingsPageId.manageFolders:
      return 'Chat Folders';
    case SettingsPageId.advanced:
      return 'Advanced';
    case SettingsPageId.speakersAndCamera:
      return 'Speakers and Camera';
    case SettingsPageId.proxy:
      return 'Connection Type';
    case SettingsPageId.localStorage:
      return 'Data and Storage';
    case SettingsPageId.battery:
      return 'Power Saving';
    case SettingsPageId.experimental:
      return 'Experimental Settings';
    case SettingsPageId.language:
      return 'Language';
    case SettingsPageId.exteraMenu:
      return 'exteraGram Preferences';
    case SettingsPageId.exteraGeneral:
      return 'General';
    case SettingsPageId.exteraAppearance:
      return 'Appearance';
    case SettingsPageId.exteraChats:
      return 'Chats';
    case SettingsPageId.exteraOther:
      return 'Other';
    case SettingsPageId.ayuPreferences:
      return 'AyuGram Preferences';
    case SettingsPageId.premium:
      return 'Telegram Premium';
    case SettingsPageId.stars:
      return 'Telegram Stars';
    case SettingsPageId.websites:
      return 'Connected Websites';
    case SettingsPageId.passkeys:
      return 'Passkeys';
    case SettingsPageId.business:
      return 'Telegram Business';
    case SettingsPageId.hotkeys:
      return 'Keyboard Shortcuts';
    case SettingsPageId.spellcheckDictionaries:
      return 'Spellcheck Dictionaries';
    case SettingsPageId.themeEditor:
      return 'Theme Editor';
    case SettingsPageId.localHiddenChats:
      return 'Local Hidden & Renamed Chats';
  }
}

class ExteraPickerOption<T> {
  const ExteraPickerOption({
    required this.value,
    required this.label,
    this.subtitle,
  });

  final T value;
  final String label;
  final String? subtitle;
}

/// Native exteraGram `TextSettingsCell` row: title on left, accent value on right,
/// opening a glass anchored dropdown menu when tapped.
class ExteraSettingsPickerRow<T> extends StatefulWidget {
  const ExteraSettingsPickerRow({
    super.key,
    required this.palette,
    required this.config,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
    this.fontFamily,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.leading,
    this.valueLabel,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String title;
  final String? fontFamily;
  final String? subtitle;
  final String? icon;
  final Color? iconColor;
  final Widget? leading;
  final T value;
  final List<ExteraPickerOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? valueLabel;

  @override
  State<ExteraSettingsPickerRow<T>> createState() =>
      _ExteraSettingsPickerRowState<T>();
}

class _ExteraSettingsPickerRowState<T>
    extends State<ExteraSettingsPickerRow<T>> {
  final GlobalKey _rowKey = GlobalKey();

  String get _currentLabel {
    if (widget.valueLabel != null) {
      return widget.valueLabel!;
    }
    for (final opt in widget.options) {
      if (opt.value == widget.value) {
        return opt.label;
      }
    }
    return '';
  }

  Future<void> _openMenu() async {
    final renderBox = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) {
      return;
    }
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlayBox == null) {
      return;
    }
    final topLeft = renderBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final bottomRight = renderBox.localToGlobal(
      renderBox.size.bottomRight(Offset.zero),
      ancestor: overlayBox,
    );
    const menuWidth = 240.0;
    final menuHeight = math.min(340.0, widget.options.length * 42.0 + 24.0);
    final left = (bottomRight.dx - menuWidth - 12)
        .clamp(
          12.0,
          math.max(12.0, overlayBox.size.width - menuWidth - 12.0),
        )
        .toDouble();
    final top = (bottomRight.dy - 6)
        .clamp(
          12.0,
          math.max(12.0, overlayBox.size.height - menuHeight),
        )
        .toDouble();

    final selected = await showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss picker',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (dialogCtx, _, __) {
        final p = widget.palette;
        final cfg = widget.config;
        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(dialogCtx).pop(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: Material(
                type: MaterialType.transparency,
                child: GlassSurface(
                  palette: p,
                  surfaceStyle: cfg.glassSurfaceStyle,
                  outlineStyle: cfg.glassOutlineStyle,
                  baseColor: p.settingsCard,
                  borderRadius: BorderRadius.circular(18),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 340),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: widget.options.map((opt) {
                          final active = opt.value == widget.value;
                          return MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => Navigator.of(dialogCtx).pop(opt.value),
                              child: Container(
                                color: active
                                    ? p.accent.withValues(alpha: 0.12)
                                    : Colors.transparent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 9,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          Text(
                                            opt.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: active
                                                  ? p.accent
                                                  : p.textPrimary,
                                              fontSize: 13.8,
                                              fontWeight: active
                                                  ? FontWeight.w500
                                                  : FontWeight.w400,
                                              fontFamily: widget.fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography.fallbackChain,
                                            ),
                                          ),
                                          if (opt.subtitle != null &&
                                              opt.subtitle!.isNotEmpty)
                                            Text(
                                              opt.subtitle!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11.8,
                                                fontFamily: widget.fontFamily,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (active)
                                      SolarIcon(
                                        'check',
                                        size: 16,
                                        color: p.accent,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(growable: false),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            alignment: Alignment.topRight,
            child: child,
          ),
        );
      },
    );

    if (selected != null && selected != widget.value) {
      widget.onChanged(selected);
    }
    // Keep lint clean if topLeft is adjusted later.
    assert(topLeft.dx.isFinite);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: _rowKey,
      child: ExteraSettingsRow(
        palette: widget.palette,
        fontFamily: widget.fontFamily,
        title: widget.title,
        subtitle: widget.subtitle,
        leading: widget.leading,
        icon: widget.icon,
        iconColor: widget.iconColor,
        trailingText: _currentLabel,
        onTap: _openMenu,
      ),
    );
  }
}

/// Native exteraGram `AltSeekbar` row inside `ExteraSectionCard`.
class ExteraSliderRow extends StatelessWidget {
  const ExteraSliderRow({
    super.key,
    required this.palette,
    required this.title,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.md3Controls = true,
    this.fontFamily,
    this.subtitle,
    this.icon,
  });

  final ExteraPalette palette;
  final String title;
  final String valueLabel;
  final String? subtitle;
  final String? icon;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final bool md3Controls;
  final String? fontFamily;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 11, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                SizedBox(
                  width: 30,
                  height: 22,
                  child: Center(
                    child: SolarIcon(icon!, size: 19, color: p.textSecondary),
                  ),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.2,
                        fontWeight: FontWeight.w400,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.2,
                          fontFamily: fontFamily,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Text(
                  valueLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ExteraM3Slider(
            palette: p,
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            md3: md3Controls,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

Future<String?> showExteraTextInputDialog(
  BuildContext context, {
  required ExteraPalette palette,
  required ExteraConfig config,
  required String title,
  String? message,
  String initialValue = '',
  String hintText = '',
  String confirmLabel = 'Save',
  String cancelLabel = 'Cancel',
  String? fontFamily,
  int maxLines = 1,
}) {
  return showExteraDialog<String>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => _ExteraTextInputDialogBody(
      palette: palette,
      config: config,
      title: title,
      message: message,
      initialValue: initialValue,
      hintText: hintText,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      fontFamily: fontFamily,
      maxLines: maxLines,
    ),
  );
}

class _ExteraTextInputDialogBody extends StatefulWidget {
  const _ExteraTextInputDialogBody({
    required this.palette,
    required this.config,
    required this.title,
    required this.initialValue,
    required this.hintText,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.maxLines,
    this.message,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String title;
  final String? message;
  final String initialValue;
  final String hintText;
  final String confirmLabel;
  final String cancelLabel;
  final String? fontFamily;
  final int maxLines;

  @override
  State<_ExteraTextInputDialogBody> createState() =>
      _ExteraTextInputDialogBodyState();
}

class _ExteraTextInputDialogBodyState
    extends State<_ExteraTextInputDialogBody> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: widget.title,
      fontFamily: widget.fontFamily,
      width: 410,
      maxHeight: 360,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (widget.message != null && widget.message!.isNotEmpty) ...<Widget>[
              Text(
                widget.message!,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  height: 1.32,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 12),
            ],
            ExteraTextField(
              controller: _controller,
              palette: p,
              fontFamily: widget.fontFamily,
              hintText: widget.hintText,
              maxLines: widget.maxLines,
              autofocus: true,
              onSubmitted: (v) {
                if (widget.maxLines == 1) {
                  Navigator.of(context).pop(v);
                }
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: widget.cancelLabel,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: widget.confirmLabel,
                    onTap: () => Navigator.of(context).pop(_controller.text),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> showExteraConfirmDialog(
  BuildContext context, {
  required ExteraPalette palette,
  required ExteraConfig config,
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
  String? fontFamily,
}) async {
  final res = await showExteraDialog<bool>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => ExteraDialogShell(
      palette: palette,
      config: config,
      title: title,
      fontFamily: fontFamily,
      width: 390,
      maxHeight: 280,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              message,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13.5,
                height: 1.35,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: palette,
                    fontFamily: fontFamily,
                    label: cancelLabel,
                    onTap: () => Navigator.of(ctx).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: destructive
                      ? ExteraDangerButton(
                          palette: palette,
                          fontFamily: fontFamily,
                          label: confirmLabel,
                          onTap: () => Navigator.of(ctx).pop(true),
                        )
                      : ExteraPrimaryButton(
                          palette: palette,
                          fontFamily: fontFamily,
                          label: confirmLabel,
                          onTap: () => Navigator.of(ctx).pop(true),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return res ?? false;
}
