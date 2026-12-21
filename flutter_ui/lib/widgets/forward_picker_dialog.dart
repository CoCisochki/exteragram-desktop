import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

Future<void> showForwardPickerDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage message, {
  List<ChatMessage>? extraMessages,
  VoidCallback? onForwarded,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close forward dialog',
    barrierColor: Colors.black54,
    builder: (dialogCtx) => _ForwardPickerDialog(
      store: store,
      message: message,
      extraMessages: extraMessages,
      onForwarded: onForwarded,
    ),
  );
}

class _ForwardCandidate {
  const _ForwardCandidate({
    required this.peerId,
    required this.title,
    required this.subtitle,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.isVerified,
    this.isForum = false,
    this.unreadCount = 0,
    this.isMuted = false,
  });

  final int peerId;
  final String title;
  final String subtitle;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isVerified;
  final bool isForum;
  final int unreadCount;
  final bool isMuted;
}

class _ForwardPickerDialog extends StatefulWidget {
  const _ForwardPickerDialog({
    required this.store,
    required this.message,
    this.extraMessages,
    this.onForwarded,
  });

  final ChatStore store;
  final ChatMessage message;
  final List<ChatMessage>? extraMessages;
  final VoidCallback? onForwarded;

  @override
  State<_ForwardPickerDialog> createState() => _ForwardPickerDialogState();
}

class _ForwardPickerDialogState extends State<_ForwardPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final FocusNode _dialogFocus = FocusNode();

  final Set<int> _selectedPeerIds = <int>{};
  final Map<int, int> _selectedTopicByPeer = <int, int>{};
  final Set<int> _requestedForumTopics = <int>{};
  String _query = '';
  bool _hideSender = false;
  bool _hideCaptions = false;

  @override
  void initState() {
    super.initState();
    widget.store.loadContacts();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _commentController.dispose();
    _searchFocus.dispose();
    _dialogFocus.dispose();
    super.dispose();
  }

  List<ChatMessage> _resolvedMessages() {
    final extra = widget.extraMessages;
    if (extra == null || extra.isEmpty) {
      return <ChatMessage>[widget.message];
    }
    final seen = <String>{};
    final out = <ChatMessage>[];
    void addMsg(ChatMessage m) {
      final key = '${m.peerId}:${m.msgId}';
      if (seen.add(key)) {
        out.add(m);
      }
    }

    for (final m in extra) {
      addMsg(m);
    }
    addMsg(widget.message);
    return out;
  }

  void _toggleRecipient(_ForwardCandidate candidate) {
    final peerId = candidate.peerId;
    if (peerId == 0) {
      return;
    }
    setState(() {
      if (!_selectedPeerIds.add(peerId)) {
        _selectedPeerIds.remove(peerId);
        _selectedTopicByPeer.remove(peerId);
      } else if (candidate.isForum && _requestedForumTopics.add(peerId)) {
        widget.store.bridge.loadForumTopics(peerId);
      }
    });
  }

  void _toggleRawRecipient(int peerId) {
    if (peerId == 0) {
      return;
    }
    setState(() {
      if (!_selectedPeerIds.add(peerId)) {
        _selectedPeerIds.remove(peerId);
      }
    });
  }

  void _sendSelected() {
    if (_selectedPeerIds.isEmpty) {
      return;
    }
    final msgs = _resolvedMessages();
    final comment = _commentController.text.trim();
    final grouped = <int, List<int>>{};
    for (final m in msgs) {
      if (m.peerId != 0 && m.msgId != 0) {
        grouped.putIfAbsent(m.peerId, () => <int>[]).add(m.msgId);
      }
    }
    for (final toPeerId in _selectedPeerIds) {
      for (final entry in grouped.entries) {
        widget.store.forwardMessagesBatch(
          entry.key,
          entry.value,
          toPeerId,
          hideSender: _hideSender,
          comment: comment,
        );
      }
    }
    widget.onForwarded?.call();
    Navigator.of(context).pop();
  }

  String _previewText(List<ChatMessage> msgs) {
    if (msgs.length > 1) {
      return 'Forwarding ${msgs.length} messages';
    }
    final msg = msgs.first;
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

  static String _subtitleForKind(String peerKind) {
    switch (peerKind) {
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

  List<_ForwardCandidate> _collectCandidates(
    ChatStore store,
    int selfId,
    bool skipSelfFromList,
    String normalized,
  ) {
    final seen = <int>{};
    final out = <_ForwardCandidate>[];

    void addCandidate(_ForwardCandidate c) {
      if (c.peerId == 0) {
        return;
      }
      if (skipSelfFromList && c.peerId == selfId) {
        return;
      }
      if (!seen.add(c.peerId)) {
        return;
      }
      out.add(c);
    }

    for (final d in store.dialogs) {
      if (normalized.isNotEmpty &&
          !d.title.toLowerCase().contains(normalized)) {
        continue;
      }
      addCandidate(
        _ForwardCandidate(
          peerId: d.peerId,
          title: d.title,
          subtitle: d.lastPreview.isNotEmpty
              ? d.lastPreview.replaceAll('\n', ' ')
              : _subtitleForKind(d.peerKind),
          colorIndex: d.colorIndex,
          initials: d.initials,
          hasAvatar: d.hasAvatar,
          isVerified: d.isVerified,
          isForum: d.isForum,
          unreadCount: d.unreadCount,
          isMuted: d.isMuted,
        ),
      );
    }

    for (final c in store.contacts) {
      if (normalized.isNotEmpty) {
        final matchName = c.name.toLowerCase().contains(normalized);
        final matchUser = c.username.toLowerCase().contains(normalized);
        if (!matchName && !matchUser) {
          continue;
        }
      }
      addCandidate(
        _ForwardCandidate(
          peerId: c.peerId,
          title: c.name,
          subtitle: c.username.isNotEmpty
              ? '@${c.username.replaceFirst(RegExp(r'^@+'), '')}'
              : (c.onlineText.isNotEmpty ? c.onlineText : 'Contact'),
          colorIndex: c.colorIndex,
          initials: c.initials,
          hasAvatar: c.hasAvatar,
          isVerified: false,
        ),
      );
    }

    if (normalized.length >= 2) {
      for (final g in store.globalSearchResults) {
        addCandidate(
          _ForwardCandidate(
            peerId: g.peerId,
            title: g.title,
            subtitle: g.username.isNotEmpty
                ? '@${g.username.replaceFirst(RegExp(r'^@+'), '')}'
                : _subtitleForKind(g.peerKind),
            colorIndex: g.colorIndex,
            initials: g.initials,
            hasAvatar: g.hasAvatar,
            isVerified: g.isVerified,
          ),
        );
      }
    }

    return out;
  }

  @override
  Widget build(BuildContext context) {
    final msgs = _resolvedMessages();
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

              final candidates = _collectCandidates(
                store,
                selfId,
                showSavedShortcut,
                normalized,
              );
              final totalCount =
                  candidates.length + (showSavedShortcut ? 1 : 0);

              final screen = MediaQuery.sizeOf(context);
              final dialogW =
                  math.min(420.0, math.max(280.0, screen.width - 32.0));
              final dialogH =
                  math.min(600.0, math.max(360.0, screen.height * 0.85));
              final selectedForumPeers = candidates
                  .where(
                    (c) => c.isForum && _selectedPeerIds.contains(c.peerId),
                  )
                  .toList(growable: false);

              return SelectionContainer.disabled(
                child: GlassSurface(
                  palette: p,
                  baseColor: p.elevatedBg,
                  surfaceStyle: surfaceStyle,
                  outlineStyle: outlineStyle,
                  borderRadius: BorderRadius.circular(24),
                  width: dialogW,
                  height: dialogH,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          SolarIcon('forward', size: 18, color: p.accent),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              msgs.length > 1
                                  ? 'Forward ${msgs.length} Messages'
                                  : 'Forward Message',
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
                          if (_selectedPeerIds.isNotEmpty) ...<Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: p.accentSoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${_selectedPeerIds.length} selected',
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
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
                          _previewText(msgs),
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
                              child: Stack(
                                alignment: Alignment.centerLeft,
                                children: <Widget>[
                                  if (_query.isEmpty)
                                    IgnorePointer(
                                      child: Text(
                                        'Search all chats & contacts',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 13.5,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ),
                                  EditableText(
                                    controller: _searchController,
                                    focusNode: _searchFocus,
                                    onChanged: (val) {
                                      setState(() => _query = val);
                                      store.searchGlobalDebounced(val);
                                    },
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13.5,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                    cursorColor: p.accent,
                                    backgroundCursorColor: p.searchBg,
                                  ),
                                ],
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
                                    store.searchGlobalDebounced('');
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
                      const SizedBox(height: 8),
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
                                      selected:
                                          _selectedPeerIds.contains(selfId),
                                      onTap: () => _toggleRawRecipient(selfId),
                                    );
                                  }
                                  final candidateIndex =
                                      showSavedShortcut ? index - 1 : index;
                                  final candidate = candidates[candidateIndex];
                                  return _ForwardDialogRow(
                                    key: ValueKey<int>(candidate.peerId),
                                    store: store,
                                    candidate: candidate,
                                    palette: p,
                                    config: config,
                                    fontFamily: fontFamily,
                                    selected: _selectedPeerIds
                                        .contains(candidate.peerId),
                                    onTap: () => _toggleRecipient(candidate),
                                  );
                                },
                              ),
                      ),
                      if (selectedForumPeers.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 6),
                        for (final forum in selectedForumPeers)
                          _ForumTopicChooser(
                            forum: forum,
                            topics: store.forumTopicsFor(forum.peerId),
                            selectedTopicRootId:
                                _selectedTopicByPeer[forum.peerId] ?? 0,
                            palette: p,
                            fontFamily: fontFamily,
                            onSelectTopic: (rootId) {
                              setState(() {
                                _selectedTopicByPeer[forum.peerId] = rootId;
                              });
                            },
                          ),
                      ],
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: p.isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : Colors.black.withValues(alpha: 0.035),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                SolarIcon(
                                  'eye_off',
                                  size: 16,
                                  color: p.iconSecondary,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    'Hide sender name',
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13.0,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                                ExteraM3Switch(
                                  palette: p,
                                  value: _hideSender,
                                  md3: config.md3Controls,
                                  transitionMode: config.transitionMode,
                                  onChanged: (v) =>
                                      setState(() => _hideSender = v),
                                ),
                              ],
                            ),
                            Container(
                              height: 0.75,
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              color: p.divider.withValues(alpha: 0.45),
                            ),
                            Row(
                              children: <Widget>[
                                SolarIcon(
                                  'edit',
                                  size: 16,
                                  color: p.iconSecondary,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        'Hide captions',
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 13.0,
                                          fontWeight: FontWeight.w500,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                      if (_hideCaptions)
                                        Text(
                                          'Applied once native bridge supports drop captions',
                                          style: TextStyle(
                                            color: p.textMuted,
                                            fontSize: 10.6,
                                            fontFamily: fontFamily,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                ExteraM3Switch(
                                  palette: p,
                                  value: _hideCaptions,
                                  md3: config.md3Controls,
                                  transitionMode: config.transitionMode,
                                  onChanged: (v) =>
                                      setState(() => _hideCaptions = v),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      ExteraTextField(
                        controller: _commentController,
                        palette: p,
                        fontFamily: fontFamily,
                        hintText: 'Add a comment (optional)',
                        prefixIcon: 'mini_quote',
                        onSubmitted: (_) {
                          if (_selectedPeerIds.isNotEmpty) {
                            _sendSelected();
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      ExteraPrimaryButton(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'forward',
                        label: _selectedPeerIds.isEmpty
                            ? 'Select recipients'
                            : (_selectedPeerIds.length == 1
                                ? 'Forward'
                                : 'Forward to ${_selectedPeerIds.length}'),
                        onTap:
                            _selectedPeerIds.isEmpty ? null : _sendSelected,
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

class _SelectionCircle extends StatelessWidget {
  const _SelectionCircle({
    required this.palette,
    required this.selected,
  });

  final ExteraPalette palette;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: selected ? p.accent : Colors.transparent,
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? p.accent : p.textMuted.withValues(alpha: 0.65),
          width: 1.6,
        ),
      ),
      alignment: Alignment.center,
      child: selected
          ? const SolarIcon('check', size: 13, color: Colors.white)
          : null,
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
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final bool selected;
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
    final radius =
        corners >= 28.0 ? 20.0 : (corners.clamp(0.0, 28.0) * 40.0 / 56.0);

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
            color: widget.selected
                ? p.accentSoft
                : (_hovered ? p.hoverRow : Colors.transparent),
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
              const SizedBox(width: 8),
              _SelectionCircle(palette: p, selected: widget.selected),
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
    required this.candidate,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.selected,
    required this.onTap,
  });

  final ChatStore store;
  final _ForwardCandidate candidate;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ForwardDialogRow> createState() => _ForwardDialogRowState();
}

class _ForwardDialogRowState extends State<_ForwardDialogRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.candidate;
    final p = widget.palette;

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
            color: widget.selected
                ? p.accentSoft
                : (_hovered ? p.hoverRow : Colors.transparent),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 40,
                colorIndex: c.colorIndex,
                initials: c.initials,
                store: widget.store,
                peerId: c.peerId,
                hasAvatar: c.hasAvatar,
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
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                c.title,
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (c.isForum) ...<Widget>[
                          const SizedBox(width: 4),
                          SolarIcon(
                            'chat_bubble',
                            size: 12.5,
                            color: p.textMuted,
                          ),
                        ],
                        if (c.isVerified) ...<Widget>[
                          const SizedBox(width: 4),
                          SolarIcon('verified', size: 14, color: p.accent),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      c.subtitle,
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
              if (c.isMuted) ...<Widget>[
                const SizedBox(width: 6),
                SolarIcon('mute', size: 13, color: p.textMuted),
              ],
              const SizedBox(width: 8),
              _SelectionCircle(palette: p, selected: widget.selected),
            ],
          ),
        ),
      ),
    );
  }
}

class _ForumTopicChooser extends StatelessWidget {
  const _ForumTopicChooser({
    required this.forum,
    required this.topics,
    required this.selectedTopicRootId,
    required this.palette,
    required this.fontFamily,
    required this.onSelectTopic,
  });

  final _ForwardCandidate forum;
  final List<ForumTopicItem> topics;
  final int selectedTopicRootId;
  final ExteraPalette palette;
  final String fontFamily;
  final ValueChanged<int> onSelectTopic;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final visible = topics.where((t) => !t.hidden).toList(growable: false);
    final items = visible.isNotEmpty ? visible : topics;

    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: p.accentSoft.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Topic in ${forum.title}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.accent,
              fontSize: 11.4,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(height: 6),
          if (items.isEmpty)
            Text(
              'Loading topics…',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 11.5,
                fontFamily: fontFamily,
              ),
            )
          else
            SizedBox(
              height: 28,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, i) {
                  final topic = items[i];
                  final isSelected = selectedTopicRootId == topic.rootId ||
                      (selectedTopicRootId == 0 && i == 0);
                  final label = topic.title.isEmpty ? 'General' : topic.title;
                  return MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelectTopic(topic.rootId),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected ? p.accent : p.settingsCard,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text.rich(
                          TextSpan(
                            children: buildAppleEmojiSpans(
                              label,
                              style: TextStyle(
                                color: isSelected ? p.onAccent : p.textPrimary,
                                fontSize: 11.8,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
