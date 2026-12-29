part of '../../dialogs_column.dart';

String? _peerKindIcon(String peerKind) {
  switch (peerKind) {
    case 'bot':
      return 'list_bot';
    case 'channel':
      return 'list_channel';
    case 'group':
      return 'list_group';
    default:
      return null;
  }
}

bool _isSelfPeer(int peerId, bool isSelfFlag, ChatStore store) {
  return isSelfFlag ||
      (peerId != 0 &&
          store.session.selfId != 0 &&
          peerId == store.session.selfId);
}

Widget _savedMessagesBadge({
  required double size,
  required ExteraPalette palette,
  bool selectedSolid = false,
}) {
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: selectedSolid
          ? Colors.white.withValues(alpha: 0.22)
          : palette.accent,
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: SolarIcon(
      'saved',
      size: size * 0.52,
      color: Colors.white,
    ),
  );
}

String _formatUnreadCount(int count, bool disableRounding) {
  if (!disableRounding && count > 9999) {
    if (count >= 1000000) {
      final millions = (count / 1000000.0).toStringAsFixed(1);
      final trimmed = millions.endsWith('.0')
          ? millions.substring(0, millions.length - 2)
          : millions;
      return '${trimmed}M';
    }
    final thousands = (count / 1000.0).toStringAsFixed(1);
    final trimmed = thousands.endsWith('.0')
        ? thousands.substring(0, thousands.length - 2)
        : thousands;
    return '${trimmed}K';
  }
  return '$count';
}

String _formatDialogDate(int unixSec) {
  if (unixSec <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
  final now = DateTime.now();
  if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
  final todayStart = DateTime(now.year, now.month, now.day);
  final dateStart = DateTime(dt.year, dt.month, dt.day);
  final daysAgo = todayStart.difference(dateStart).inDays;
  if (daysAgo > 0 && daysAgo < 7) {
    const weekdays = <String>[
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];
    return weekdays[dt.weekday - 1];
  }
  final dd = dt.day.toString().padLeft(2, '0');
  final mo = dt.month.toString().padLeft(2, '0');
  return '$dd.$mo';
}

/// Formats tdesktop packed 64-bit PeerId (`data_peer_id.h`) for clipboard copy.
String _formatPeerIdForCopy(int peerId, ShowIdMode mode) {
  const int bareMask = 0xFFFFFFFFFFFF;
  final bare = peerId & bareMask;
  if (bare == 0) {
    return '$peerId';
  }
  final shift = (peerId >> 48) & 0xFF;
  if (mode == ShowIdMode.botApi) {
    if (shift == 2) {
      return '-100$bare';
    }
    if (shift == 1) {
      return '-$bare';
    }
  }
  return '$bare';
}

class _LiveTypingPreview extends StatelessWidget {
  const _LiveTypingPreview({
    required this.text,
    required this.color,
    required this.fontFamily,
  });

  final String text;
  final Color color;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final cleaned = text.endsWith('...')
        ? text.substring(0, text.length - 3)
        : text;
    return Row(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(right: 5.5),
          child: ExteraTypingDots(
            color: color,
            size: 4.0,
            spacing: 2.5,
          ),
        ),
        Expanded(
          child: Builder(
            builder: (_) {
              final typingStyle = TextStyle(
                color: color,
                fontSize: 13.2,
                fontWeight: FontWeight.w500,
                height: 1.26,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              );
              return Text.rich(
                TextSpan(
                  children: buildAppleEmojiSpans(
                    '$cleaned...',
                    style: typingStyle,
                  ),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              );
            },
          ),
        ),
      ],
    );
  }
}
