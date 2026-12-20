import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

Future<void> showForwardPickerDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage message,
) {
  final config = store.config;
  final duration = Material3Tokens.durationFor(
    config.transitionMode,
    springMs: 220,
    standardMs: 150,
  );
  final curve = Material3Tokens.curveFor(config.transitionMode);

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close forward dialog',
    barrierColor: Colors.black54,
    transitionDuration: duration,
    pageBuilder: (dialogCtx, _, __) {
      return _ForwardPickerDialog(
        store: store,
        message: message,
      );
    },
    transitionBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(parent: animation, curve: curve);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _ForwardPickerDialog extends StatefulWidget {
  const _ForwardPickerDialog({
    required this.store,
    required this.message,
  });

  final ChatStore store;
  final ChatMessage message;

  @override
  State<_ForwardPickerDialog> createState() => _ForwardPickerDialogState();
}

class _ForwardPickerDialogState extends State<_ForwardPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final FocusNode _dialogFocus = FocusNode();

  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    _dialogFocus.dispose();
    super.dispose();
  }

  void _forwardTo(int targetPeerId) {
    widget.store.forwardMessage(widget.message, targetPeerId);
    Navigator.of(context).pop();
  }

  String _previewText(ChatMessage msg) {
    if (msg.text.trim().isNotEmpty) {
      return msg.text.replaceAll('\n', ' ').trim();
    }
    if (msg.mediaLabel.isNotEmpty) {
      return msg.mediaLabel;
    }
    if (msg.mediaType != 'none') {
      return msg.mediaType;
    }
    return 'Message';
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Focus(
          focusNode: _dialogFocus,
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.escape) {
              Navigator.of(context).pop();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: ListenableBuilder(
            listenable: widget.store,
            builder: (context, _) {
              final store = widget.store;
              final p = store.palette;
              final config = store.config;
              final fontFamily = ExteraTypography.fontFamily(config.fontMode);
              final surfaceStyle =
                  config.glassSurfaceStyle == GlassSurfaceStyle.solid
                      ? GlassSurfaceStyle.frosted
                      : config.glassSurfaceStyle;
              final outlineStyle =
                  config.glassOutlineStyle == GlassOutlineStyle.hidden
                      ? GlassOutlineStyle.glare
                      : config.glassOutlineStyle;

              final selfId = store.session.selfId;
              final normalized = _query.trim().toLowerCase();
              final showSavedShortcut = selfId != 0 &&
                  (normalized.isEmpty ||
                      'saved messages'.contains(normalized));

              final filteredDialogs = store.dialogs.where((d) {
                if (showSavedShortcut && d.peerId == selfId) {
                  return false;
                }
                if (normalized.isEmpty) {
                  return true;
                }
                return d.title.toLowerCase().contains(normalized);
              }).toList(growable: false);

              final totalCount =
                  filteredDialogs.length + (showSavedShortcut ? 1 : 0);

              return SelectionContainer.disabled(
                child: GlassSurface(
                  palette: p,
                  baseColor: p.elevatedBg,
                  surfaceStyle: surfaceStyle,
                  outlineStyle: outlineStyle,
                  borderRadius: BorderRadius.circular(24),
                  width: 400,
                  height: 520,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          SolarIcon('forward', size: 18, color: p.accent),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              'Forward Message',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          _CloseDialogButton(
                            palette: p,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _previewText(widget.message),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        height: 36,
                        decoration: BoxDecoration(
                          color: p.searchBg.withValues(alpha: 0.84),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: <Widget>[
                            SolarIcon(
                              'search',
                              size: 16,
                              color: p.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                focusNode: _searchFocus,
                                onChanged: (val) =>
                                    setState(() => _query = val),
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.5,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                                cursorColor: p.accent,
                                decoration: InputDecoration(
                                  isCollapsed: true,
                                  border: InputBorder.none,
                                  hintText: 'Search chats',
                                  hintStyle: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 13.5,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            ),
                            if (_query.isNotEmpty)
                              MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                  child: SolarIcon(
                                    'close',
                                    size: 15,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: totalCount == 0
                            ? Center(
                                child: Text(
                                  normalized.isEmpty
                                      ? 'No chats available'
                                      : 'No matching chats',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 13,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                itemCount: totalCount,
                                itemBuilder: (context, index) {
                                  if (showSavedShortcut && index == 0) {
                                    return _SavedMessagesRow(
                                      palette: p,
                                      config: config,
                                      fontFamily: fontFamily,
                                      onTap: () => _forwardTo(selfId),
                                    );
                                  }
                                  final dialogIndex =
                                      showSavedShortcut ? index - 1 : index;
                                  final dialog = filteredDialogs[dialogIndex];
                                  return _ForwardDialogRow(
                                    key: ValueKey<int>(dialog.peerId),
                                    store: store,
                                    dialog: dialog,
                                    palette: p,
                                    config: config,
                                    fontFamily: fontFamily,
                                    onTap: () => _forwardTo(dialog.peerId),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CloseDialogButton extends StatefulWidget {
  const _CloseDialogButton({
    required this.palette,
    required this.onTap,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_CloseDialogButton> createState() => _CloseDialogButtonState();
}

class _CloseDialogButtonState extends State<_CloseDialogButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: 'Close (Esc)',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              'close',
              size: 16,
              color: _hovered ? p.textPrimary : p.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _SavedMessagesRow extends StatefulWidget {
  const _SavedMessagesRow({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_SavedMessagesRow> createState() => _SavedMessagesRowState();
}

class _SavedMessagesRowState extends State<_SavedMessagesRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final corners = widget.config.avatarCorners;
    final radius = corners >= 28.0 ? 20.0 : (corners.clamp(0.0, 28.0) * 40.0 / 56.0);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(radius),
                ),
                alignment: Alignment.center,
                child: const SolarIcon(
                  'saved',
                  size: 20,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Saved Messages',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Personal cloud storage',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              SolarIcon(
                'forward',
                size: 16,
                color: _hovered ? p.accent : p.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ForwardDialogRow extends StatefulWidget {
  const _ForwardDialogRow({
    super.key,
    required this.store,
    required this.dialog,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final DialogItem dialog;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_ForwardDialogRow> createState() => _ForwardDialogRowState();
}

class _ForwardDialogRowState extends State<_ForwardDialogRow> {
  bool _hovered = false;

  String _subtitleFor(DialogItem d) {
    if (d.lastPreview.isNotEmpty) {
      return d.lastPreview.replaceAll('\n', ' ');
    }
    switch (d.peerKind) {
      case 'channel':
        return 'Channel';
      case 'group':
        return 'Group';
      case 'bot':
        return 'Bot';
      default:
        return 'Private chat';
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dialog;
    final p = widget.palette;
    final badgeBg = d.isMuted ? p.mutedBadge : p.unreadBadge;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 40,
                colorIndex: d.colorIndex,
                initials: d.initials,
                store: widget.store,
                peerId: d.peerId,
                hasAvatar: d.hasAvatar,
                avatarCorners: widget.config.avatarCorners,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            d.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (d.isVerified) ...<Widget>[
                          const SizedBox(width: 4),
                          SolarIcon('verified', size: 14, color: p.accent),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _subtitleFor(d),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              if (d.unreadCount > 0) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 22),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${d.unreadCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ] else if (d.isMuted) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: p.mutedBadge.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Muted',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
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
