import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'bubbles/bubble_meta.dart';
import 'extera_m3_controls.dart';
import 'forum_topics_pane.dart';
import 'glass_surface.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

Future<void> showPinnedMessagesSheet(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  List<ChatMessage> fallbackPinned = const <ChatMessage>[],
  ValueChanged<ChatMessage>? onJumpToMessage,
  ValueChanged<ChatMessage>? onUnpinMessage,
  VoidCallback? onUnpinAll,
}) {
  if (peerId != 0) {
    store.loadPinnedMessages(peerId);
  }
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => _PinnedMessagesSheet(
      store: store,
      peerId: peerId,
      fallbackPinned: fallbackPinned,
      onJumpToMessage: onJumpToMessage,
      onUnpinMessage: onUnpinMessage,
      onUnpinAll: onUnpinAll,
    ),
  );
}

class _PinnedMessagesSheet extends StatefulWidget {
  const _PinnedMessagesSheet({
    required this.store,
    required this.peerId,
    required this.fallbackPinned,
    this.onJumpToMessage,
    this.onUnpinMessage,
    this.onUnpinAll,
  });

  final ChatStore store;
  final int peerId;
  final List<ChatMessage> fallbackPinned;
  final ValueChanged<ChatMessage>? onJumpToMessage;
  final ValueChanged<ChatMessage>? onUnpinMessage;
  final VoidCallback? onUnpinAll;

  @override
  State<_PinnedMessagesSheet> createState() => _PinnedMessagesSheetState();
}

class _PinnedMessagesSheetState extends State<_PinnedMessagesSheet> {
  bool _loadingMore = false;
  Timer? _loadMoreTimer;

  ChatStore get store => widget.store;
  int get peerId => widget.peerId;
  List<ChatMessage> get fallbackPinned => widget.fallbackPinned;
  ValueChanged<ChatMessage>? get onJumpToMessage => widget.onJumpToMessage;
  ValueChanged<ChatMessage>? get onUnpinMessage => widget.onUnpinMessage;
  VoidCallback? get onUnpinAll => widget.onUnpinAll;

  @override
  void initState() {
    super.initState();
    final kind = _peerKind();
    if ((kind == 'group' || kind == 'channel') &&
        store.chatAdmin?.peerId != peerId) {
      store.loadChatAdmin(peerId);
    }
    store.messagesTick.addListener(_onMessagesTick);
  }

  @override
  void dispose() {
    _loadMoreTimer?.cancel();
    store.messagesTick.removeListener(_onMessagesTick);
    super.dispose();
  }

  void _onMessagesTick() {
    if (_loadingMore && mounted) {
      _loadMoreTimer?.cancel();
      setState(() => _loadingMore = false);
    }
  }

  String _peerKind() {
    final info = store.peerInfo;
    if (info != null && info.peerId == peerId) {
      return info.peerKind;
    }
    for (final d in store.dialogs) {
      if (d.peerId == peerId) {
        return d.peerKind;
      }
    }
    return '';
  }

  bool _canPinMessages() {
    final kind = _peerKind();
    if (kind != 'group' && kind != 'channel') {
      return true;
    }
    final admin = store.chatAdmin;
    if (admin != null && admin.peerId == peerId) {
      return admin.canEditInfo ||
          admin.canManageAdmins ||
          admin.canBanUsers ||
          admin.canInvite;
    }
    final info = store.peerInfo;
    if (kind == 'channel' && info != null && info.peerId == peerId) {
      return info.canWrite;
    }
    return false;
  }

  void _requestMore() {
    if (_loadingMore || peerId == 0) {
      return;
    }
    setState(() => _loadingMore = true);
    store.loadPinnedMessages(peerId);
    _loadMoreTimer?.cancel();
    _loadMoreTimer = Timer(const Duration(seconds: 2), () {
      if (mounted && _loadingMore) {
        setState(() => _loadingMore = false);
      }
    });
  }

  ({String text, List<MessageEntity> entities}) _previewDataFor(
    ChatMessage msg,
  ) {
    final raw = msg.text;
    if (raw.trim().isNotEmpty) {
      final leading = raw.length - raw.trimLeft().length;
      final trimmed = raw.trimRight().substring(leading);
      final singleLine = trimmed.replaceAll(RegExp(r'[\r\n\t]'), ' ');
      final adjusted = leading == 0
          ? msg.entities
          : msg.entities
              .map(
                (e) => MessageEntity(
                  type: e.type,
                  offset: e.offset - leading,
                  length: e.length,
                  data: e.data,
                ),
              )
              .where(
                (e) => e.offset >= 0 && e.offset + e.length <= singleLine.length,
              )
              .toList(growable: false);
      return (text: singleLine, entities: adjusted);
    }
    return (text: _previewFor(msg), entities: const <MessageEntity>[]);
  }

  String _previewFor(ChatMessage msg) {
    final trimmed = msg.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    if (msg.mediaLabel.isNotEmpty) {
      return msg.mediaLabel;
    }
    return switch (msg.mediaType) {
      'photo' => 'Photo',
      'video' => 'Video',
      'gif' => 'GIF',
      'voice' => 'Voice message',
      'audio' => 'Audio',
      'document' => msg.fileName.isNotEmpty ? msg.fileName : 'File',
      'sticker' ||
      'sticker_webp' ||
      'sticker_tgs' ||
      'sticker_webm' =>
        'Sticker',
      'poll' => msg.poll?.question ?? 'Poll',
      'location' =>
        msg.venueTitle.isNotEmpty ? msg.venueTitle : 'Location',
      'contact' =>
        msg.contactName.isNotEmpty ? msg.contactName : 'Contact',
      _ => 'Message #${msg.msgId}',
    };
  }

  Future<void> _confirmUnpinAll(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    List<ChatMessage> items,
  ) async {
    if (items.isEmpty) {
      return;
    }
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Unpin All Messages',
      message:
          'Unpin ${items.length} ${items.length == 1 ? 'message' : 'messages'} from this chat?',
      confirmLabel: 'Unpin All',
      destructive: true,
    );
    if (!confirmed || !context.mounted) {
      return;
    }
    store.unpinAllMessages(peerId);
    onUnpinAll?.call();
    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final serverPinned = store.pinnedMessagesFor(peerId);
        final items = serverPinned.isNotEmpty ? serverPinned : fallbackPinned;
        final totalCount = store.pinnedTotalCountFor(peerId) > items.length
            ? store.pinnedTotalCountFor(peerId)
            : items.length;
        final canPin = _canPinMessages();
        final hasMore = totalCount > items.length;
        final screen = MediaQuery.sizeOf(context);
        final surfaceStyle =
            config.glassSurfaceStyle == GlassSurfaceStyle.solid
                ? GlassSurfaceStyle.frosted
                : config.glassSurfaceStyle;

        return Material(
          type: MaterialType.transparency,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: GlassSurface(
                palette: p,
                baseColor: p.settingsCanvas,
                surfaceStyle: surfaceStyle,
                outlineStyle: config.glassOutlineStyle,
                borderRadius: BorderRadius.circular(24),
                width: math.min(470.0, math.max(260.0, screen.width - 48)),
                height: math.min(540.0, math.max(280.0, screen.height - 48)),
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 14, 12),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: p.accentSoft,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            alignment: Alignment.center,
                            child: SolarIcon('pin', size: 18, color: p.accent),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Pinned Messages',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                                Text(
                                  '$totalCount ${totalCount == 1 ? 'pinned message' : 'pinned messages'}',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (canPin && items.isNotEmpty) ...<Widget>[
                            ExteraSpringTap(
                              pressScale: 0.95,
                              onTap: () => _confirmUnpinAll(
                                context,
                                p,
                                config,
                                fontFamily,
                                items,
                              ),
                              child: Container(
                                height: 30,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                decoration: BoxDecoration(
                                  color: p.danger.withValues(alpha: 0.13),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  'Unpin All',
                                  style: TextStyle(
                                    color: p.danger,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          _SheetCloseButton(
                            palette: p,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ),
                    Container(height: 1, color: p.divider),
                    Expanded(
                      child: items.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  SolarIcon(
                                    'pin',
                                    size: 30,
                                    color: p.iconSecondary,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'No pinned messages',
                                    style: TextStyle(
                                      color: p.textSecondary,
                                      fontSize: 13.5,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(14),
                              itemCount: items.length + (hasMore ? 1 : 0),
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, idx) {
                                if (idx >= items.length) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.settingsCard,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: Text(
                                            'Showing ${items.length} of $totalCount',
                                            style: TextStyle(
                                              color: p.textSecondary,
                                              fontSize: 12.2,
                                              fontFamily: fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                        ),
                                        if (_loadingMore)
                                          ExteraM3Loader(
                                            color: p.accent,
                                            size: 18,
                                            enabled: config.newLoadingStyle,
                                          )
                                        else
                                          ExteraSpringTap(
                                            pressScale: 0.94,
                                            onTap: _requestMore,
                                            child: Container(
                                              height: 28,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                              ),
                                              decoration: BoxDecoration(
                                                color: p.accentSoft,
                                                borderRadius:
                                                    BorderRadius.circular(9),
                                              ),
                                              alignment: Alignment.center,
                                              child: Text(
                                                'Load More',
                                                style: TextStyle(
                                                  color: p.accent,
                                                  fontSize: 11.8,
                                                  fontWeight: FontWeight.w600,
                                                  fontFamily: fontFamily,
                                                  fontFamilyFallback:
                                                      ExteraTypography
                                                          .fallbackChain,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                }
                                final m = items[idx];
                                final sender = m.fromName.trim().isNotEmpty
                                    ? (config.ayuStreamerMode
                                        ? store.redactForStreamer(
                                            m.fromName,
                                            fallback: 'Sender',
                                          )
                                        : m.fromName)
                                    : (m.isOut ? 'You' : 'Message');
                                final previewData = _previewDataFor(m);
                                return _PinnedMessageRow(
                                  store: store,
                                  message: m,
                                  sender: sender,
                                  preview: previewData.text,
                                  previewEntities: previewData.entities,
                                  timeLabel: formatBubbleTime(
                                    m.date,
                                    config.formatTimeWithSeconds,
                                  ),
                                  palette: p,
                                  fontFamily: fontFamily,
                                  onJump: () {
                                    Navigator.of(context).pop();
                                    if (onJumpToMessage != null) {
                                      onJumpToMessage!(m);
                                    } else {
                                      store.jumpToMessage(m.peerId, m.msgId);
                                    }
                                  },
                                  onUnpin: canPin
                                      ? () {
                                          store.pinMessage(m, unpin: true);
                                          onUnpinMessage?.call(m);
                                        }
                                      : null,
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PinnedMessageRow extends StatelessWidget {
  const _PinnedMessageRow({
    required this.store,
    required this.message,
    required this.sender,
    required this.preview,
    required this.previewEntities,
    required this.timeLabel,
    required this.palette,
    required this.fontFamily,
    required this.onJump,
    required this.onUnpin,
  });

  final ChatStore store;
  final ChatMessage message;
  final String sender;
  final String preview;
  final List<MessageEntity> previewEntities;
  final String timeLabel;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onJump;
  final VoidCallback? onUnpin;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final hasThumb = message.mediaType == 'photo' ||
        message.mediaType == 'video' ||
        message.mediaType == 'gif';
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (hasThumb) ...<Widget>[
            _PinnedRowThumb(store: store, message: message, palette: p),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: ExteraSpringTap(
              pressScale: 0.985,
              onTap: onJump,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          sender,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 12.6,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback:
                                ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      if (timeLabel.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 6),
                        Text(
                          timeLabel,
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 11.2,
                            fontFamily: fontFamily,
                            fontFamilyFallback:
                                ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(
                      children: buildRichPreviewSpans(
                        store: store,
                        text: preview,
                        entities: previewEntities,
                        animate: store.coreSettings
                            .isAnimationEnabled(PowerSavingBits.emojiChat),
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.0,
                          height: 1.2,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
          if (onUnpin != null) ...<Widget>[
            const SizedBox(width: 8),
            Tooltip(
              message: 'Unpin',
              child: ExteraSpringTap(
                pressScale: 0.92,
                onTap: onUnpin,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: p.hoverRow,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon(
                    'unpin',
                    size: 15,
                    color: p.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PinnedRowThumb extends StatelessWidget {
  const _PinnedRowThumb({
    required this.store,
    required this.message,
    required this.palette,
  });

  final ChatStore store;
  final ChatMessage message;
  final ExteraPalette palette;

  @override
  Widget build(BuildContext context) {
    final isPhoto = message.mediaType == 'photo';
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        width: 40,
        height: 40,
        child: ValueListenableBuilder<int>(
          valueListenable: isPhoto
              ? store.photoNotifier(message.peerId, message.msgId)
              : store.docThumbNotifier(message.peerId, message.msgId),
          builder: (context, _, __) {
            final Uint8List? bytes = isPhoto
                ? store.photoFor(message.peerId, message.msgId)
                : store.docThumbFor(message.peerId, message.msgId);
            if (bytes != null) {
              return Image.memory(
                bytes,
                width: 40,
                height: 40,
                cacheWidth: 80,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              );
            }
            return ColoredBox(
              color: palette.hoverRow,
              child: Center(
                child: SolarIcon(
                  isPhoto ? 'photo' : 'video',
                  size: 17,
                  color: palette.iconSecondary,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SheetCloseButton extends StatefulWidget {
  const _SheetCloseButton({
    required this.palette,
    required this.onTap,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_SheetCloseButton> createState() => _SheetCloseButtonState();
}

class _SheetCloseButtonState extends State<_SheetCloseButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: SolarIcon('close', size: 16, color: p.textSecondary),
        ),
      ),
    );
  }
}
