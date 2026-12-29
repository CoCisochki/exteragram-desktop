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
import 'bot_request_dialogs.dart';
import 'create_poll_modal.dart';
import 'solar_icon.dart';

export 'bot_request_dialogs.dart';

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

void _sendWebAppLaunchMeta(
  ChatStore store, {
  required int botPeerId,
  required int chatPeerId,
  required String themeParamsJson,
  String title = '',
}) {
  dynamic themeObj = themeParamsJson;
  try {
    themeObj = jsonDecode(themeParamsJson);
  } catch (_) {}
  store.bridge.messageExtraAction(<String, dynamic>{
    'action': 'webapp_control',
    'op': 'prepare_launch',
    'botPeerId': '$botPeerId',
    'chatPeerId': '$chatPeerId',
    'title': title,
    'themeParams': themeObj,
  });
}

void launchBotMainWebApp(
  ChatStore store, {
  required int botPeerId,
  required int chatPeerId,
  String startParam = '',
  String title = '',
}) {
  final themeJson = buildTelegramThemeParamsJson(store.palette);
  _sendWebAppLaunchMeta(
    store,
    botPeerId: botPeerId,
    chatPeerId: chatPeerId,
    themeParamsJson: themeJson,
    title: title,
  );
  store.openMainWebApp(
    botPeerId: botPeerId,
    chatPeerId: chatPeerId,
    startParam: startParam,
    themeParamsJson: themeJson,
  );
}

void launchInlineWebApp(
  ChatStore store, {
  required int botPeerId,
  required int chatPeerId,
  String url = '',
  String startParam = '',
  String title = '',
}) {
  final themeJson = buildTelegramThemeParamsJson(store.palette);
  _sendWebAppLaunchMeta(
    store,
    botPeerId: botPeerId,
    chatPeerId: chatPeerId,
    themeParamsJson: themeJson,
    title: title,
  );
  store.openWebApp(
    botPeerId: botPeerId,
    chatPeerId: chatPeerId,
    url: url,
    startParam: startParam,
    themeParamsJson: themeJson,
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

class InlineButtonsStrip extends StatefulWidget {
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

  @override
  State<InlineButtonsStrip> createState() => _InlineButtonsStripState();
}

class _InlineButtonsStripState extends State<InlineButtonsStrip> {
  final Set<String> _pendingKeys = <String>{};
  final Map<String, Timer> _pendingTimers = <String, Timer>{};

  @override
  void initState() {
    super.initState();
    widget.store.botCallbackAlertNotifier.addListener(_onCallbackAlert);
  }

  @override
  void didUpdateWidget(covariant InlineButtonsStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.botCallbackAlertNotifier
          .removeListener(_onCallbackAlert);
      widget.store.botCallbackAlertNotifier.addListener(_onCallbackAlert);
    }
    if (oldWidget.chatPeerId != widget.chatPeerId ||
        oldWidget.msgId != widget.msgId) {
      _clearPending();
    }
  }

  @override
  void dispose() {
    widget.store.botCallbackAlertNotifier.removeListener(_onCallbackAlert);
    for (final t in _pendingTimers.values) {
      t.cancel();
    }
    _pendingTimers.clear();
    super.dispose();
  }

  void _onCallbackAlert() {
    final alert = widget.store.botCallbackAlertNotifier.value;
    if (alert.peerId == widget.chatPeerId &&
        alert.msgId == widget.msgId &&
        _pendingKeys.isNotEmpty) {
      _clearPending();
    }
  }

  void _clearPending() {
    for (final t in _pendingTimers.values) {
      t.cancel();
    }
    _pendingTimers.clear();
    if (_pendingKeys.isNotEmpty && mounted) {
      setState(() => _pendingKeys.clear());
    } else {
      _pendingKeys.clear();
    }
  }

  String _keyFor(int row, int col, InlineMessageButton btn) =>
      '$row:$col:${btn.type}:${btn.callbackData}';

  void _markPending(String key) {
    _pendingTimers.remove(key)?.cancel();
    setState(() => _pendingKeys.add(key));
    _pendingTimers[key] = Timer(const Duration(milliseconds: 2400), () {
      _pendingTimers.remove(key);
      if (mounted && _pendingKeys.contains(key)) {
        setState(() => _pendingKeys.remove(key));
      }
    });
  }

  void _openUrlOrCopy(String url) {
    unawaited(
      openExternalUrl(url).then((ok) {
        if (!ok) {
          Clipboard.setData(ClipboardData(text: url));
          widget.store.showToast('Link copied');
        }
      }),
    );
  }

  void _handleTap(String key, InlineMessageButton btn) {
    final store = widget.store;
    if (_pendingKeys.contains(key)) {
      return;
    }
    if (btn.isWebApp || btn.type == 'web_app') {
      launchInlineWebApp(
        store,
        botPeerId: widget.botPeerId,
        chatPeerId: widget.chatPeerId,
        url: btn.url,
      );
      return;
    }
    switch (btn.type) {
      case 'url':
        if (btn.url.isNotEmpty) {
          _openUrlOrCopy(btn.url);
        } else {
          store.showToast('Link unavailable');
        }
        return;
      case 'auth':
        if (btn.url.isNotEmpty) {
          _openUrlOrCopy(btn.url);
        } else {
          store.showToast('Authorization link unavailable');
        }
        return;
      case 'buy':
        if (btn.url.isNotEmpty) {
          _openUrlOrCopy(btn.url);
        } else if (widget.msgId > 0 && btn.callbackData.isNotEmpty) {
          _markPending(key);
          store.bridge.pressCallbackButton(
            widget.chatPeerId,
            widget.msgId,
            btn.callbackData,
          );
        } else {
          store.showToast('Open this invoice on Telegram mobile to pay');
        }
        return;
      case 'game':
        if (widget.msgId > 0 && btn.callbackData.isNotEmpty) {
          _markPending(key);
          store.bridge.pressCallbackButton(
            widget.chatPeerId,
            widget.msgId,
            btn.callbackData,
          );
        } else if (btn.url.isNotEmpty) {
          launchInlineWebApp(
            store,
            botPeerId: widget.botPeerId,
            chatPeerId: widget.chatPeerId,
            url: btn.url,
          );
        } else {
          store.showToast('Game launch unavailable');
        }
        return;
      case 'user_profile':
        final uri = Uri.tryParse(btn.url);
        final idParam = uri?.queryParameters['id'] ?? '';
        final parsedId = int.tryParse(idParam) ??
            int.tryParse(btn.callbackData) ??
            0;
        if (parsedId > 0) {
          store.openChat(parsedId);
        } else if (btn.url.isNotEmpty) {
          _openUrlOrCopy(btn.url);
        } else {
          store.showToast('Profile link unavailable');
        }
        return;
      case 'callback':
      case 'callback_password':
        if (btn.callbackData.isNotEmpty && widget.msgId > 0) {
          _markPending(key);
          store.bridge.pressCallbackButton(
            widget.chatPeerId,
            widget.msgId,
            btn.callbackData,
          );
        } else {
          store.showToast('Action unavailable');
        }
        return;
      case 'copy':
      case 'copy_text':
        if (btn.copyText.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: btn.copyText));
          store.showToast('Copied to clipboard');
        } else {
          store.showToast('Nothing to copy');
        }
        return;
      case 'switch_inline':
      case 'switch_inline_same':
        final cb = widget.onSwitchInline;
        if (cb != null) {
          cb(btn.switchInline);
        } else {
          store.showToast('Inline query: ${btn.switchInline}');
        }
        return;
      case 'request_location':
      case 'request_geo_location':
        showSendLocationDialog(
          context,
          store,
          peerId: widget.chatPeerId,
          topicRootId: store.activeTopicRootId,
        );
        return;
      case 'request_phone':
        showConfirmSharePhoneDialog(
          context,
          store,
          peerId: widget.chatPeerId,
          topicRootId: store.activeTopicRootId,
        );
        return;
      case 'request_poll':
        showCreatePollModal(
          context,
          store,
          widget.chatPeerId,
          topicRootId: store.activeTopicRootId,
        );
        return;
      case 'request_peer':
        showRequestPeerDialog(
          context,
          store,
          peerId: widget.chatPeerId,
          buttonId: int.tryParse(btn.callbackData) ?? 0,
          msgId: widget.msgId,
        );
        return;
      default:
        if (btn.type.startsWith('request_')) {
          store.showToast('Request action is not supported on desktop');
        } else {
          store.showToast('Action not available');
        }
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleRows =
        widget.rows.where((r) => r.isNotEmpty).toList(growable: false);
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
                  child: Builder(
                    builder: (_) {
                      final btn = visibleRows[r][c];
                      final key = _keyFor(r, c, btn);
                      return _InlineButtonTile(
                        button: btn,
                        store: widget.store,
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        isPending: _pendingKeys.contains(key),
                        onTap: () => _handleTap(key, btn),
                      );
                    },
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
    this.isPending = false,
    this.fontFamily,
  });

  final InlineMessageButton button;
  final ChatStore store;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final bool isPending;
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
    if (btn.isWebApp || btn.type == 'web_app' || btn.type == 'auth') {
      trailingIcon = 'external';
    } else if (btn.type == 'url') {
      trailingIcon = 'link';
    } else if (btn.type == 'copy' || btn.type == 'copy_text') {
      trailingIcon = 'copy';
    } else if (btn.type == 'switch_inline' ||
        btn.type == 'switch_inline_same') {
      trailingIcon = 'forward';
    } else if (btn.type == 'buy') {
      trailingIcon = 'settings_stars';
    } else if (btn.type == 'game') {
      trailingIcon = 'filter_game';
    } else if (btn.type == 'user_profile') {
      trailingIcon = 'profile';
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
                  if (widget.isPending) ...<Widget>[
                    if (hasText || hasIcon) const SizedBox(width: 6),
                    SizedBox(
                      width: 11,
                      height: 11,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: semanticBase != null
                            ? labelColor
                            : p.accent,
                      ),
                    ),
                  ] else if (trailingIcon != null) ...<Widget>[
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
