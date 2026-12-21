import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_custom_emoji.dart';
import 'apple_emoji_atlas.dart';
import 'solar_icon.dart';

String _toHexRgb(Color color) {
  final r = (color.r * 255.0).round().clamp(0, 255);
  final g = (color.g * 255.0).round().clamp(0, 255);
  final b = (color.b * 255.0).round().clamp(0, 255);
  final hex = ((r << 16) | (g << 8) | b).toRadixString(16).padLeft(6, '0');
  return '#$hex';
}

String buildTelegramThemeParamsJson(ExteraPalette p) {
  // Composite translucent dividers over settingsCard so `#rrggbb` stays muted on AMOLED/dark themes.
  final separator = Color.alphaBlend(p.divider, p.settingsCard);
  return jsonEncode(<String, String>{
    'bg_color': _toHexRgb(p.windowBg),
    'secondary_bg_color': _toHexRgb(p.settingsCanvas),
    'text_color': _toHexRgb(p.textPrimary),
    'hint_color': _toHexRgb(p.textMuted),
    'link_color': _toHexRgb(p.accent),
    'button_color': _toHexRgb(p.accent),
    'button_text_color': _toHexRgb(p.onAccent),
    'header_bg_color': _toHexRgb(p.headerBg),
    'accent_text_color': _toHexRgb(p.accent),
    'section_bg_color': _toHexRgb(p.settingsCard),
    'section_header_text_color': _toHexRgb(p.accent),
    'subtitle_text_color': _toHexRgb(p.textSecondary),
    'destructive_text_color': _toHexRgb(p.danger),
    'bottom_bar_bg_color': _toHexRgb(p.composerBg),
    'section_separator_color': _toHexRgb(separator),
  });
}

void launchBotMainWebApp(
  ChatStore store, {
  required int botPeerId,
  required int chatPeerId,
  String startParam = '',
}) {
  store.openMainWebApp(
    botPeerId: botPeerId,
    chatPeerId: chatPeerId,
    startParam: startParam,
    themeParamsJson: buildTelegramThemeParamsJson(store.palette),
  );
}

void launchInlineWebApp(
  ChatStore store, {
  required int botPeerId,
  required int chatPeerId,
  String url = '',
  String startParam = '',
}) {
  store.openWebApp(
    botPeerId: botPeerId,
    chatPeerId: chatPeerId,
    url: url,
    startParam: startParam,
    themeParamsJson: buildTelegramThemeParamsJson(store.palette),
  );
}

class BotMenuAppPill extends StatefulWidget {
  const BotMenuAppPill({
    super.key,
    required this.label,
    required this.palette,
    required this.onTap,
    this.fontFamily,
  });

  final String label;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final String? fontFamily;

  @override
  State<BotMenuAppPill> createState() => _BotMenuAppPillState();
}

class _BotMenuAppPillState extends State<BotMenuAppPill> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final effectiveLabel =
        widget.label.trim().isNotEmpty ? widget.label.trim() : 'Open App';

    final Color fillColor;
    if (_pressed) {
      fillColor = Color.lerp(p.accent, Colors.black, 0.14)!;
    } else if (_hovered) {
      fillColor = Color.lerp(
        p.accent,
        p.isDark ? Colors.white : Colors.black,
        p.isDark ? 0.10 : 0.08,
      )!;
    } else {
      fillColor = p.accent;
    }

    return Semantics(
      button: true,
      label: effectiveLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.97 : 1.0,
            duration: const Duration(milliseconds: 90),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOut,
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: fillColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SolarIcon(
                    'external',
                    size: 14,
                    color: p.onAccent,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      effectiveLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                        color: p.onAccent,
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
      ),
    );
  }
}

class InlineButtonsStrip extends StatelessWidget {
  const InlineButtonsStrip({
    super.key,
    required this.rows,
    required this.store,
    required this.chatPeerId,
    required this.botPeerId,
    required this.palette,
    this.msgId = 0,
    this.fontFamily,
    this.onSwitchInline,
  });

  final List<List<InlineMessageButton>> rows;
  final ChatStore store;
  final int chatPeerId;
  final int botPeerId;
  final ExteraPalette palette;
  final int msgId;
  final String? fontFamily;
  final ValueChanged<String>? onSwitchInline;

  void _handleTap(InlineMessageButton btn) {
    if (btn.isWebApp) {
      launchInlineWebApp(
        store,
        botPeerId: botPeerId,
        chatPeerId: chatPeerId,
        url: btn.url,
      );
      return;
    }
    if (btn.type == 'url' && btn.url.isNotEmpty) {
      unawaited(
        openExternalUrl(btn.url).then((ok) {
          if (!ok) {
            Clipboard.setData(ClipboardData(text: btn.url));
            store.showToast('Link copied');
          }
        }),
      );
      return;
    }
    if (btn.type == 'callback' && btn.callbackData.isNotEmpty && msgId > 0) {
      store.bridge.pressCallbackButton(chatPeerId, msgId, btn.callbackData);
      return;
    }
    if (btn.type == 'copy' && btn.copyText.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: btn.copyText));
      store.showToast('Copied to clipboard');
      return;
    }
    if (btn.type == 'switch_inline') {
      final cb = onSwitchInline;
      if (cb != null) {
        cb(btn.switchInline);
      } else {
        store.showToast('Inline query: ${btn.switchInline}');
      }
      return;
    }
    store.showToast('Action not available');
  }

  @override
  Widget build(BuildContext context) {
    final visibleRows = rows.where((r) => r.isNotEmpty).toList(growable: false);
    if (visibleRows.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int r = 0; r < visibleRows.length; r++) ...<Widget>[
          if (r > 0) const SizedBox(height: 4),
          Row(
            children: <Widget>[
              for (int c = 0; c < visibleRows[r].length; c++) ...<Widget>[
                if (c > 0) const SizedBox(width: 4),
                Expanded(
                  child: _InlineButtonTile(
                    button: visibleRows[r][c],
                    store: store,
                    palette: palette,
                    fontFamily: fontFamily,
                    onTap: () => _handleTap(visibleRows[r][c]),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _InlineButtonTile extends StatefulWidget {
  const _InlineButtonTile({
    required this.button,
    required this.store,
    required this.palette,
    required this.onTap,
    this.fontFamily,
  });

  final InlineMessageButton button;
  final ChatStore store;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final String? fontFamily;

  @override
  State<_InlineButtonTile> createState() => _InlineButtonTileState();
}

class _InlineButtonTileState extends State<_InlineButtonTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final btn = widget.button;

    final String? trailingIcon;
    if (btn.isWebApp) {
      trailingIcon = 'external';
    } else if (btn.type == 'url') {
      trailingIcon = 'link';
    } else {
      trailingIcon = null;
    }

    final hasIcon = btn.iconId != 0;
    final trimmedText = btn.text.trim();
    final hasText = trimmedText.isNotEmpty;

    final Color? semanticBase;
    switch (btn.color) {
      case 'primary':
        semanticBase = p.accent;
      case 'danger':
        semanticBase = p.danger;
      case 'success':
        semanticBase = const Color(0xFF2EA44F);
      default:
        semanticBase = null;
    }

    final Color bgColor;
    final Color borderColor;
    final Color labelColor;
    if (semanticBase != null) {
      bgColor = semanticBase.withValues(
        alpha: _pressed ? 0.30 : (_hovered ? 0.25 : 0.20),
      );
      borderColor = semanticBase.withValues(alpha: _hovered ? 0.44 : 0.28);
      labelColor = p.isDark
          ? (Color.lerp(semanticBase, Colors.white, 0.28) ?? p.textPrimary)
          : semanticBase;
    } else {
      if (_pressed) {
        bgColor = p.isDark
            ? p.searchBg.withValues(alpha: 0.94)
            : p.elevatedBg.withValues(alpha: 0.96);
      } else if (_hovered) {
        bgColor = p.isDark
            ? p.elevatedBg.withValues(alpha: 0.92)
            : p.cardBg.withValues(alpha: 0.96);
      } else {
        bgColor = p.isDark
            ? p.elevatedBg.withValues(alpha: 0.78)
            : p.cardBg.withValues(alpha: 0.86);
      }
      borderColor = p.isDark
          ? Colors.white.withValues(alpha: _hovered ? 0.14 : 0.08)
          : Colors.black.withValues(alpha: _hovered ? 0.12 : 0.07);
      labelColor = p.textPrimary;
    }

    return Semantics(
      button: true,
      label: hasText ? btn.text : 'Button',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.985 : 1.0,
            duration: const Duration(milliseconds: 80),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOut,
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: borderColor, width: 1.0),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (hasIcon) ...<Widget>[
                    AnimatedCustomEmoji(
                      store: widget.store,
                      docId: btn.iconId,
                      size: 15,
                    ),
                    if (hasText) const SizedBox(width: 5),
                  ],
                  if (hasText)
                    Flexible(
                      child: Text.rich(
                        TextSpan(
                          children: buildAppleEmojiSpans(
                            btn.text,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              height: 1.1,
                              color: labelColor,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  if (trailingIcon != null) ...<Widget>[
                    if (hasText || hasIcon) const SizedBox(width: 5),
                    SolarIcon(
                      trailingIcon,
                      size: 12,
                      color: (semanticBase != null
                              ? labelColor
                              : p.textSecondary)
                          .withValues(alpha: 0.85),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
