import 'package:flutter/material.dart';

import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../edit_history_modal.dart';
import '../solar_icon.dart';

String formatCompactViews(int count, bool disableRounding) {
  if (count <= 0) {
    return '';
  }
  if (count < 1000) {
    return '$count';
  }
  if (disableRounding) {
    return formatGroupedInt(count);
  }
  if (count < 1000000) {
    final k = count / 1000.0;
    return k >= 100 ? '${k.round()}K' : '${k.toStringAsFixed(1)}K';
  }
  final m = count / 1000000.0;
  return '${m.toStringAsFixed(1)}M';
}

String formatBubbleTime(int unixSec, bool withSeconds) {
  if (unixSec <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  if (!withSeconds) {
    return '$hh:$mm';
  }
  final ss = dt.second.toString().padLeft(2, '0');
  return '$hh:$mm:$ss';
}

/// Inline metadata row placed at the bottom-right of text/document/voice
/// message bubbles: optional AyuGram `[deleted]` pill, edit history count pill,
/// edited pencil/label, timestamp, and outgoing delivery checkmarks.
class BubbleInlineMeta extends StatelessWidget {
  const BubbleInlineMeta({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final isOut = message.isOut;
    final timeColor = isOut ? palette.outTime : palette.inTime;
    final checkColor = isOut ? palette.outCheck : palette.inTime;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final viewsText = formatCompactViews(
      message.viewsCount,
      config.disableNumberRounding,
    );

    return SelectionContainer.disabled(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (message.isDeletedLocally) ...<Widget>[
            _DeletedBadgePill(
              color: isOut
                  ? Colors.white.withValues(alpha: 0.9)
                  : palette.danger,
              bgColor: isOut
                  ? Colors.white.withValues(alpha: 0.14)
                  : palette.danger.withValues(alpha: 0.13),
              fontFamily: fontFamily,
            ),
            const SizedBox(width: 4),
          ],
          if (message.editHistoryCount > 0) ...<Widget>[
            _EditHistoryCountPill(
              count: message.editHistoryCount,
              color: timeColor,
              bgColor: timeColor.withValues(alpha: 0.13),
              fontFamily: fontFamily,
              onTap: forPreview
                  ? null
                  : () => showEditHistoryModal(context, store, message),
            ),
            const SizedBox(width: 4),
          ],
          if (viewsText.isNotEmpty) ...<Widget>[
            SolarIcon('eye', size: 11.5, color: timeColor),
            const SizedBox(width: 3),
            Text(
              viewsText,
              style: TextStyle(
                color: timeColor,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                height: 1.0,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(width: 5),
          ],
          if (message.postAuthor.isNotEmpty) ...<Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Text(
                '${message.postAuthor},',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: timeColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          if (message.editDate > 0) ...<Widget>[
            if (config.replaceEditedWithIcon)
              SolarIcon('edit', size: 11, color: timeColor)
            else
              Text(
                'edited',
                style: TextStyle(
                  color: timeColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            const SizedBox(width: 4),
          ],
          Text(
            formatBubbleTime(message.date, config.formatTimeWithSeconds),
            style: TextStyle(
              color: timeColor,
              fontSize: 11.2,
              fontWeight: FontWeight.w500,
              height: 1.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          if (isOut) ...<Widget>[
            const SizedBox(width: 3.5),
            SolarIcon(
              message.isRead ? 'check_double' : 'check_single',
              size: 13.5,
              color: checkColor,
            ),
          ],
        ],
      ),
    );
  }
}

/// Translucent frosted glass timestamp pill overlaid on captionless photos,
/// videos, GIFs, stickers, video notes, and large emoji.
class BubbleMediaTimePill extends StatelessWidget {
  const BubbleMediaTimePill({
    super.key,
    required this.message,
    required this.config,
    required this.store,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraConfig config;
  final ChatStore store;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final isOut = message.isOut;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final viewsText = formatCompactViews(
      message.viewsCount,
      config.disableNumberRounding,
    );

    return SelectionContainer.disabled(
      child: Container(
        height: 21,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(
          color: const Color(0x88000000),
          borderRadius: BorderRadius.circular(10.5),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.14),
            width: 0.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (message.isDeletedLocally) ...<Widget>[
              const SolarIcon('deleted', size: 11.5, color: Colors.white),
              const SizedBox(width: 3.5),
            ],
            if (message.editHistoryCount > 0) ...<Widget>[
              _EditHistoryCountPill(
                count: message.editHistoryCount,
                color: Colors.white,
                bgColor: Colors.white.withValues(alpha: 0.16),
                fontFamily: fontFamily,
                onTap: forPreview
                    ? null
                    : () => showEditHistoryModal(context, store, message),
              ),
              const SizedBox(width: 4),
            ],
            if (viewsText.isNotEmpty) ...<Widget>[
              const SolarIcon('eye', size: 11.5, color: Colors.white),
              const SizedBox(width: 3),
              Text(
                viewsText,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(width: 5),
            ],
            if (message.postAuthor.isNotEmpty) ...<Widget>[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Text(
                  '${message.postAuthor},',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    height: 1.0,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            if (message.editDate > 0) ...<Widget>[
              if (config.replaceEditedWithIcon)
                const SolarIcon('edit', size: 11.5, color: Colors.white)
              else
                Text(
                  'edited',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    height: 1.0,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              const SizedBox(width: 4),
            ],
            Text(
              formatBubbleTime(message.date, config.formatTimeWithSeconds),
              style: TextStyle(
                color: Colors.white,
                fontSize: 11.2,
                fontWeight: FontWeight.w500,
                height: 1.0,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            if (isOut) ...<Widget>[
              const SizedBox(width: 3),
              SolarIcon(
                message.isRead ? 'check_double' : 'check_single',
                size: 13.5,
                color: Colors.white,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DeletedBadgePill extends StatelessWidget {
  const _DeletedBadgePill({
    required this.color,
    required this.bgColor,
    required this.fontFamily,
  });

  final Color color;
  final Color bgColor;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon('deleted', size: 11.5, color: color),
          const SizedBox(width: 2.5),
          Text(
            'deleted',
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              height: 1.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _EditHistoryCountPill extends StatefulWidget {
  const _EditHistoryCountPill({
    required this.count,
    required this.color,
    required this.bgColor,
    required this.fontFamily,
    this.onTap,
  });

  final int count;
  final Color color;
  final Color bgColor;
  final String fontFamily;
  final VoidCallback? onTap;

  @override
  State<_EditHistoryCountPill> createState() => _EditHistoryCountPillState();
}

class _EditHistoryCountPillState extends State<_EditHistoryCountPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor:
          widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: widget.onTap != null ? (_) => setState(() => _hovered = true) : null,
      onExit: widget.onTap != null ? (_) => setState(() => _hovered = false) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
          decoration: BoxDecoration(
            color: _hovered
                ? widget.color.withValues(alpha: 0.24)
                : widget.bgColor,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('history', size: 11.5, color: widget.color),
              const SizedBox(width: 2.5),
              Text(
                '${widget.count}',
                style: TextStyle(
                  color: widget.color,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  height: 1.0,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BubbleFrostedBadge extends StatelessWidget {
  const BubbleFrostedBadge({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 21,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0x88000000),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 0.5,
        ),
      ),
      child: child,
    );
  }
}

class BubbleFrostedCircleOverlay extends StatelessWidget {
  const BubbleFrostedCircleOverlay({
    super.key,
    required this.size,
    required this.child,
  });

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0x88000000),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
          width: 0.5,
        ),
      ),
      child: child,
    );
  }
}
