import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/apple_emoji_catalog.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../services/currency_converter_service.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'animated_custom_emoji.dart';
import 'apple_emoji_atlas.dart';
import 'bubbles/bubble_meta.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'paid_reaction_sheet.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'smooth_scroll.dart';
import 'solar_icon.dart';
import 'sticker_pack_preview_modal.dart';

const List<String> _kQuickReactions = <String>[
  '👍',
  '❤️',
  '🔥',
  '😂',
  '😮',
  '😢',
  '🙏',
];

const Set<String> _kDownloadableMediaTypes = <String>{
  'photo',
  'video',
  'video_note',
  'round',
  'gif',
  'voice',
  'audio',
  'file',
  'document',
  'sticker',
  'sticker_webp',
  'sticker_tgs',
  'sticker_webm',
};

class ChatViewActionScope extends InheritedWidget {
  const ChatViewActionScope({
    super.key,
    this.onMessagePinned,
    this.onMessageUnpinned,
    this.isMessagePinned,
    this.onSelectMessage,
    this.onQuoteMessage,
    required super.child,
  });

  final ValueChanged<ChatMessage>? onMessagePinned;
  final ValueChanged<ChatMessage>? onMessageUnpinned;
  final bool Function(ChatMessage)? isMessagePinned;
  final ValueChanged<ChatMessage>? onSelectMessage;
  final void Function(ChatMessage message, String quote)? onQuoteMessage;

  static ChatViewActionScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ChatViewActionScope>();
  }

  @override
  bool updateShouldNotify(covariant ChatViewActionScope oldWidget) {
    return oldWidget.onMessagePinned != onMessagePinned ||
        oldWidget.onMessageUnpinned != onMessageUnpinned ||
        oldWidget.isMessagePinned != isMessagePinned ||
        oldWidget.onSelectMessage != onSelectMessage ||
        oldWidget.onQuoteMessage != onQuoteMessage;
  }
}

String? _resolveMessageLink(ChatStore store, ChatMessage message) {
  if (message.msgId <= 0 || message.msgId >= 0x40000000 || message.peerId == 0) {
    return null;
  }
  final info = store.peerInfo;
  if (info != null && info.peerId == message.peerId) {
    if (info.username.isNotEmpty) {
      return 'https://t.me/${info.username}/${message.msgId}';
    }
    if (info.peerKind == 'channel' || info.botApiId.startsWith('-100')) {
      return 'https://t.me/c/${info.bareId}/${message.msgId}';
    }
    return null;
  }
  for (final d in store.dialogs) {
    if (d.peerId == message.peerId && d.peerKind == 'channel') {
      final bare = message.peerId & 0xFFFFFFFF;
      if (bare != 0) {
        return 'https://t.me/c/$bare/${message.msgId}';
      }
    }
  }
  return null;
}

Future<void> _copyMessageImage(ChatStore store, ChatMessage message) async {
  Uint8List? bytes = store.photoFor(message.peerId, message.msgId);
  String path = message.localFilePath.trim();
  if (bytes == null && path.isNotEmpty) {
    try {
      final f = File(path);
      if (await f.exists()) {
        bytes = await f.readAsBytes();
      }
    } on Object {
      // Fallback below.
    }
  }
  if (bytes == null && path.isEmpty) {
    store.bridge.requestPhoto(message.peerId, message.msgId, fullSize: true);
    store.showToast('Loading image…');
    return;
  }
  if (path.isEmpty && bytes != null) {
    try {
      final tmp = File(
        '${Directory.systemTemp.path}/exteragram_copy_${message.peerId}_${message.msgId}.png',
      );
      await tmp.writeAsBytes(bytes, flush: true);
      path = tmp.path;
    } on Object {
      path = '';
    }
  }
  if (Platform.isLinux && path.isNotEmpty) {
    try {
      final mime = path.toLowerCase().endsWith('.jpg') ||
              path.toLowerCase().endsWith('.jpeg')
          ? 'image/jpeg'
          : 'image/png';
      final wl = await Process.run(
        'sh',
        <String>[
          '-c',
          'command -v wl-copy >/dev/null 2>&1 && wl-copy --type "$mime" < "\$1" || (command -v xclip >/dev/null 2>&1 && xclip -selection clipboard -t "$mime" -i "\$1")',
          'sh',
          path,
        ],
      );
      if (wl.exitCode == 0) {
        store.showToast('Image copied to clipboard');
        return;
      }
    } on Object {
      // Fallback to path copy.
    }
  }
  if (path.isNotEmpty) {
    await Clipboard.setData(ClipboardData(text: path));
    store.showToast('Image path copied');
  }
}

Future<void> showMessageContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required Rect? bubbleRect,
  required Widget bubblePreview,
  required ChatMessage message,
  required ChatStore store,
  required VoidCallback onReply,
  VoidCallback? onEdit,
  VoidCallback? onForward,
  VoidCallback? onPin,
  ValueChanged<String>? onReact,
  VoidCallback? onTranslate,
  VoidCallback? onEditHistory,
  VoidCallback? onSaveToDownloads,
  VoidCallback? onSelect,
  String? selectedText,
  ValueChanged<String>? onQuote,
}) {
  final scope = ChatViewActionScope.maybeOf(context);
  final config = store.config;
  final palette = store.palette;
  final hasText = message.text.isNotEmpty;
  final selected = (selectedText ?? '').trim();
  final isElevated = config.elevatedMessageMenu && bubbleRect != null;
  final isPinned = (scope?.isMessagePinned?.call(message) ?? false) ||
      store
          .pinnedMessagesFor(
            message.peerId,
            topicRootId: message.topicRootId,
          )
          .any((m) => m.msgId == message.msgId);

  String resolveQuoteSnippet() {
    if (selected.isNotEmpty) {
      return selected.length > 220 ? selected.substring(0, 220) : selected;
    }
    final firstLine = message.text
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => message.text.trim());
    return firstLine.length > 140 ? firstLine.substring(0, 140) : firstLine;
  }

  final effectiveQuote = hasText
      ? (onQuote != null
          ? () => onQuote(resolveQuoteSnippet())
          : (scope?.onQuoteMessage != null
              ? () => scope!.onQuoteMessage!(message, resolveQuoteSnippet())
              : null))
      : null;

  final effectivePin = onPin == null
      ? null
      : () {
          if (isPinned) {
            store.pinMessage(message, unpin: true);
            scope?.onMessageUnpinned?.call(message);
          } else {
            onPin();
            scope?.onMessagePinned?.call(message);
          }
        };
  final effectiveSave = onSaveToDownloads ??
      (_kDownloadableMediaTypes.contains(message.mediaType)
          ? () {
              store.saveMediaToDownloads(message);
              store.showToast('Saving to Downloads…');
            }
          : null);
  final effectiveSelect = onSelect ??
      (scope?.onSelectMessage != null
          ? () => scope!.onSelectMessage!(message)
          : null);
  final messageLink = _resolveMessageLink(store, message);
  final canCopyImage = message.mediaType == 'photo' ||
      (message.localFilePath.isNotEmpty &&
          (message.localFilePath.toLowerCase().endsWith('.png') ||
              message.localFilePath.toLowerCase().endsWith('.jpg') ||
              message.localFilePath.toLowerCase().endsWith('.jpeg') ||
              message.localFilePath.toLowerCase().endsWith('.webp')));
  final canReport =
      !message.isOut && message.peerId != store.session.selfId;

  final duration = Material3Tokens.durationFor(
    config.transitionMode,
    springMs: 240,
    standardMs: 150,
  );

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss message menu',
    barrierColor: Colors.transparent,
    transitionDuration: duration,
    pageBuilder: (dialogCtx, _, __) {
      return _MessageContextMenuOverlay(
        dialogContext: dialogCtx,
        parentContext: context,
        globalPosition: globalPosition,
        bubbleRect: bubbleRect,
        bubblePreview: bubblePreview,
        message: message,
        store: store,
        palette: palette,
        hasText: hasText,
        hasSelection: selected.isNotEmpty,
        isPinned: isPinned,
        isElevated: isElevated,
        menuStyle: config.messageMenuStyle,
        glassSurfaceStyle: config.glassSurfaceStyle,
        glassOutlineStyle: config.glassOutlineStyle,
        transitionMode: config.transitionMode,
        groupMenu: config.groupMessageMenu,
        fontFamily: ExteraTypography.fontFamily(config.fontMode),
        onReply: onReply,
        onQuote: effectiveQuote,
        onCopy: () {
          if (selected.isNotEmpty) {
            Clipboard.setData(ClipboardData(text: selected));
            store.showToast('Copied selection');
          } else {
            Clipboard.setData(ClipboardData(text: message.text));
            store.showToast('Copied to clipboard');
          }
        },
        onCopyImage: canCopyImage
            ? () => _copyMessageImage(store, message)
            : null,
        onCopyLink: messageLink != null
            ? () {
                Clipboard.setData(ClipboardData(text: messageLink));
                store.showToast('Message link copied');
              }
            : null,
        onEdit: onEdit,
        onForward: onForward,
        onPin: effectivePin,
        onReact: onReact,
        onTranslate: onTranslate,
        onEditHistory: onEditHistory,
        onSaveToDownloads: effectiveSave,
        onSelect: effectiveSelect,
        onDetails: () => _showMessageDetailsDialog(context, store, message),
        onReport: canReport
            ? () => _showReportMessageDialog(
                  context,
                  store,
                  message,
                  messageLink,
                )
            : null,
        onDelete: () =>
            showDeleteMessageConfirmDialog(context, store, message),
      );
    },
    transitionBuilder: (dialogCtx, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: animation,
        child: child,
      );
    },
  );
}

const Set<String> _kSaveAsMediaTypes = <String>{
  'photo',
  'video',
  'video_note',
  'round',
  'gif',
  'voice',
  'audio',
  'file',
  'document',
};

String _suggestContextSaveFilename(ChatMessage msg) {
  if (msg.fileName.trim().isNotEmpty) {
    return msg.fileName.trim();
  }
  switch (msg.mediaType) {
    case 'photo':
      return 'photo_${msg.msgId}.jpg';
    case 'video':
    case 'video_note':
    case 'round':
      return 'video_${msg.msgId}.mp4';
    case 'gif':
      return 'animation_${msg.msgId}.mp4';
    case 'voice':
      return 'voice_${msg.msgId}.ogg';
    case 'audio':
      return 'audio_${msg.msgId}.mp3';
    default:
      return 'file_${msg.msgId}';
  }
}

void _saveMediaAsWithPicker(ChatStore store, ChatMessage msg) {
  if (msg.peerId == 0 || msg.msgId <= 0) {
    return;
  }
  final reqId = DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;
  late final VoidCallback listener;
  Timer? timeout;
  listener = () {
    final payload = store.savePathPickedNotifier.value;
    if (payload == null) {
      return;
    }
    final pickedId = (payload['requestId'] as num?)?.toInt() ?? -1;
    if (pickedId != reqId) {
      return;
    }
    store.savePathPickedNotifier.removeListener(listener);
    timeout?.cancel();
    final destPath = (payload['path'] as String? ?? '').trim();
    if (destPath.isNotEmpty) {
      store.saveMediaToPath(msg.peerId, msg.msgId, destPath);
    }
  };
  timeout = Timer(const Duration(minutes: 5), () {
    store.savePathPickedNotifier.removeListener(listener);
  });
  store.savePathPickedNotifier.addListener(listener);
  store.pickSavePath(reqId, suggestedName: _suggestContextSaveFilename(msg));
}

Future<void> _showSeenByDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage msg,
) async {
  store.loadReadParticipants(msg.peerId, msg.msgId);
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  try {
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogCtx) {
        return ExteraDialogShell(
          palette: p,
          config: cfg,
          fontFamily: ff,
          title: 'Seen By',
          width: 340,
          maxHeight: 420,
          child: ValueListenableBuilder<int>(
            valueListenable: store.messagesTick,
            builder: (context, _, __) {
              if (store.readParticipantsLoading) {
                return SizedBox(
                  height: 120,
                  child: Center(
                    child: ExteraM3Loader(color: p.accent, size: 28),
                  ),
                );
              }
              final readers = store.readParticipants;
              if (readers.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
                  child: Text(
                    'No read receipts available',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                );
              }
              return ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                itemCount: readers.length,
                separatorBuilder: (_, __) => Padding(
                  padding: const EdgeInsets.only(left: 44),
                  child: SizedBox(
                    height: 1,
                    child: ColoredBox(
                      color: p.divider.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                itemBuilder: (context, idx) {
                  final r = readers[idx];
                  final name = r.name.trim().isNotEmpty ? r.name.trim() : 'User';
                  final initials = name
                      .split(RegExp(r'\s+'))
                      .where((s) => s.isNotEmpty)
                      .take(2)
                      .map((s) => s[0].toUpperCase())
                      .join();
                  final readTime = r.date > 0
                      ? formatBubbleTime(r.date, cfg.formatTimeWithSeconds)
                      : '';
                  return ExteraSpringTap(
                    pressScale: 0.985,
                    onTap: r.peerId != 0
                        ? () {
                            final hostContext =
                                Navigator.of(dialogCtx).context;
                            Navigator.of(dialogCtx).pop();
                            showPeerProfileModal(
                              hostContext,
                              store,
                              peerId: r.peerId,
                            );
                          }
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: <Widget>[
                          PeerAvatar(
                            size: 32,
                            colorIndex: r.peerId,
                            initials: initials.isNotEmpty ? initials : '?',
                            avatarCorners: cfg.avatarCorners,
                            store: store,
                            peerId: r.peerId,
                            hasAvatar: r.peerId != 0,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          if (readTime.isNotEmpty) ...<Widget>[
                            const SizedBox(width: 8),
                            Text(
                              readTime,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.5,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  } finally {
    store.clearReadParticipants();
  }
}

class _MessageContextMenuOverlay extends StatefulWidget {
  const _MessageContextMenuOverlay({
    required this.dialogContext,
    required this.parentContext,
    required this.globalPosition,
    required this.bubbleRect,
    required this.bubblePreview,
    required this.message,
    required this.store,
    required this.palette,
    required this.hasText,
    this.hasSelection = false,
    required this.isPinned,
    required this.isElevated,
    required this.menuStyle,
    required this.glassSurfaceStyle,
    required this.glassOutlineStyle,
    required this.transitionMode,
    required this.groupMenu,
    required this.fontFamily,
    required this.onReply,
    this.onQuote,
    required this.onCopy,
    this.onCopyImage,
    this.onCopyLink,
    required this.onEdit,
    required this.onForward,
    required this.onPin,
    required this.onReact,
    required this.onTranslate,
    required this.onEditHistory,
    required this.onSaveToDownloads,
    required this.onSelect,
    required this.onDetails,
    this.onReport,
    required this.onDelete,
  });

  final BuildContext dialogContext;
  final BuildContext parentContext;
  final Offset globalPosition;
  final Rect? bubbleRect;
  final Widget bubblePreview;
  final ChatMessage message;
  final ChatStore store;
  final ExteraPalette palette;
  final bool hasText;
  final bool hasSelection;
  final bool isPinned;
  final bool isElevated;
  final MessageMenuStyle menuStyle;
  final GlassSurfaceStyle glassSurfaceStyle;
  final GlassOutlineStyle glassOutlineStyle;
  final TransitionMode transitionMode;
  final bool groupMenu;
  final String fontFamily;
  final VoidCallback onReply;
  final VoidCallback? onQuote;
  final VoidCallback onCopy;
  final VoidCallback? onCopyImage;
  final VoidCallback? onCopyLink;
  final VoidCallback? onEdit;
  final VoidCallback? onForward;
  final VoidCallback? onPin;
  final ValueChanged<String>? onReact;
  final VoidCallback? onTranslate;
  final VoidCallback? onEditHistory;
  final VoidCallback? onSaveToDownloads;
  final VoidCallback? onSelect;
  final VoidCallback onDetails;
  final VoidCallback? onReport;
  final VoidCallback onDelete;

  @override
  State<_MessageContextMenuOverlay> createState() =>
      _MessageContextMenuOverlayState();
}

class _MessageContextMenuOverlayState extends State<_MessageContextMenuOverlay>
    with SingleTickerProviderStateMixin {
  static const double _menuWidth = 268.0;
  static const double _capsuleHeight = 44.0;
  static const double _expandedGridHeight = 216.0;
  static const double _capsuleGap = 8.0;
  static const double _rowHeight = 38.0;
  static const double _margin = 14.0;

  late final AnimationController _entryController;
  final FocusNode _focusNode = FocusNode();
  bool _reactionsExpanded = false;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (ExteraMotion.animationsEnabled(context)) {
        _entryController.forward();
      } else {
        _entryController.value = 1.0;
      }
    });
  }

  @override
  void dispose() {
    _entryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _closeAndRun(VoidCallback? action) {
    Navigator.of(widget.dialogContext).pop();
    action?.call();
  }

  GlassSurfaceStyle get _effectiveSurfaceStyle {
    return switch (widget.menuStyle) {
      MessageMenuStyle.defaultSolid => GlassSurfaceStyle.solid,
      MessageMenuStyle.frosted => GlassSurfaceStyle.frosted,
      MessageMenuStyle.glass =>
        widget.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : widget.glassSurfaceStyle,
    };
  }

  GlassOutlineStyle get _effectiveOutlineStyle {
    if (widget.menuStyle != MessageMenuStyle.glass) {
      return GlassOutlineStyle.hidden;
    }
    return widget.glassOutlineStyle == GlassOutlineStyle.solid
        ? GlassOutlineStyle.glare
        : widget.glassOutlineStyle;
  }

  int _resolveStickerDocId() {
    final msg = widget.message;
    if (!msg.isSticker) {
      return 0;
    }
    if (msg.docId != 0) {
      return msg.docId;
    }
    if (msg.stickerSetId == 0) {
      return 0;
    }
    final emojiHint = msg.mediaLabel.startsWith('Sticker ')
        ? msg.mediaLabel.substring(8).trim()
        : (msg.mediaLabel == 'Sticker' ? '' : msg.mediaLabel.trim());
    for (final s in widget.store.favedStickers) {
      if (s.setId == msg.stickerSetId &&
          (emojiHint.isEmpty || s.emoji == emojiHint)) {
        return s.docId;
      }
    }
    for (final set in widget.store.stickerSets) {
      if (set.id == msg.stickerSetId) {
        if (set.stickers.length == 1) {
          return set.stickers.first.docId;
        }
        if (emojiHint.isNotEmpty) {
          final matches = set.stickers
              .where((s) => s.emoji == emojiHint)
              .toList(growable: false);
          if (matches.length == 1) {
            return matches.first.docId;
          }
        }
      }
    }
    final preview = widget.store.stickerSetPreview;
    if (preview != null && preview.setId == msg.stickerSetId) {
      if (preview.stickers.length == 1) {
        return preview.stickers.first.docId;
      }
      if (emojiHint.isNotEmpty) {
        final matches = preview.stickers
            .where((s) => s.emoji == emojiHint)
            .toList(growable: false);
        if (matches.length == 1) {
          return matches.first.docId;
        }
      }
    }
    return 0;
  }

  List<_MenuActionSpec> _buildPrimarySpecs() {
    final p = widget.palette;
    final grouped = widget.groupMenu;
    final msg = widget.message;
    final hasPackInfo = msg.isSticker &&
        (msg.stickerSetId != 0 || msg.stickerSetShortName.isNotEmpty);
    final stickerDocId = _resolveStickerDocId();
    final isStickerFaved = stickerDocId != 0 &&
        widget.store.favedStickers.any((s) => s.docId == stickerDocId);
    final peerKind = widget.store.profileFor(msg.peerId)?.peerKind ??
        (widget.store.peerInfo?.peerId == msg.peerId
            ? widget.store.peerInfo?.peerKind
            : null);
    final showSeenBy = msg.msgId > 0 &&
        !msg.isDeletedLocally &&
        !msg.isService &&
        msg.isOut &&
        peerKind == 'group';
    final isGif = msg.mediaType == 'gif' && msg.docId != 0;
    final isGifSaved =
        isGif && widget.store.savedGifs.any((g) => g.docId == msg.docId);
    final canSaveAs =
        !msg.isDeletedLocally && _kSaveAsMediaTypes.contains(msg.mediaType);

    return <_MenuActionSpec>[
      if (showSeenBy)
        _MenuActionSpec(
          icon: 'eye',
          label: 'Seen By',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(
            () => _showSeenByDialog(widget.parentContext, widget.store, msg),
          ),
        ),
      if (!msg.isOut && msg.msgId > 0 && msg.peerId != 0 && !msg.isDeletedLocally)
        _MenuActionSpec(
          icon: 'check_double',
          label: 'Read Message',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(
            () => widget.store.markReadUpTo(msg.peerId, msg.msgId),
          ),
        ),
      if (hasPackInfo)
        _MenuActionSpec(
          icon: 'sticker',
          label: 'View Sticker Pack',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(
            () => showStickerPackPreviewModal(
              widget.parentContext,
              widget.store,
              setId: msg.stickerSetId,
              accessHash: msg.stickerSetAccessHash,
              shortName: msg.stickerSetShortName,
            ),
          ),
        ),
      if (stickerDocId != 0)
        _MenuActionSpec(
          icon: 'star',
          label: isStickerFaved ? 'Remove from Favorites' : 'Add to Favorites',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(
            () => widget.store.toggleFavedSticker(stickerDocId, !isStickerFaved),
          ),
        ),
      if (!grouped)
        _MenuActionSpec(
          icon: 'reply',
          label: 'Reply',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onReply),
        ),
      if (widget.onQuote != null)
        _MenuActionSpec(
          icon: 'mini_quote',
          label: 'Quote',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onQuote),
        ),
      if (!grouped && (widget.hasText || widget.hasSelection))
        _MenuActionSpec(
          icon: 'copy',
          label: widget.hasSelection ? 'Copy Selected' : 'Copy Text',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onCopy),
        ),
      if (widget.onCopyImage != null)
        _MenuActionSpec(
          icon: 'photo',
          label: 'Copy Image',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onCopyImage),
        ),
      if (widget.onCopyLink != null)
        _MenuActionSpec(
          icon: 'link',
          label: 'Copy Message Link',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onCopyLink),
        ),
      if (!grouped && widget.onForward != null)
        _MenuActionSpec(
          icon: 'forward',
          label: 'Forward',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onForward),
        ),
      if (!grouped && widget.onPin != null)
        _MenuActionSpec(
          icon: widget.isPinned ? 'unpin' : 'pin',
          label: widget.isPinned ? 'Unpin' : 'Pin',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onPin),
        ),
      if (widget.onEdit != null)
        _MenuActionSpec(
          icon: 'edit',
          label: 'Edit',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onEdit),
        ),
      if (widget.onEditHistory != null)
        _MenuActionSpec(
          icon: 'history',
          label: 'Edit History',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onEditHistory),
        ),
      if (widget.onTranslate != null)
        _MenuActionSpec(
          icon: 'translate',
          label: 'Translate',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onTranslate),
        ),
      if (isGif)
        _MenuActionSpec(
          icon: 'gif',
          label: isGifSaved ? 'Remove GIF' : 'Save GIF',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(
            () => widget.store.saveGif(msg.docId, !isGifSaved),
          ),
        ),
      if (widget.onSaveToDownloads != null)
        _MenuActionSpec(
          icon: 'download',
          label: 'Save to Downloads',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onSaveToDownloads),
        ),
      if (canSaveAs)
        _MenuActionSpec(
          icon: 'save',
          label: 'Save As...',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(
            () => _saveMediaAsWithPicker(widget.store, msg),
          ),
        ),
      if (widget.onSelect != null)
        _MenuActionSpec(
          icon: 'check',
          label: 'Select',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onSelect),
        ),
      _MenuActionSpec(
        icon: 'info',
        label: 'Message Details',
        color: p.textPrimary,
        hoverColor: p.hoverRow,
        onTap: () => _closeAndRun(widget.onDetails),
      ),
      if (widget.onReport != null)
        _MenuActionSpec(
          icon: 'stop_hand',
          label: 'Report',
          color: p.danger,
          hoverColor: p.danger.withValues(alpha: 0.12),
          onTap: () => _closeAndRun(widget.onReport),
        ),
    ];
  }

  List<_MenuActionSpec> _buildDestructiveSpecs() {
    final p = widget.palette;
    return <_MenuActionSpec>[
      if (!widget.groupMenu)
        _MenuActionSpec(
          icon: 'delete',
          label: 'Delete',
          color: p.danger,
          hoverColor: p.danger.withValues(alpha: 0.12),
          onTap: () => _closeAndRun(widget.onDelete),
        ),
    ];
  }

  CurrencyMatch? _resolvePrimaryCurrencyMatch() {
    if (!widget.store.config.inlineCurrencyEnabled ||
        widget.message.text.isEmpty) {
      return null;
    }
    final tonUsd = widget.store.walletState.tonUsdRate;
    CurrencyConverterService.instance.ensureFresh(
      tonUsd: tonUsd > 0 ? tonUsd : null,
    );
    final targetCurr = CurrencyConverterService.instance.resolveTargetCurrency(
      widget.store.config,
      selfPhone: widget.store.session.selfPhone,
    );
    final matches = CurrencyConverterService.instance.findMatchesInText(
      widget.message.text,
      targetCurrency: targetCurr,
    );
    return matches.isNotEmpty ? matches.first : null;
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final primarySpecs = _buildPrimarySpecs();
    final destructiveSpecs = _buildDestructiveSpecs();
    final totalItems = primarySpecs.length + destructiveSpecs.length;
    final reactionAreaHeight =
        _reactionsExpanded ? _expandedGridHeight : _capsuleHeight;
    final hasReactionsSummary = widget.message.reactions.isNotEmpty &&
        widget.message.msgId > 0 &&
        widget.message.canViewReactions;
    final currencyMatch = _resolvePrimaryCurrencyMatch();
    final rawMenuHeight = (totalItems * _rowHeight) +
        21.0 +
        (widget.groupMenu ? 49.0 : 0.0) +
        (hasReactionsSummary ? 44.0 : 0.0) +
        (currencyMatch != null ? 44.0 : 0.0);
    final maxPopupHeight = math.max(180.0, screen.height - (_margin * 2));
    final maxMenuHeight = math.max(
      120.0,
      maxPopupHeight - reactionAreaHeight - _capsuleGap,
    );
    final menuHeight = math.min(rawMenuHeight, maxMenuHeight);
    final popupHeight = reactionAreaHeight + _capsuleGap + menuHeight;

    double popupLeft;
    double popupTop;

    final fitsRight =
        widget.globalPosition.dx + _menuWidth + _margin <= screen.width;
    popupLeft = fitsRight
        ? widget.globalPosition.dx.clamp(
            _margin,
            math.max(_margin, screen.width - _menuWidth - _margin),
          )
        : (widget.globalPosition.dx - _menuWidth).clamp(
            _margin,
            math.max(_margin, screen.width - _menuWidth - _margin),
          );

    final fitsBelow =
        widget.globalPosition.dy + popupHeight + _margin <= screen.height;
    popupTop = fitsBelow
        ? widget.globalPosition.dy.clamp(
            _margin,
            math.max(_margin, screen.height - popupHeight - _margin),
          )
        : (widget.globalPosition.dy - popupHeight).clamp(
            _margin,
            math.max(_margin, screen.height - popupHeight - _margin),
          );

    final animationsEnabled = ExteraMotion.animationsEnabled(context);
    final curve = ExteraMotion.curve(context, smooth: true);
    final reactionOpacityAnim = CurvedAnimation(
      parent: _entryController,
      curve: Interval(
        0.0,
        0.55,
        curve: animationsEnabled ? Curves.easeOutCubic : Curves.linear,
      ),
    );
    final reactionAnim = CurvedAnimation(
      parent: _entryController,
      curve: Interval(
        0.0,
        0.78,
        curve: animationsEnabled ? ExteraSprings.bouncy : Curves.linear,
      ),
    );
    final menuOpacityAnim = CurvedAnimation(
      parent: _entryController,
      curve: Interval(
        0.0,
        0.55,
        curve: animationsEnabled ? Curves.easeOutCubic : Curves.linear,
      ),
    );
    final menuAnim = CurvedAnimation(
      parent: _entryController,
      curve: Interval(
        0.0,
        0.80,
        curve: animationsEnabled ? ExteraSprings.snappy : Curves.linear,
      ),
    );
    final relX =
        ((widget.globalPosition.dx - popupLeft) / _menuWidth * 2.0 - 1.0)
            .clamp(-1.0, 1.0);
    final menuTop = popupTop + reactionAreaHeight + _capsuleGap;
    final relY = ((widget.globalPosition.dy - menuTop) /
                math.max(1.0, menuHeight) *
                2.0 -
            1.0)
        .clamp(-1.0, 1.0);
    final Alignment menuOriginAlignment = Alignment(relX, relY);

    final reactionCapsule = FadeTransition(
      opacity: reactionOpacityAnim,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.84, end: 1.0).animate(reactionAnim),
        alignment:
            widget.message.isOut ? Alignment.bottomRight : Alignment.bottomLeft,
        child: _buildReactionCapsule(),
      ),
    );

    final menuCard = FadeTransition(
      opacity: menuOpacityAnim,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.88, end: 1.0).animate(menuAnim),
        alignment: menuOriginAlignment,
        child: _buildMenuCard(
          primarySpecs,
          destructiveSpecs,
          curve,
          maxMenuHeight,
        ),
      ),
    );

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(widget.dialogContext).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(widget.dialogContext).pop(),
                onSecondaryTap: () => Navigator.of(widget.dialogContext).pop(),
                child: widget.isElevated
                    ? const ColoredBox(color: Color(0x33000000))
                    : const SizedBox.expand(),
              ),
            ),
            Positioned(
              left: popupLeft,
              top: popupTop,
              width: _menuWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  reactionCapsule,
                  const SizedBox(height: _capsuleGap),
                  menuCard,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _reactionKey(ReactionOptionItem r) {
    return r.customId != 0
        ? 'c:${r.customId}'
        : normalizeAppleEmojiKey(r.emoji);
  }

  List<ReactionOptionItem> _resolveQuickReactions() {
    var avail = widget.store.availableReactionsFor(widget.message.peerId);
    if (avail.recent.isEmpty && avail.top.isEmpty && avail.all.isEmpty) {
      avail = widget.store.activeAvailableReactions;
    }
    final merged = <ReactionOptionItem>[];
    final seen = <String>{};
    for (final item in <ReactionOptionItem>[...avail.recent, ...avail.top]) {
      if (item.customId == 0 && item.emoji.isEmpty) {
        continue;
      }
      if (seen.add(_reactionKey(item))) {
        merged.add(item);
        if (merged.length >= 6) {
          return merged;
        }
      }
    }
    for (final e in _kQuickReactions) {
      final item = ReactionOptionItem(emoji: e);
      if (seen.add(_reactionKey(item))) {
        merged.add(item);
        if (merged.length >= 6) {
          break;
        }
      }
    }
    return merged;
  }

  List<ReactionOptionItem> _resolveAllReactions() {
    var avail = widget.store.availableReactionsFor(widget.message.peerId);
    if (avail.recent.isEmpty && avail.top.isEmpty && avail.all.isEmpty) {
      avail = widget.store.activeAvailableReactions;
    }
    final merged = <ReactionOptionItem>[];
    final seen = <String>{};
    for (final item in <ReactionOptionItem>[
      ...avail.recent,
      ...avail.top,
      ...avail.all,
    ]) {
      if (item.customId == 0 && item.emoji.isEmpty) {
        continue;
      }
      if (seen.add(_reactionKey(item))) {
        merged.add(item);
      }
    }
    if (merged.length < 18) {
      for (final e in _kQuickReactions) {
        final item = ReactionOptionItem(emoji: e);
        if (seen.add(_reactionKey(item))) {
          merged.add(item);
        }
      }
      for (final e in kAppleEmojiCategories.first.emojis.take(30)) {
        final item = ReactionOptionItem(emoji: e);
        if (seen.add(_reactionKey(item))) {
          merged.add(item);
        }
      }
    }
    return merged;
  }

  Widget _buildReactionCapsule() {
    final p = widget.palette;
    final curve = Material3Tokens.curveFor(widget.transitionMode);
    final duration = Material3Tokens.durationFor(
      widget.transitionMode,
      springMs: 180,
      standardMs: 120,
    );
    final chosenEmojis = widget.message.reactions
        .where((r) => r.chosen && r.customId == 0 && r.emoji.isNotEmpty)
        .map((r) => normalizeAppleEmojiKey(r.emoji))
        .toSet();
    final chosenCustomIds = widget.message.reactions
        .where((r) => r.chosen && r.customId != 0)
        .map((r) => r.customId)
        .toSet();

    bool isChosen(ReactionOptionItem item) {
      if (item.customId != 0) {
        return chosenCustomIds.contains(item.customId);
      }
      return chosenEmojis.contains(normalizeAppleEmojiKey(item.emoji));
    }

    void sendReaction(ReactionOptionItem item) {
      final token =
          item.customId != 0 ? 'custom:${item.customId}' : item.emoji;
      _closeAndRun(() => widget.onReact?.call(token));
    }

    if (_reactionsExpanded) {
      final allItems = _resolveAllReactions();
      return GlassSurface(
        palette: p,
        baseColor: p.elevatedBg,
        surfaceStyle: _effectiveSurfaceStyle,
        outlineStyle: _effectiveOutlineStyle,
        borderRadius: BorderRadius.circular(20),
        height: _expandedGridHeight,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        shadows: <BoxShadow>[
          BoxShadow(
            color:
                p.isDark ? const Color(0x46000000) : const Color(0x26000000),
            blurRadius: 22,
            offset: const Offset(0, 6),
          ),
        ],
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Reactions',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.0,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _reactionsExpanded = false),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: p.hoverRow,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'close',
                        size: 13,
                        color: p.iconSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Expanded(
              child: GridView.builder(
                padding: EdgeInsets.zero,
                itemCount: allItems.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 6,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                ),
                itemBuilder: (context, idx) {
                  final item = allItems[idx];
                  return _QuickReactionButton(
                    store: widget.store,
                    item: item,
                    selected: isChosen(item),
                    accentSoft: p.accentSoft,
                    hoverColor: p.hoverRow,
                    duration: duration,
                    curve: curve,
                    onTap: () => sendReaction(item),
                  );
                },
              ),
            ),
          ],
        ),
      );
    }

    final quickItems = _resolveQuickReactions();

    return GlassSurface(
      palette: p,
      baseColor: p.elevatedBg,
      surfaceStyle: _effectiveSurfaceStyle,
      outlineStyle: _effectiveOutlineStyle,
      borderRadius: BorderRadius.circular(_capsuleHeight / 2),
      height: _capsuleHeight,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      shadows: <BoxShadow>[
        BoxShadow(
          color: p.isDark ? const Color(0x42000000) : const Color(0x24000000),
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
      ],
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          for (final item in quickItems)
            _QuickReactionButton(
              store: widget.store,
              item: item,
              selected: isChosen(item),
              accentSoft: p.accentSoft,
              hoverColor: p.hoverRow,
              duration: duration,
              curve: curve,
              onTap: () => sendReaction(item),
            ),
          if (widget.message.msgId > 0 && !widget.message.isService)
            _StarReactionButton(
              palette: p,
              active: widget.message.myPaidReactions > 0,
              onTap: () => _closeAndRun(
                () => PaidReactionSheet.show(
                  widget.parentContext,
                  widget.store,
                  widget.message,
                ),
              ),
            ),
          _ExpandReactionsButton(
            palette: p,
            onTap: () => setState(() => _reactionsExpanded = true),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuCard(
    List<_MenuActionSpec> primarySpecs,
    List<_MenuActionSpec> destructiveSpecs,
    Curve curve,
    double maxHeight,
  ) {
    final p = widget.palette;
    final radius = widget.menuStyle == MessageMenuStyle.glass ? 22.0 : 16.0;
    final totalCount = primarySpecs.length + destructiveSpecs.length;
    final currencyMatch = _resolvePrimaryCurrencyMatch();

    return GlassSurface(
      palette: p,
      baseColor: p.elevatedBg,
      surfaceStyle: _effectiveSurfaceStyle,
      outlineStyle: _effectiveOutlineStyle,
      borderRadius: BorderRadius.circular(radius),
      padding: const EdgeInsets.symmetric(vertical: 6),
      shadows: <BoxShadow>[
        BoxShadow(
          color: p.isDark ? const Color(0x46000000) : const Color(0x26000000),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (currencyMatch != null) ...<Widget>[
                _MenuCurrencyConversionRow(
                  palette: p,
                  match: currencyMatch,
                  fontFamily: widget.fontFamily,
                  onTap: () => _closeAndRun(() {
                    final copyVal = currencyMatch.formattedResult
                        .replaceFirst(RegExp(r'^≈\s*'), '')
                        .trim();
                    Clipboard.setData(ClipboardData(text: copyVal));
                    widget.store.showToast('Copied $copyVal');
                  }),
                ),
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                  color: p.divider.withValues(alpha: p.isDark ? 0.30 : 0.52),
                ),
              ],
              if (widget.message.reactions.isNotEmpty &&
                  widget.message.msgId > 0 &&
                  widget.message.canViewReactions) ...<Widget>[
                _MenuReactionsSummaryRow(
                  palette: p,
                  store: widget.store,
                  message: widget.message,
                  fontFamily: widget.fontFamily,
                  onTap: () => _closeAndRun(
                    () => showMessageReactionsModal(
                      widget.parentContext,
                      widget.store,
                      widget.message,
                    ),
                  ),
                ),
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                  color: p.divider.withValues(alpha: p.isDark ? 0.30 : 0.52),
                ),
              ],
              if (widget.groupMenu) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: <Widget>[
                      _QuickIconButton(
                        icon: 'reply',
                        tooltip: 'Reply',
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onReply),
                      ),
                      _QuickIconButton(
                        icon: 'copy',
                        tooltip:
                            widget.hasSelection ? 'Copy Selected' : 'Copy',
                        enabled: widget.hasText || widget.hasSelection,
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onCopy),
                      ),
                      _QuickIconButton(
                        icon: 'forward',
                        tooltip: 'Forward',
                        enabled: widget.onForward != null,
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onForward),
                      ),
                      _QuickIconButton(
                        icon: widget.isPinned ? 'unpin' : 'pin',
                        tooltip: widget.isPinned ? 'Unpin' : 'Pin',
                        enabled: widget.onPin != null,
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onPin),
                      ),
                      _QuickIconButton(
                        icon: 'delete',
                        tooltip: 'Delete',
                        color: p.danger,
                        hoverColor: p.danger.withValues(alpha: 0.12),
                        onTap: () => _closeAndRun(widget.onDelete),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                  color: p.divider.withValues(alpha: p.isDark ? 0.30 : 0.52),
                ),
              ],
              for (var i = 0; i < primarySpecs.length; i++)
                _CascadeMenuItem(
                  controller: _entryController,
                  index: i,
                  totalCount: totalCount,
                  curve: curve,
                  child: _MenuActionRow(
                    icon: primarySpecs[i].icon,
                    label: primarySpecs[i].label,
                    color: primarySpecs[i].color,
                    hoverColor: primarySpecs[i].hoverColor,
                    fontFamily: widget.fontFamily,
                    onTap: primarySpecs[i].onTap,
                  ),
                ),
              if (primarySpecs.isNotEmpty &&
                  destructiveSpecs.isNotEmpty)
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(44, 4, 12, 4),
                  color: p.divider.withValues(alpha: p.isDark ? 0.30 : 0.52),
                ),
              for (var j = 0; j < destructiveSpecs.length; j++)
                _CascadeMenuItem(
                  controller: _entryController,
                  index: primarySpecs.length + j,
                  totalCount: totalCount,
                  curve: curve,
                  child: _MenuActionRow(
                    icon: destructiveSpecs[j].icon,
                    label: destructiveSpecs[j].label,
                    color: destructiveSpecs[j].color,
                    hoverColor: destructiveSpecs[j].hoverColor,
                    fontFamily: widget.fontFamily,
                    onTap: destructiveSpecs[j].onTap,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuActionSpec {
  const _MenuActionSpec({
    required this.icon,
    required this.label,
    required this.color,
    required this.hoverColor,
    required this.onTap,
  });

  final String icon;
  final String label;
  final Color color;
  final Color hoverColor;
  final VoidCallback onTap;
}

class _CascadeMenuItem extends StatelessWidget {
  const _CascadeMenuItem({
    required this.controller,
    required this.index,
    required this.totalCount,
    required this.curve,
    required this.child,
  });

  final Animation<double> controller;
  final int index;
  final int totalCount;
  final Curve curve;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delayMs = math.min(index * 12, 96);
    const totalMs = 300.0;
    final start = (delayMs / totalMs).clamp(0.0, 0.72);
    final end = ((delayMs + 190.0) / totalMs).clamp(start + 0.05, 1.0);
    final span = math.max(0.01, end - start);
    return AnimatedBuilder(
      animation: controller,
      builder: (_, itemChild) {
        final raw = ((controller.value - start) / span).clamp(0.0, 1.0);
        final t = curve.transform(raw).clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 6.0),
            child: itemChild,
          ),
        );
      },
      child: child,
    );
  }
}

class _StarReactionButton extends StatefulWidget {
  const _StarReactionButton({
    required this.palette,
    required this.active,
    required this.onTap,
  });

  final ExteraPalette palette;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_StarReactionButton> createState() => _StarReactionButtonState();
}

class _StarReactionButtonState extends State<_StarReactionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    const starGold = Color(0xFFF5A623);
    return Tooltip(
      message: 'Star Reaction',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: widget.active
                  ? starGold.withValues(alpha: 0.22)
                  : (_hovered
                      ? starGold.withValues(alpha: 0.14)
                      : Colors.transparent),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const SolarIcon(
              'star',
              size: 24,
              color: starGold,
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuReactionsSummaryRow extends StatefulWidget {
  const _MenuReactionsSummaryRow({
    required this.palette,
    required this.store,
    required this.message,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatStore store;
  final ChatMessage message;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_MenuReactionsSummaryRow> createState() =>
      _MenuReactionsSummaryRowState();
}

class _MenuReactionsSummaryRowState extends State<_MenuReactionsSummaryRow> {
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    final msg = widget.message;
    final current = widget.store.reactionsList;
    if (msg.peerId != 0 &&
        msg.msgId > 0 &&
        msg.canViewReactions &&
        (current.peerId != msg.peerId || current.msgId != msg.msgId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.store.loadMessageReactionsList(msg.peerId, msg.msgId);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final total =
        widget.message.reactions.fold<int>(0, (sum, r) => sum + r.count);
    final preview = widget.message.reactions.take(4).toList(growable: false);
    final animateCe = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);

    return ListenableBuilder(
      listenable: widget.store.messagesTick,
      builder: (context, _) {
        final listState = widget.store.reactionsList;
        final matchingReactors = (listState.peerId == widget.message.peerId &&
                listState.msgId == widget.message.msgId)
            ? listState.items
                .where((r) => r.peerId != 0)
                .take(3)
                .toList(growable: false)
            : const <MessagePeerReactionItem>[];

        return ExteraSpringTap(
          pressScale: 0.97,
          onTap: widget.onTap,
          onHoverChanged: (v) => setState(() => _hovered = v),
          child: Container(
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(100),
            ),
            child: Row(
              children: <Widget>[
                for (final r in preview) ...<Widget>[
                  if (r.customId != 0)
                    AnimatedCustomEmoji(
                      store: widget.store,
                      docId: r.customId,
                      fallbackEmoji:
                          (r.emoji.isNotEmpty && r.emoji != '*') ? r.emoji : '',
                      size: 16,
                      animate: animateCe,
                    )
                  else if (r.emoji == '*' || r.emoji.isEmpty)
                    const SolarIcon(
                      'star',
                      size: 14,
                      color: Color(0xFFF5A623),
                    )
                  else
                    AppleEmojiGlyph(emoji: r.emoji, size: 16),
                  const SizedBox(width: 3),
                ],
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    total == 1 ? '1 Reaction' : '$total Reactions',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                if (matchingReactors.isNotEmpty) ...<Widget>[
                  SizedBox(
                    width: 20.0 + (matchingReactors.length - 1) * 13.0,
                    height: 20.0,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        for (var i = matchingReactors.length - 1;
                            i >= 0;
                            i--)
                          Positioned(
                            right: (matchingReactors.length - 1 - i) * 13.0,
                            top: 0,
                            child: Container(
                              padding: const EdgeInsets.all(1.5),
                              decoration: BoxDecoration(
                                color: p.elevatedBg,
                                shape: BoxShape.circle,
                              ),
                              child: PeerAvatar(
                                size: 17,
                                colorIndex: matchingReactors[i].colorIndex,
                                initials: matchingReactors[i].initials,
                                store: widget.store,
                                peerId: matchingReactors[i].peerId,
                                hasAvatar: matchingReactors[i].hasAvatar,
                                avatarCorners: 28.0,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                SolarIcon('chevron_right', size: 14, color: p.iconSecondary),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ExpandReactionsButton extends StatefulWidget {
  const _ExpandReactionsButton({
    required this.palette,
    required this.onTap,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_ExpandReactionsButton> createState() => _ExpandReactionsButtonState();
}

class _ExpandReactionsButtonState extends State<_ExpandReactionsButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: 'More reactions',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : p.textPrimary.withValues(alpha: 0.06),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              'add',
              size: 16,
              color: _hovered ? p.iconPrimary : p.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickReactionButton extends StatefulWidget {
  const _QuickReactionButton({
    required this.store,
    required this.item,
    required this.selected,
    required this.accentSoft,
    required this.hoverColor,
    required this.duration,
    required this.curve,
    required this.onTap,
  });

  final ChatStore store;
  final ReactionOptionItem item;
  final bool selected;
  final Color accentSoft;
  final Color hoverColor;
  final Duration duration;
  final Curve curve;
  final VoidCallback onTap;

  @override
  State<_QuickReactionButton> createState() => _QuickReactionButtonState();
}

class _QuickReactionButtonState extends State<_QuickReactionButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed ? 0.88 : (_hovered ? 1.24 : 1.0);
    final item = widget.item;
    final animateCe = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: widget.selected
                ? widget.accentSoft
                : (_hovered ? widget.hoverColor : Colors.transparent),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: AnimatedScale(
            scale: scale,
            duration: widget.duration,
            curve: widget.curve,
            child: item.customId != 0
                ? AnimatedCustomEmoji(
                    store: widget.store,
                    docId: item.customId,
                    fallbackEmoji: item.emoji,
                    size: 24,
                    animate: animateCe,
                  )
                : AppleEmojiGlyph(
                    emoji: item.emoji,
                    size: 24,
                  ),
          ),
        ),
      ),
    );
  }
}

class _QuickIconButton extends StatefulWidget {
  const _QuickIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.hoverColor,
    required this.onTap,
    this.enabled = true,
  });

  final String icon;
  final String tooltip;
  final Color color;
  final Color hoverColor;
  final VoidCallback onTap;
  final bool enabled;

  @override
  State<_QuickIconButton> createState() => _QuickIconButtonState();
}

class _QuickIconButtonState extends State<_QuickIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = widget.enabled
        ? widget.color
        : widget.color.withValues(alpha: 0.36);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor:
            widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) {
          if (widget.enabled) {
            setState(() => _hovered = true);
          }
        },
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          child: Container(
            width: 40,
            height: 36,
            decoration: BoxDecoration(
              color: (_hovered && widget.enabled)
                  ? widget.hoverColor
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(100),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 19,
              color: effectiveColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuActionRow extends StatefulWidget {
  const _MenuActionRow({
    required this.icon,
    required this.label,
    required this.color,
    required this.hoverColor,
    required this.fontFamily,
    required this.onTap,
  });

  final String icon;
  final String label;
  final Color color;
  final Color hoverColor;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_MenuActionRow> createState() => _MenuActionRowState();
}

class _MenuActionRowState extends State<_MenuActionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return ExteraSpringTap(
      pressScale: 0.97,
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: Container(
        height: 38,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: _hovered ? widget.hoverColor : Colors.transparent,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          children: <Widget>[
            SolarIcon(widget.icon, size: 20, color: widget.color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: widget.color,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatFullTimestamp(int unixSec) {
  if (unixSec <= 0) {
    return 'Unknown';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final ss = dt.second.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm:$ss';
}

String _formatBytesCompact(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

Future<void> _showMessageDetailsDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage msg,
) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  final rows = <({String label, String value})>[
    (label: 'Message ID', value: '${msg.msgId}'),
    (label: 'Peer ID', value: '${msg.peerId}'),
    if (msg.fromId != 0) (label: 'Sender ID', value: '${msg.fromId}'),
    if (msg.fromName.isNotEmpty) (label: 'Sender', value: msg.fromName),
    (label: 'Date', value: _formatFullTimestamp(msg.date)),
    if (msg.editDate > 0)
      (
        label: 'Edited',
        value: msg.editHistoryCount > 0
            ? '${_formatFullTimestamp(msg.editDate)} (${msg.editHistoryCount} revisions)'
            : _formatFullTimestamp(msg.editDate),
      ),
    (
      label: 'AyuGram State',
      value: msg.isDeletedLocally
          ? (msg.deletedAt > 0
              ? 'Deleted locally (${_formatFullTimestamp(msg.deletedAt)})'
              : 'Deleted locally (preserved)')
          : 'Active',
    ),
    if (msg.mediaType != 'none')
      (label: 'Media Type', value: msg.mediaType),
    if (msg.fileName.isNotEmpty) (label: 'File Name', value: msg.fileName),
    if (msg.fileSize > 0)
      (label: 'File Size', value: _formatBytesCompact(msg.fileSize)),
    if (msg.mimeType.isNotEmpty) (label: 'MIME Type', value: msg.mimeType),
    if (msg.groupedId != 0)
      (label: 'Album ID', value: '${msg.groupedId}'),
    if (msg.dcId > 0) (label: 'Datacenter', value: 'DC ${msg.dcId}'),
    if (msg.effectId != 0) ...<({String label, String value})>[
      () {
        MessageEffectItem? match;
        for (final e in store.availableEffects) {
          if (e.effectId == msg.effectId) {
            match = e;
            break;
          }
        }
        final emojiPrefix = (match != null && match.emoticon.isNotEmpty)
            ? '${match.emoticon} '
            : '';
        return (
          label: 'Effect',
          value: '${emojiPrefix}Effect #${msg.effectId}',
        );
      }(),
    ],
    if (msg.localFilePath.isNotEmpty)
      (label: 'Local Path', value: msg.localFilePath),
  ];

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return ExteraDialogShell(
        palette: p,
        config: cfg,
        fontFamily: ff,
        title: 'Message Details',
        width: 410,
        maxHeight: 580,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraSectionCard(
                palette: p,
                radius: cfg.sectionRadius,
                dividerIndent: 16.0,
                children: <Widget>[
                  for (final r in rows)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: r.value));
                          store.showToast('${r.label} copied');
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: <Widget>[
                              Text(
                                r.label,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.8,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  r.value,
                                  textAlign: TextAlign.right,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12.8,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: ff,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: ff,
                label: 'Close',
                onTap: () => Navigator.of(dialogCtx).pop(),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _showReportMessageDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage msg,
  String? messageLink,
) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  const reasons = <String>[
    'Spam',
    'Violence',
    'Pornography',
    'Child Abuse',
    'Copyright',
    'Fake',
    'Other',
  ];
  var selectedReason = reasons.first;
  final noteCtrl = TextEditingController();

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            fontFamily: ff,
            title: 'Report Message',
            width: 390,
            maxHeight: 540,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ExteraSectionCard(
                    palette: p,
                    radius: cfg.sectionRadius,
                    dividerIndent: 16.0,
                    children: <Widget>[
                      for (final reason in reasons)
                        ExteraSettingsRow(
                          palette: p,
                          fontFamily: ff,
                          title: reason,
                          trailing: selectedReason == reason
                              ? SolarIcon(
                                  'check_circle',
                                  size: 18,
                                  color: p.accent,
                                )
                              : null,
                          onTap: () =>
                              setModalState(() => selectedReason = reason),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ExteraTextField(
                    controller: noteCtrl,
                    palette: p,
                    fontFamily: ff,
                    labelText: 'Additional details (optional)',
                    hintText: 'Describe the issue...',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Cancel',
                          onTap: () => Navigator.of(dialogCtx).pop(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Report',
                          danger: true,
                          onTap: () {
                            final ref = messageLink ??
                                'peer=${msg.peerId} msg=${msg.msgId}';
                            final note = noteCtrl.text.trim();
                            final summary = note.isEmpty
                                ? 'Report [$selectedReason]: $ref'
                                : 'Report [$selectedReason]: $ref — $note';
                            Clipboard.setData(ClipboardData(text: summary));
                            Navigator.of(dialogCtx).pop();
                            store.showToast(
                              'Report submitted ($selectedReason)',
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  ).whenComplete(noteCtrl.dispose);
}

Future<void> showDeleteMessageConfirmDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage message, {
  bool? initialRevoke,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final info = (store.peerInfo?.peerId == message.peerId)
      ? store.peerInfo
      : store.profileFor(message.peerId);
  DialogItem? dialog;
  for (final d in store.dialogs) {
    if (d.peerId == message.peerId) {
      dialog = d;
      break;
    }
  }
  final peerKind = info?.peerKind ?? dialog?.peerKind ?? '';
  final peerTitle = (info != null && info.title.trim().isNotEmpty)
      ? info.title.trim()
      : (dialog != null && dialog.title.trim().isNotEmpty)
          ? dialog.title.trim()
          : 'this user';
  final isSavedMessages = message.peerId == store.session.selfId;
  final isPrivateChat = peerKind == 'user' && !isSavedMessages;
  final isChannel = peerKind == 'channel';
  final admin = (store.chatAdmin?.peerId == message.peerId)
      ? store.chatAdmin
      : null;
  final canAdminDelete = admin != null &&
      (admin.canBanUsers || admin.canEditInfo || admin.canManageAdmins);
  final canRevoke =
      !isSavedMessages && (message.isOut || isPrivateChat || canAdminDelete);
  final revokeLabel = isPrivateChat
      ? 'Also delete for $peerTitle'
      : (isChannel
          ? 'Delete for all subscribers'
          : 'Delete for all members');
  var revoke = canRevoke ? (initialRevoke ?? canRevoke) : false;
  final snippet = message.text.replaceAll('\n', ' ').trim();

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            fontFamily: ff,
            title: 'Delete message?',
            width: 390,
            maxHeight: 420,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: p.danger.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon(
                          'delete',
                          size: 18,
                          color: p.danger,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Do you want to delete this message?',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.8,
                              height: 1.35,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (snippet.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: p.settingsCard,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text.rich(
                        TextSpan(
                          children: buildAppleEmojiSpans(
                            snippet,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.8,
                              height: 1.32,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  if (canRevoke) ...<Widget>[
                    const SizedBox(height: 12),
                    _DeleteRevokeToggleRow(
                      palette: p,
                      fontFamily: ff,
                      label: revokeLabel,
                      value: revoke,
                      onChanged: (next) => setModalState(() => revoke = next),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _DeleteDialogActionButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Cancel',
                          destructive: false,
                          onTap: () => Navigator.of(dialogCtx).pop(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DeleteDialogActionButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Delete',
                          destructive: true,
                          onTap: () {
                            Navigator.of(dialogCtx).pop();
                            store.deleteMessage(message, revoke: revoke);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _DeleteRevokeToggleRow extends StatefulWidget {
  const _DeleteRevokeToggleRow({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<_DeleteRevokeToggleRow> createState() => _DeleteRevokeToggleRowState();
}

class _DeleteRevokeToggleRowState extends State<_DeleteRevokeToggleRow> {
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
        onTap: () => widget.onChanged(!widget.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : p.settingsCard.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  color: widget.value ? p.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: widget.value
                        ? p.accent
                        : p.textSecondary.withValues(alpha: 0.55),
                    width: 1.6,
                  ),
                ),
                alignment: Alignment.center,
                child: widget.value
                    ? SolarIcon('check', size: 13, color: p.onAccent)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.2,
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
    );
  }
}

class _DeleteDialogActionButton extends StatefulWidget {
  const _DeleteDialogActionButton({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.destructive,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String label;
  final bool destructive;
  final VoidCallback onTap;

  @override
  State<_DeleteDialogActionButton> createState() =>
      _DeleteDialogActionButtonState();
}

class _DeleteDialogActionButtonState extends State<_DeleteDialogActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.destructive
        ? (_hovered ? p.danger.withValues(alpha: 0.88) : p.danger)
        : (_hovered
            ? p.hoverRow
            : p.settingsCard.withValues(alpha: 0.85));
    final fg = widget.destructive ? Colors.white : p.textPrimary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 40,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              color: fg,
              fontSize: 13.6,
              fontWeight: FontWeight.w600,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showMessageReactionsModal(
  BuildContext context,
  ChatStore store,
  ChatMessage message, {
  String initialEmoji = '',
  int initialDocId = 0,
}) {
  if (!message.canViewReactions) {
    return Future<void>.value();
  }
  store.loadMessageReactionsList(
    message.peerId,
    message.msgId,
    reactionEmoji: initialEmoji,
    reactionDocId: initialDocId,
  );
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => _MessageReactionsModal(
      store: store,
      message: message,
      initialEmoji: initialEmoji,
      initialDocId: initialDocId,
    ),
  );
}

class _MessageReactionsModal extends StatefulWidget {
  const _MessageReactionsModal({
    required this.store,
    required this.message,
    required this.initialEmoji,
    required this.initialDocId,
  });

  final ChatStore store;
  final ChatMessage message;
  final String initialEmoji;
  final int initialDocId;

  @override
  State<_MessageReactionsModal> createState() => _MessageReactionsModalState();
}

class _MessageReactionsModalState extends State<_MessageReactionsModal> {
  final ScrollController _scrollCtrl = ScrollController();
  late String _filterEmoji = widget.initialEmoji;
  late int _filterDocId = widget.initialDocId;
  String _requestedNextOffset = '';

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients || _scrollCtrl.position.extentAfter >= 160.0) {
      return;
    }
    final store = widget.store;
    final listState = store.reactionsList;
    if (store.reactionsListLoading ||
        listState.peerId != widget.message.peerId ||
        listState.msgId != widget.message.msgId ||
        !listState.hasMore ||
        listState.nextOffset.isEmpty ||
        _requestedNextOffset == listState.nextOffset) {
      return;
    }
    _requestedNextOffset = listState.nextOffset;
    store.loadMessageReactionsList(
      widget.message.peerId,
      widget.message.msgId,
      reactionEmoji: _filterEmoji,
      reactionDocId: _filterDocId,
      offset: listState.nextOffset,
    );
  }

  void _selectFilter(String emoji, int docId) {
    if (_filterEmoji == emoji && _filterDocId == docId) {
      return;
    }
    setState(() {
      _filterEmoji = emoji;
      _filterDocId = docId;
      _requestedNextOffset = '';
    });
    widget.store.loadMessageReactionsList(
      widget.message.peerId,
      widget.message.msgId,
      reactionEmoji: emoji,
      reactionDocId: docId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final listState = store.reactionsList;
        final loading = store.reactionsListLoading;
        final isMatchingList = listState.peerId == widget.message.peerId &&
            listState.msgId == widget.message.msgId;
        final items =
            isMatchingList ? listState.items : const <MessagePeerReactionItem>[];
        final hasMore = isMatchingList &&
            listState.hasMore &&
            listState.nextOffset.isNotEmpty;
        final totalCount = isMatchingList && listState.totalCount > 0
            ? listState.totalCount
            : widget.message.reactions.fold<int>(0, (sum, r) => sum + r.count);
        final surfaceStyle =
            config.glassSurfaceStyle == GlassSurfaceStyle.solid
                ? GlassSurfaceStyle.frosted
                : config.glassSurfaceStyle;
        final animateCe =
            store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);

        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(24),
          child: GlassSurface(
            palette: p,
            baseColor: p.settingsCanvas,
            surfaceStyle: surfaceStyle,
            outlineStyle: config.glassOutlineStyle,
            borderRadius: BorderRadius.circular(24),
            width: 430,
            height: 520,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 14, 10),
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
                        child: SolarIcon(
                          'reactions',
                          size: 18,
                          color: p.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Reactions',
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
                              '$totalCount ${totalCount == 1 ? 'person reacted' : 'reactions'}',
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
                      ExteraSpringTap(
                        pressScale: 0.92,
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: p.hoverRow,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: SolarIcon(
                            'close',
                            size: 16,
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.message.reactions.isNotEmpty)
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      children: <Widget>[
                        _ReactionFilterPill(
                          palette: p,
                          fontFamily: fontFamily,
                          selected: _filterEmoji.isEmpty && _filterDocId == 0,
                          label: 'All',
                          count: widget.message.reactions
                              .fold<int>(0, (s, r) => s + r.count),
                          onTap: () => _selectFilter('', 0),
                        ),
                        for (final r in widget.message.reactions) ...<Widget>[
                          const SizedBox(width: 6),
                          _ReactionFilterPill(
                            palette: p,
                            fontFamily: fontFamily,
                            selected: (r.customId != 0 &&
                                    _filterDocId == r.customId) ||
                                (r.customId == 0 &&
                                    _filterDocId == 0 &&
                                    _filterEmoji == r.emoji &&
                                    r.emoji.isNotEmpty),
                            glyph: r.customId != 0
                                ? AnimatedCustomEmoji(
                                    store: store,
                                    docId: r.customId,
                                    fallbackEmoji: r.emoji,
                                    size: 16,
                                    animate: animateCe,
                                  )
                                : (r.emoji == '*' || r.emoji.isEmpty
                                    ? const SolarIcon(
                                        'star',
                                        size: 14,
                                        color: Color(0xFFF5A623),
                                      )
                                    : AppleEmojiGlyph(
                                        emoji: r.emoji,
                                        size: 16,
                                      )),
                            count: r.count,
                            onTap: () => _selectFilter(
                              r.customId != 0 ? '' : r.emoji,
                              r.customId,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                SizedBox(
                  height: 1,
                  child: ColoredBox(color: p.divider),
                ),
                Expanded(
                  child: loading && items.isEmpty
                      ? Center(
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 28,
                            enabled: config.newLoadingStyle,
                          ),
                        )
                      : items.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  isMatchingList && listState.error.isNotEmpty
                                      ? listState.error
                                      : 'No reactions loaded',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 13.5,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            )
                          : SmoothWheelScroll(
                              controller: _scrollCtrl,
                              child: ListView.separated(
                                controller: _scrollCtrl,
                                padding: const EdgeInsets.all(14),
                                itemCount:
                                    items.length + (hasMore && loading ? 1 : 0),
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 6),
                                itemBuilder: (context, idx) {
                                  if (idx >= items.length) {
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Center(
                                        child: ExteraM3Loader(
                                          color: p.accent,
                                          size: 22,
                                          enabled: config.newLoadingStyle,
                                        ),
                                      ),
                                    );
                                  }
                                final item = items[idx];
                                final displayName = config.ayuStreamerMode
                                    ? store.redactForStreamer(
                                        item.title,
                                        fallback: 'User ${idx + 1}',
                                      )
                                    : (item.title.isNotEmpty
                                        ? item.title
                                        : 'User ${item.peerId}');
                                final timeStr = item.date > 0
                                    ? formatBubbleTime(
                                        item.date,
                                        config.formatTimeWithSeconds,
                                      )
                                    : '';
                                final subParts = <String>[
                                  if (item.username.isNotEmpty)
                                    (config.ayuStreamerMode
                                        ? store.redactForStreamer(
                                            '@${item.username}',
                                          )
                                        : '@${item.username}'),
                                  if (timeStr.isNotEmpty) timeStr,
                                ];

                                return ExteraSpringTap(
                                  pressScale: 0.985,
                                  onTap: item.peerId != 0
                                      ? () {
                                          final hostContext =
                                              Navigator.of(context).context;
                                          Navigator.of(context).pop();
                                          showPeerProfileModal(
                                            hostContext,
                                            store,
                                            peerId: item.peerId,
                                          );
                                        }
                                      : null,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.settingsCard,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        PeerAvatar(
                                          size: 36,
                                          colorIndex: item.colorIndex,
                                          initials: item.initials,
                                          store: store,
                                          peerId: item.peerId,
                                          hasAvatar: item.hasAvatar,
                                          avatarCorners: config.avatarCorners,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              Text(
                                                displayName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textPrimary,
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  fontFamily: fontFamily,
                                                  fontFamilyFallback:
                                                      ExteraTypography
                                                          .fallbackChain,
                                                ),
                                              ),
                                              if (subParts
                                                  .isNotEmpty) ...<Widget>[
                                                const SizedBox(height: 2),
                                                Text(
                                                  subParts.join(' · '),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.textSecondary,
                                                    fontSize: 11.8,
                                                    fontFamily: fontFamily,
                                                    fontFamilyFallback:
                                                        ExteraTypography
                                                            .fallbackChain,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        if (item.reactionDocId != 0)
                                          AnimatedCustomEmoji(
                                            store: store,
                                            docId: item.reactionDocId,
                                            fallbackEmoji: item.reactionEmoji,
                                            size: 20,
                                            animate: animateCe,
                                          )
                                        else if (item.reactionEmoji == '*' ||
                                            item.reactionEmoji.isEmpty)
                                          const SolarIcon(
                                            'star',
                                            size: 16,
                                            color: Color(0xFFF5A623),
                                          )
                                        else
                                          AppleEmojiGlyph(
                                            emoji: item.reactionEmoji,
                                            size: 20,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                            ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MenuCurrencyConversionRow extends StatefulWidget {
  const _MenuCurrencyConversionRow({
    required this.palette,
    required this.match,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final CurrencyMatch match;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_MenuCurrencyConversionRow> createState() =>
      _MenuCurrencyConversionRowState();
}

class _MenuCurrencyConversionRowState
    extends State<_MenuCurrencyConversionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.97,
      onTap: widget.onTap,
      onHoverChanged: (v) => setState(() => _hovered = v),
      child: Container(
        height: 38,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: _hovered ? p.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          children: <Widget>[
            SolarIcon('filter_money', size: 17, color: p.accent),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                widget.match.formattedResult,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.3,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 84),
              child: Text(
                widget.match.rawText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            const SizedBox(width: 6),
            SolarIcon('copy', size: 14, color: p.iconSecondary),
          ],
        ),
      ),
    );
  }
}

class _ReactionFilterPill extends StatelessWidget {
  const _ReactionFilterPill({
    required this.palette,
    required this.fontFamily,
    required this.selected,
    required this.count,
    required this.onTap,
    this.label,
    this.glyph,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final bool selected;
  final int count;
  final VoidCallback onTap;
  final String? label;
  final Widget? glyph;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ExteraSpringTap(
      pressScale: 0.94,
      onTap: onTap,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : p.hoverRow,
          borderRadius: BorderRadius.circular(999),
          border: selected
              ? Border.all(color: p.accent.withValues(alpha: 0.45), width: 1)
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (glyph != null) ...<Widget>[
              glyph!,
              const SizedBox(width: 5),
            ] else if (label != null) ...<Widget>[
              Text(
                label!,
                style: TextStyle(
                  color: selected ? p.accent : p.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              '$count',
              style: TextStyle(
                color: selected ? p.accent : p.textSecondary,
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
