part of '../media_viewer_dialog.dart';

TextSpan _buildCaptionSpan(
  ChatMessage msg,
  ExteraPalette p,
  String? fontFamily, {
  ChatStore? store,
  List<TapGestureRecognizer>? recognizersOut,
  ValueChanged<String>? onOpenUrl,
  ValueChanged<String>? onHashtagTap,
}) {
  final text = msg.text;
  final baseStyle = TextStyle(
    color: p.textPrimary,
    fontSize: 13.5,
    height: 1.38,
    fontFamily: fontFamily,
    fontFamilyFallback: ExteraTypography.fallbackChain,
  );
  if (text.isEmpty) {
    return const TextSpan(text: '');
  }
  if (msg.entities.isEmpty) {
    return TextSpan(
      children: buildAppleEmojiSpans(text, style: baseStyle),
    );
  }
  final len = text.length;
  final customEmojiRanges = <({int start, int end, int docId})>[];
  final boundaries = <int>{0, len};
  for (final e in msg.entities) {
    final s = e.offset.clamp(0, len);
    final end = (e.offset + e.length).clamp(0, len);
    if (s >= end) continue;
    boundaries.add(s);
    boundaries.add(end);
    if (e.type == 'custom_emoji' && store != null) {
      final docId = int.tryParse(e.data) ?? 0;
      if (docId != 0) {
        customEmojiRanges.add((start: s, end: end, docId: docId));
      }
    }
  }
  final pts = boundaries.toList()..sort();
  final spans = <InlineSpan>[];
  var skipUntil = 0;
  for (var i = 0; i < pts.length - 1; i++) {
    final a = pts[i];
    final b = pts[i + 1];
    if (a >= b || a < skipUntil) continue;
    ({int start, int end, int docId})? customMatch;
    for (final c in customEmojiRanges) {
      if (c.start == a) {
        customMatch = c;
        break;
      }
    }
    if (customMatch != null && store != null) {
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: AnimatedCustomEmoji(
              store: store,
              docId: customMatch.docId,
              size: 17,
            ),
          ),
        ),
      );
      skipUntil = customMatch.end;
      continue;
    }

    var bold = false;
    var italic = false;
    var underline = false;
    var strike = false;
    var code = false;
    var link = false;
    String? urlTarget;
    String? hashtagTarget;
    for (final e in msg.entities) {
      if (e.offset <= a && (e.offset + e.length) >= b) {
        switch (e.type) {
          case 'bold':
            bold = true;
            break;
          case 'italic':
            italic = true;
            break;
          case 'underline':
            underline = true;
            break;
          case 'strike':
            strike = true;
            break;
          case 'code':
          case 'pre':
            code = true;
            break;
          case 'url':
            link = true;
            final raw = text.substring(
              e.offset.clamp(0, len),
              (e.offset + e.length).clamp(0, len),
            );
            urlTarget = raw.contains('://') ? raw : 'https://$raw';
            break;
          case 'text_url':
          case 'custom_url':
            link = true;
            if (e.data.isNotEmpty) {
              urlTarget = e.data;
            }
            break;
          case 'mention':
            link = true;
            final raw = text.substring(
              e.offset.clamp(0, len),
              (e.offset + e.length).clamp(0, len),
            ).trim();
            final handle = raw.startsWith('@') ? raw.substring(1) : raw;
            if (handle.isNotEmpty) {
              urlTarget = 'https://t.me/$handle';
            }
            break;
          case 'hashtag':
            link = true;
            hashtagTarget = text.substring(
              e.offset.clamp(0, len),
              (e.offset + e.length).clamp(0, len),
            ).trim();
            break;
        }
      }
    }
    final decs = <TextDecoration>[
      if (underline || link) TextDecoration.underline,
      if (strike) TextDecoration.lineThrough,
    ];
    final segStyle = baseStyle.copyWith(
      color: link ? p.accent : p.textPrimary,
      fontWeight: bold ? FontWeight.w700 : null,
      fontStyle: italic ? FontStyle.italic : null,
      fontFamily: code ? 'monospace' : fontFamily,
      decoration: decs.isEmpty ? null : TextDecoration.combine(decs),
    );
    final chunk = text.substring(a, b);
    if (link && ((urlTarget != null && onOpenUrl != null) || (hashtagTarget != null && onHashtagTap != null))) {
      final rec = TapGestureRecognizer()
        ..onTap = () {
          if (urlTarget != null && onOpenUrl != null) {
            onOpenUrl(urlTarget);
          } else if (hashtagTarget != null && onHashtagTap != null) {
            onHashtagTap(hashtagTarget);
          }
        };
      recognizersOut?.add(rec);
      spans.add(
        TextSpan(
          text: chunk,
          style: segStyle,
          recognizer: rec,
        ),
      );
    } else if (code) {
      spans.add(TextSpan(text: chunk, style: segStyle));
    } else {
      spans.addAll(buildAppleEmojiSpans(chunk, style: segStyle));
    }
  }
  return TextSpan(children: spans);
}
