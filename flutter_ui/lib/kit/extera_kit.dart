import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import '../widgets/extera_m3_controls.dart';
import '../widgets/glass_surface.dart';
import '../widgets/solar_icon.dart';

/// Vertical gap helper & consistent section typography matching `phone_*.png`.
class ExteraSectionHeader extends StatelessWidget {
  static bool separatedHeaders = true;

  const ExteraSectionHeader({
    super.key,
    required this.title,
    required this.palette,
    this.fontFamily,
    this.padding,
  });

  final String title;
  final ExteraPalette palette;
  final String? fontFamily;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final effectivePadding = padding ??
        (separatedHeaders
            ? const EdgeInsets.fromLTRB(20, 14, 20, 8)
            : const EdgeInsets.fromLTRB(20, 8, 20, 4));
    return Padding(
      padding: effectivePadding,
      child: Text(
        title,
        style: TextStyle(
          color: palette.accent,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      ),
    );
  }
}

class ExteraSectionCaption extends StatelessWidget {
  const ExteraSectionCaption({
    super.key,
    required this.text,
    required this.palette,
    this.fontFamily,
    this.padding = const EdgeInsets.fromLTRB(28, 7, 28, 8),
  });

  final String text;
  final ExteraPalette palette;
  final String? fontFamily;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Text(
        text,
        style: TextStyle(
          color: palette.textSecondary,
          fontSize: 12.5,
          height: 1.32,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      ),
    );
  }
}

/// 20dp rounded elevated card with zero outer border, matching `scrcpy_initial`
/// and `phone_*.png`. Supports indented 1px inner dividers (`dividerIndent`).
class ExteraSectionCard extends StatelessWidget {
  const ExteraSectionCard({
    super.key,
    required this.palette,
    required this.children,
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
    this.radius = 20.0,
    this.showDividers = true,
    this.dividerIndent = 68.0,
    this.backgroundColor,
    this.padding = EdgeInsets.zero,
  });

  final ExteraPalette palette;
  final List<Widget> children;
  final EdgeInsetsGeometry margin;
  final double radius;
  final bool showDividers;
  final double dividerIndent;
  final Color? backgroundColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final visible = children.whereType<Widget>().toList(growable: false);
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }
    final dividerColor = (palette.isDark ? Colors.white : Colors.black)
        .withValues(alpha: 0.05);
    final spaced = <Widget>[];
    for (var i = 0; i < visible.length; i++) {
      spaced.add(visible[i]);
      if (showDividers && i < visible.length - 1) {
        spaced.add(
          Padding(
            padding: EdgeInsets.only(left: dividerIndent),
            child: ColoredBox(
              color: dividerColor,
              child: const SizedBox(width: double.infinity, height: 0.75),
            ),
          ),
        );
      }
    }

    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? palette.settingsCard,
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced,
      ),
    );
  }
}

/// Colored settings icon badge matching `phone_01_settings_top.png`.
class ExteraIconBadge extends StatelessWidget {
  const ExteraIconBadge({
    super.key,
    required this.icon,
    required this.color,
    required this.palette,
    this.style = SettingsIconStyle.classicSquircle,
    this.size = 28.0,
    this.iconSize = 17.5,
  });

  final String icon;
  final Color color;
  final ExteraPalette palette;
  final SettingsIconStyle style;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    if (style == SettingsIconStyle.monochrome) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(
          child: SolarIcon(icon, size: 20, color: palette.iconSecondary),
        ),
      );
    }
    final isCircle = style == SettingsIconStyle.m3Circles;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(isCircle ? size / 2 : 8.5),
      ),
      child: Center(
        child: SolarIcon(icon, size: iconSize, color: Colors.white),
      ),
    );
  }
}

/// Native exteraGram settings & list row (zero `ListTile`).
class ExteraSettingsRow extends StatefulWidget {
  const ExteraSettingsRow({
    super.key,
    required this.palette,
    required this.title,
    this.fontFamily,
    this.subtitle,
    this.leading,
    this.icon,
    this.iconColor,
    this.trailingText,
    this.trailing,
    this.showChevron = false,
    this.switchValue,
    this.onSwitchChanged,
    this.splitSwitch = false,
    this.md3Controls = true,
    this.transitionMode = TransitionMode.spring,
    this.onTap,
    this.onLongPress,
    this.titleColor,
    this.subtitleColor,
    this.minHeight = 50.0,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
  });

  final ExteraPalette palette;
  final String title;
  final String? fontFamily;
  final String? subtitle;
  final Widget? leading;
  final String? icon;
  final Color? iconColor;
  final String? trailingText;
  final Widget? trailing;
  final bool showChevron;
  final bool? switchValue;
  final ValueChanged<bool>? onSwitchChanged;
  final bool splitSwitch;
  final bool md3Controls;
  final TransitionMode transitionMode;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? titleColor;
  final Color? subtitleColor;
  final double minHeight;
  final EdgeInsetsGeometry padding;

  @override
  State<ExteraSettingsRow> createState() => _ExteraSettingsRowState();
}

class _ExteraSettingsRowState extends State<ExteraSettingsRow> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final hasSwitch = widget.switchValue != null;
    final effectiveTap = widget.onTap ??
        (hasSwitch && widget.onSwitchChanged != null
            ? () => widget.onSwitchChanged!(!widget.switchValue!)
            : null);

    Widget? leadingWidget = widget.leading;
    if (leadingWidget == null && widget.icon != null) {
      leadingWidget = SizedBox(
        width: 28,
        height: 28,
        child: Center(
          child: SolarIcon(
            widget.icon!,
            size: 20,
            color: widget.iconColor ?? p.iconSecondary,
          ),
        ),
      );
    }

    final rowBg = _pressed
        ? p.selectedRowSoft
        : (_hovered ? p.hoverRow : Colors.transparent);

    return MouseRegion(
      cursor: (effectiveTap != null || widget.onSwitchChanged != null)
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        color: rowBg,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.minHeight),
          child: Row(
            children: <Widget>[
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: effectiveTap == null
                      ? null
                      : (_) => setState(() => _pressed = true),
                  onTapUp: effectiveTap == null
                      ? null
                      : (_) => setState(() => _pressed = false),
                  onTapCancel: effectiveTap == null
                      ? null
                      : () => setState(() => _pressed = false),
                  onTap: effectiveTap,
                  onLongPress: widget.onLongPress,
                  child: Padding(
                    padding: widget.padding,
                    child: Row(
                      children: <Widget>[
                        if (leadingWidget != null) ...<Widget>[
                          leadingWidget,
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                widget.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: widget.titleColor ?? p.textPrimary,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w400,
                                  height: 1.24,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              if (widget.subtitle != null &&
                                  widget.subtitle!.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 2),
                                Text(
                                  widget.subtitle!,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color:
                                        widget.subtitleColor ?? p.textSecondary,
                                    fontSize: 12.5,
                                    height: 1.26,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (widget.trailingText != null &&
                            widget.trailingText!.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 10),
                          Text(
                            widget.trailingText!,
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w500,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                        if (widget.trailing != null && !hasSwitch) ...<Widget>[
                          const SizedBox(width: 10),
                          widget.trailing!,
                        ],
                        if (widget.showChevron && !hasSwitch) ...<Widget>[
                          const SizedBox(width: 8),
                          SolarIcon(
                            'chevron_right',
                            size: 17,
                            color: p.textMuted,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (hasSwitch) ...<Widget>[
                if (widget.splitSwitch)
                  Container(
                    width: 0.75,
                    height: 26,
                    color: p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72),
                  ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onSwitchChanged == null
                      ? null
                      : () => widget.onSwitchChanged!(!widget.switchValue!),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, right: 16),
                    child: ExteraM3Switch(
                      palette: p,
                      value: widget.switchValue!,
                      md3: widget.md3Controls,
                      transitionMode: widget.transitionMode,
                      onChanged: widget.onSwitchChanged,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Red destructive row inside `ExteraSectionCard` matching `Terminate All Other
/// Sessions` in `phone_devices.png`.
class ExteraDestructiveRow extends StatelessWidget {
  const ExteraDestructiveRow({
    super.key,
    required this.palette,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final String icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return ExteraSettingsRow(
      palette: palette,
      fontFamily: fontFamily,
      icon: icon,
      iconColor: palette.danger,
      title: title,
      titleColor: palette.danger,
      subtitle: subtitle,
      onTap: onTap,
    );
  }
}

class ExteraPrimaryButton extends StatefulWidget {
  const ExteraPrimaryButton({
    super.key,
    required this.palette,
    required this.label,
    this.onTap,
    this.icon,
    this.fontFamily,
    this.height = 44.0,
    this.radius = 14.0,
    this.expanded = true,
  });

  final ExteraPalette palette;
  final String label;
  final VoidCallback? onTap;
  final String? icon;
  final String? fontFamily;
  final double height;
  final double radius;
  final bool expanded;

  @override
  State<ExteraPrimaryButton> createState() => _ExteraPrimaryButtonState();
}

class _ExteraPrimaryButtonState extends State<ExteraPrimaryButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final enabled = widget.onTap != null;
    final baseBg = enabled ? p.accent : p.accent.withValues(alpha: 0.42);
    final bg = _hovered && enabled
        ? (Color.lerp(baseBg, Colors.white, 0.09) ?? baseBg)
        : baseBg;

    final body = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.982 : 1.0,
          duration: const Duration(milliseconds: 90),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(widget.radius),
            ),
            child: Row(
              mainAxisSize:
                  widget.expanded ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (widget.icon != null) ...<Widget>[
                  SolarIcon(widget.icon!, size: 18, color: p.onAccent),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.onAccent,
                      fontSize: 14.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return widget.expanded ? SizedBox(width: double.infinity, child: body) : body;
  }
}

class ExteraTonalButton extends StatefulWidget {
  const ExteraTonalButton({
    super.key,
    required this.palette,
    required this.label,
    this.onTap,
    this.icon,
    this.fontFamily,
    this.height = 42.0,
    this.radius = 14.0,
    this.danger = false,
    this.expanded = true,
  });

  final ExteraPalette palette;
  final String label;
  final VoidCallback? onTap;
  final String? icon;
  final String? fontFamily;
  final double height;
  final double radius;
  final bool danger;
  final bool expanded;

  @override
  State<ExteraTonalButton> createState() => _ExteraTonalButtonState();
}

class _ExteraTonalButtonState extends State<ExteraTonalButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = widget.danger ? p.danger : p.accent;
    final bgBase = widget.danger
        ? p.danger.withValues(alpha: 0.13)
        : p.accent.withValues(alpha: 0.14);
    final bg = _hovered ? fg.withValues(alpha: 0.21) : bgBase;

    final body = MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTapDown:
            widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
        onTapUp:
            widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.982 : 1.0,
          duration: const Duration(milliseconds: 90),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(widget.radius),
            ),
            child: Row(
              mainAxisSize:
                  widget.expanded ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (widget.icon != null) ...<Widget>[
                  SolarIcon(widget.icon!, size: 17, color: fg),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 13.8,
                      fontWeight: FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return widget.expanded ? SizedBox(width: double.infinity, child: body) : body;
  }
}

class ExteraDangerButton extends StatelessWidget {
  const ExteraDangerButton({
    super.key,
    required this.palette,
    required this.label,
    this.onTap,
    this.icon,
    this.fontFamily,
    this.height = 42.0,
    this.radius = 14.0,
    this.expanded = true,
  });

  final ExteraPalette palette;
  final String label;
  final VoidCallback? onTap;
  final String? icon;
  final String? fontFamily;
  final double height;
  final double radius;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return ExteraTonalButton(
      palette: palette,
      label: label,
      onTap: onTap,
      icon: icon,
      fontFamily: fontFamily,
      height: height,
      radius: radius,
      danger: true,
      expanded: expanded,
    );
  }
}

/// Clean surface-tinted input matching `phone_account.png` & Telegram inputs.
class ExteraTextField extends StatelessWidget {
  const ExteraTextField({
    super.key,
    required this.controller,
    required this.palette,
    this.hintText,
    this.labelText,
    this.prefixIcon,
    this.obscureText = false,
    this.maxLines = 1,
    this.keyboardType,
    this.onChanged,
    this.onSubmitted,
    this.fontFamily,
    this.autofocus = false,
    this.readOnly = false,
    this.borderless = false,
    this.trailing,
  });

  final TextEditingController controller;
  final ExteraPalette palette;
  final String? hintText;
  final String? labelText;
  final String? prefixIcon;
  final bool obscureText;
  final int maxLines;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? fontFamily;
  final bool autofocus;
  final bool readOnly;
  final bool borderless;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      decoration: borderless
          ? null
          : BoxDecoration(
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.045)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(14),
            ),
      padding: EdgeInsets.symmetric(
        horizontal: borderless ? 2 : 14,
        vertical: maxLines > 1 ? 10 : 4,
      ),
      child: Row(
        crossAxisAlignment: maxLines > 1
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: <Widget>[
          if (prefixIcon != null) ...<Widget>[
            Padding(
              padding: EdgeInsets.only(top: maxLines > 1 ? 4 : 0),
              child: SolarIcon(prefixIcon!, size: 18, color: p.iconSecondary),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (labelText != null && labelText!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      labelText!,
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                TextField(
                  controller: controller,
                  obscureText: obscureText,
                  maxLines: maxLines,
                  keyboardType: keyboardType,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  autofocus: autofocus,
                  readOnly: readOnly,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                  cursorColor: p.accent,
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: TextStyle(
                      color: p.textMuted,
                      fontSize: 14.0,
                      fontFamily: fontFamily,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      vertical: labelText != null ? 5 : 9,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class ExteraSearchBar extends StatelessWidget {
  const ExteraSearchBar({
    super.key,
    required this.controller,
    required this.palette,
    this.hintText = 'Search',
    this.onChanged,
    this.onClear,
    this.fontFamily,
    this.autofocus = false,
    this.focusNode,
  });

  final TextEditingController controller;
  final ExteraPalette palette;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final String? fontFamily;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: p.searchBg,
        borderRadius: BorderRadius.circular(19),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 13),
      child: Row(
        children: <Widget>[
          SolarIcon('search', size: 17, color: p.iconSecondary),
          const SizedBox(width: 9),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: onChanged,
              autofocus: autofocus,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13.8,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
              cursorColor: p.accent,
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: TextStyle(
                  color: p.textMuted,
                  fontSize: 13.8,
                  fontFamily: fontFamily,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              if (value.text.isEmpty) {
                return const SizedBox.shrink();
              }
              return GestureDetector(
                onTap: () {
                  controller.clear();
                  onClear?.call();
                  onChanged?.call('');
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: SolarIcon('close', size: 15, color: p.iconSecondary),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Replaces `ChoiceChip` with crisp segmented pill selector matching
/// exteraGram-new M3 tabs / segmented strips.
class ExteraPillSelector<T> extends StatelessWidget {
  const ExteraPillSelector({
    super.key,
    required this.palette,
    required this.options,
    required this.value,
    required this.onChanged,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final List<({T value, String label})> options;
  final T value;
  final ValueChanged<T> onChanged;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: options.map((opt) {
          final selected = opt.value == value;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(opt.value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                height: 32,
                decoration: BoxDecoration(
                  color: selected ? p.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: Text(
                  opt.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? p.onAccent : p.textSecondary,
                    fontSize: 12.8,
                    fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ),
          );
        }).toList(growable: false),
      ),
    );
  }
}

/// Floating glass header matching `phone_privacy.png` / `exteraGram` v13.4.6.
class ExteraGlassHeader extends StatelessWidget {
  const ExteraGlassHeader({
    super.key,
    required this.palette,
    required this.config,
    required this.title,
    this.fontFamily,
    this.onBack,
    this.onClose,
    this.trailingActions = const <Widget>[],
    this.height = 72.0,
    this.titleOpacity = 1.0,
    this.scrollOffset = 0.0,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String title;
  final String? fontFamily;
  final VoidCallback? onBack;
  final VoidCallback? onClose;
  final List<Widget> trailingActions;
  final double height;
  final double titleOpacity;
  final double scrollOffset;

  Widget _pillButton({
    required String icon,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    final btn = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: GlassSurface(
          palette: palette,
          surfaceStyle: config.glassSurfaceStyle,
          outlineStyle: config.glassOutlineStyle,
          baseColor: palette.isDark
              ? (Color.lerp(palette.settingsCard, Colors.white, 0.09) ??
                  palette.settingsCard)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          width: 40,
          height: 40,
          child: Center(
            child: SolarIcon(icon, size: 19, color: palette.iconPrimary),
          ),
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip, child: btn) : btn;
  }

  @override
  Widget build(BuildContext context) {
    final useBlur =
        config.headerBlurStyle != HeaderBlurStyle.solid && scrollOffset > 4.0;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (useBlur)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: height * 0.56,
                    child: ClipRect(
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(
                          sigmaX: 12.0,
                          sigmaY: 12.0,
                          tileMode: TileMode.clamp,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const <double>[0.0, 0.48, 0.78, 1.0],
                      colors: <Color>[
                        palette.settingsCanvas,
                        palette.settingsCanvas.withValues(alpha: 0.94),
                        palette.settingsCanvas.withValues(alpha: 0.52),
                        palette.settingsCanvas.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Row(
              children: <Widget>[
                if (onBack != null) ...<Widget>[
                  _pillButton(icon: 'back', onTap: onBack!, tooltip: 'Back'),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: AnimatedOpacity(
                    opacity: titleOpacity.clamp(0.0, 1.0),
                    duration: const Duration(milliseconds: 150),
                    curve: Curves.easeOutCubic,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 17.5,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
                ...trailingActions,
                if (onClose != null) ...<Widget>[
                  const SizedBox(width: 8),
                  _pillButton(icon: 'close', onTap: onClose!, tooltip: 'Close'),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Replaces `AlertDialog` with themed glass/card modal dialog shell.
class ExteraDialogShell extends StatelessWidget {
  const ExteraDialogShell({
    super.key,
    required this.palette,
    required this.config,
    required this.title,
    required this.child,
    this.width = 430,
    this.maxHeight = 620,
    this.fontFamily,
    this.onClose,
    this.headerActions = const <Widget>[],
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String title;
  final Widget child;
  final double width;
  final double maxHeight;
  final String? fontFamily;
  final VoidCallback? onClose;
  final List<Widget> headerActions;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width, maxHeight: maxHeight),
        child: GlassSurface(
          palette: p,
          surfaceStyle: config.glassSurfaceStyle,
          outlineStyle: config.glassOutlineStyle,
          baseColor: p.settingsCanvas,
          borderRadius: BorderRadius.circular(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraGlassHeader(
                palette: p,
                config: config,
                title: title,
                fontFamily: fontFamily,
                trailingActions: headerActions,
                onClose: onClose ?? () => Navigator.of(context).pop(),
              ),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
