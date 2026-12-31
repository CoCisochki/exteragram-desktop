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

part 'context_menu_parts/context_menu_overlay.dart';
part 'context_menu_parts/context_menu_overlay_sections.dart';
part 'context_menu_parts/context_menu_widgets.dart';
part 'context_menu_parts/context_menu_dialogs.dart';
part 'context_menu_parts/context_menu_reactions_modal.dart';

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
  final isChannelOrSupergroup = ((message.peerId >> 48) & 0xFF) == 2;
  for (final d in store.dialogs) {
    if (d.peerId == message.peerId &&
        (d.peerKind == 'channel' ||
            (d.peerKind == 'group' && isChannelOrSupergroup))) {
      final bare = message.peerId & 0xFFFFFFFFFFFF;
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
  } else if (Platform.isWindows && path.isNotEmpty) {
    try {
      final res = await Process.run(
        'powershell',
        const <String>[
          '-NoProfile',
          '-NonInteractive',
          '-STA',
          '-WindowStyle',
          'Hidden',
          '-Command',
          r'Add-Type -AssemblyName System.Windows.Forms; '
              r'Add-Type -AssemblyName System.Drawing; '
              r'$img = [System.Drawing.Image]::FromFile($env:EXTERA_CLIP_PATH); '
              r'try { [System.Windows.Forms.Clipboard]::SetImage($img) } '
              r'finally { $img.Dispose() }',
        ],
        environment: <String, String>{'EXTERA_CLIP_PATH': path},
      );
      if (res.exitCode == 0) {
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
  final canReport = message.msgId > 0 &&
      !message.isService &&
      !message.isDeletedLocally &&
      !message.isOut &&
      message.peerId != store.session.selfId;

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
      return IgnorePointer(
        ignoring: animation.status == AnimationStatus.reverse,
        child: FadeTransition(
          opacity: animation,
          child: child,
        ),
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
