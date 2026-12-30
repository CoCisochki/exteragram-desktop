import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'extera_m3_controls.dart';
import 'solar_icon.dart';

class InstantViewModal {
  const InstantViewModal._();

  static Future<void> show(
    BuildContext context,
    ChatStore store,
    String url, {
    int hash = 0,
  }) {
    store.loadInstantView(url, hash: hash);
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _InstantViewDialog(
        store: store,
        initialUrl: url,
        initialHash: hash,
      ),
    );
  }
}

class _InstantViewDialog extends StatefulWidget {
  const _InstantViewDialog({
    required this.store,
    required this.initialUrl,
    required this.initialHash,
  });

  final ChatStore store;
  final String initialUrl;
  final int initialHash;

  @override
  State<_InstantViewDialog> createState() => _InstantViewDialogState();
}

class _InstantViewDialogState extends State<_InstantViewDialog> {
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _anchorKeys = <String, GlobalKey>{};
  final Set<String> _expandedKeys = <String>{};
  final Set<String> _initializedExpandKeys = <String>{};
  final Set<String> _copiedCodeKeys = <String>{};
  final Set<int> _requestedDocIds = <int>{};
  final Map<String, TapGestureRecognizer> _recognizerCache =
      <String, TapGestureRecognizer>{};
  double _fontScale = 1.0;
  int _readerThemeIdx = 0; // 0: Auto, 1: Light, 2: Sepia, 3: Dark

  static const ExteraPalette _kSepiaPalette = ExteraPalette(
    mode: ExteraThemeMode.day,
    brightness: Brightness.light,
    windowBg: Color(0xFFF4ECD8),
    settingsCanvas: Color(0xFFF4ECD8),
    settingsCard: Color(0xFFEDE2C7),
    railBg: Color(0xFFECE0C4),
    railActiveBg: Color(0xFFE2D3AE),
    headerBg: Color(0xFFEDE2C7),
    composerBg: Color(0xFFEDE2C7),
    searchBg: Color(0xFFE6D9B8),
    cardBg: Color(0xFFFAF4E4),
    elevatedBg: Color(0xFFFAF4E4),
    chatCanvas: Color(0xFFF4ECD8),
    wallpaperColors: <Color>[
      Color(0xFFF4ECD8),
      Color(0xFFEDE2C7),
      Color(0xFFE6D9B8),
      Color(0xFFDFD0AC),
    ],
    inBubble: Color(0xFFFAF4E4),
    outBubble: Color(0xFF8C5B2B),
    outBubbleGradientTop: Color(0xFFA6703B),
    serviceBg: Color(0xD8EDE2C7),
    serviceText: Color(0xFF4A3B28),
    selectedRowSoft: Color(0x143E3121),
    selectedRowSolid: Color(0xFF8C5B2B),
    hoverRow: Color(0x103E3121),
    pinnedRow: Color(0x0A3E3121),
    divider: Color(0xFFD9CBA8),
    hairlineGlare: Color(0x1A3E3121),
    textPrimary: Color(0xFF3E3121),
    textSecondary: Color(0xFF6E5A40),
    textMuted: Color(0xFF8E7B61),
    inTime: Color(0xFF8E7B61),
    outTime: Color(0xFFEEDCC4),
    outCheck: Color(0xF5FFFFFF),
    outText: Color(0xFFFFFFFF),
    inReplyLine: Color(0xFF8C5B2B),
    outReplyLine: Color(0xFFFFFFFF),
    accent: Color(0xFF8C5B2B),
    accentSoft: Color(0x1F8C5B2B),
    unreadBadge: Color(0xFF8C5B2B),
    mutedBadge: Color(0xFFB3A284),
    onlineDot: Color(0xFF8C5B2B),
    danger: Color(0xFFC04848),
  );

  @override
  void dispose() {
    for (final r in _recognizerCache.values) {
      r.dispose();
    }
    _recognizerCache.clear();
    _scrollController.dispose();
    super.dispose();
  }

  GlobalKey _anchorKeyFor(String name) =>
      _anchorKeys.putIfAbsent(name, GlobalKey.new);

  ExteraPalette _resolveReaderPalette(ExteraPalette base) {
    return switch (_readerThemeIdx) {
      1 => ExteraPalette.day,
      2 => _kSepiaPalette,
      3 => ExteraPalette.night,
      _ => base,
    };
  }

  void _ensureDocThumb(int docId) {
    if (docId == 0 || !_requestedDocIds.add(docId)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.store.ensureDocThumbById(docId);
      }
    });
  }

  void _showMediaOverlay(InstantViewBlock block, ExteraPalette p, String ff) {
    final bytes =
        block.docId != 0 ? widget.store.docThumbById(block.docId) : null;
    if (bytes == null) {
      if (block.url.isNotEmpty) {
        _handleLinkTap(block.url);
      }
      return;
    }
    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black87,
      builder: (ctx) => Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(ctx).pop(),
              ),
            ),
            Center(
              child: InteractiveViewer(
                maxScale: 4.0,
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                ),
              ),
            ),
            if (block.caption.isNotEmpty || block.text.isNotEmpty)
              Positioned(
                left: 24,
                right: 24,
                bottom: 24,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      block.caption.isNotEmpty ? block.caption : block.text,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.0,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 20,
              right: 20,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(ctx).pop(),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const SolarIcon(
                    'close',
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _scrollToAnchor(String anchorName) {
    final key = _anchorKeys[anchorName];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _handleLinkTap(String rawUrl) {
    final url = rawUrl.trim();
    if (url.isEmpty) {
      return;
    }
    if (url.startsWith('#')) {
      _scrollToAnchor(url.substring(1));
      return;
    }
    final pageUrl = widget.store.instantViewPage.url;
    final hashIdx = url.indexOf('#');
    if (hashIdx > 0 && pageUrl.isNotEmpty) {
      final base = url.substring(0, hashIdx);
      final currentBase = pageUrl.split('#').first;
      if (base == currentBase) {
        _scrollToAnchor(url.substring(hashIdx + 1));
        return;
      }
    }
    if (url.contains('t.me/iv?') || url.contains('telegra.ph/')) {
      widget.store.loadInstantView(url);
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      return;
    }
    unawaited(openExternalUrl(url));
  }

  String _formatDate(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000);
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final m = months[(dt.month - 1).clamp(0, 11)];
    return '$m ${dt.day}, ${dt.year}';
  }

  String _formatViews(int views) {
    if (views <= 0) {
      return '';
    }
    if (views >= 1000000) {
      return '${(views / 1000000).toStringAsFixed(1)}M views';
    }
    if (views >= 1000) {
      return '${(views / 1000).toStringAsFixed(1)}K views';
    }
    return '${formatGroupedInt(views)} views';
  }

  TextSpan _buildRichSpan(
    String text,
    List<MessageEntity> entities,
    TextStyle baseStyle,
    ExteraPalette p,
  ) {
    if (text.isEmpty || entities.isEmpty) {
      return TextSpan(text: text, style: baseStyle);
    }
    final len = text.length;
    final cuts = <int>{0, len};
    for (final e in entities) {
      final start = e.offset.clamp(0, len);
      final end = (e.offset + e.length).clamp(0, len);
      if (end > start) {
        cuts.add(start);
        cuts.add(end);
      }
    }
    final sorted = cuts.toList()..sort();
    final spans = <InlineSpan>[];
    for (var i = 0; i + 1 < sorted.length; i++) {
      final s = sorted[i];
      final e = sorted[i + 1];
      if (e <= s) {
        continue;
      }
      var style = baseStyle;
      String? linkUrl;
      for (final ent in entities) {
        if (ent.offset <= s && ent.offset + ent.length >= e) {
          switch (ent.type) {
            case 'bold':
              style = style.copyWith(fontWeight: FontWeight.w700);
              break;
            case 'italic':
              style = style.copyWith(fontStyle: FontStyle.italic);
              break;
            case 'underline':
              style = style.copyWith(decoration: TextDecoration.underline);
              break;
            case 'strikethrough':
            case 'strike':
              style = style.copyWith(decoration: TextDecoration.lineThrough);
              break;
            case 'code':
            case 'pre':
              style = style.copyWith(
                fontFamily: ExteraTypography.monoFamily,
                backgroundColor: p.isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
              );
              break;
            case 'text_url':
            case 'textUrl':
              linkUrl = ent.data.isNotEmpty ? ent.data : text.substring(s, e);
              style = style.copyWith(
                color: p.accent,
                decoration: TextDecoration.underline,
                decorationColor: p.accent.withValues(alpha: 0.5),
              );
              break;
            case 'url':
              linkUrl = text.substring(s, e);
              style = style.copyWith(
                color: p.accent,
                decoration: TextDecoration.underline,
                decorationColor: p.accent.withValues(alpha: 0.5),
              );
              break;
            case 'mention':
              final raw = text.substring(s, e).replaceFirst('@', '');
              if (raw.isNotEmpty) {
                linkUrl = 'https://t.me/$raw';
              }
              style = style.copyWith(color: p.accent);
              break;
            default:
              break;
          }
        }
      }
      TapGestureRecognizer? recognizer;
      if (linkUrl != null && linkUrl.isNotEmpty) {
        final captured = linkUrl;
        recognizer = _recognizerCache.putIfAbsent(
          captured,
          () => TapGestureRecognizer()..onTap = () => _handleLinkTap(captured),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(s, e),
          style: style,
          recognizer: recognizer,
        ),
      );
    }
    return TextSpan(children: spans, style: baseStyle);
  }

  Widget _buildRichText(
    String text,
    List<MessageEntity> entities,
    TextStyle style,
    ExteraPalette p, {
    TextAlign textAlign = TextAlign.start,
  }) {
    return SelectableText.rich(
      _buildRichSpan(text, entities, style, p),
      textAlign: textAlign,
    );
  }

  Widget _buildBlocksColumn(
    List<InstantViewBlock> blocks,
    ExteraPalette p,
    String fontFamily, {
    required String prefix,
    bool compact = false,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < blocks.length; i++) ...<Widget>[
          if (i > 0) SizedBox(height: compact ? 8 : 12),
          _buildBlock(
            blocks[i],
            p,
            fontFamily,
            blockKey: '$prefix:$i:${blocks[i].type}',
          ),
        ],
      ],
    );
  }

  Widget _buildBlock(
    InstantViewBlock block,
    ExteraPalette p,
    String fontFamily, {
    required String blockKey,
  }) {
    final kind = block.type.trim().toLowerCase();
    final bodyStyle = TextStyle(
      color: p.textPrimary,
      fontSize: 14.5 * _fontScale,
      height: 1.55,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );

    switch (kind) {
      case 'heading':
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'title':
      case 'subtitle':
      case 'kicker':
      case 'header':
        final isPrimary = kind == 'h1' || kind == 'title' || kind == 'heading';
        final isKicker = kind == 'kicker';
        final fontSize = (isPrimary
                ? 20.0
                : (kind == 'h2' || kind == 'header'
                    ? 17.5
                    : (isKicker ? 12.0 : 15.5))) *
            _fontScale;
        final textWidget = _buildRichText(
          block.text,
          block.entities,
          TextStyle(
            color: isKicker ? p.accent : p.textPrimary,
            fontSize: fontSize,
            fontWeight: isKicker ? FontWeight.w600 : FontWeight.w700,
            height: 1.3,
            letterSpacing: isKicker ? 0.5 : 0.0,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
          p,
        );
        if (block.name.isNotEmpty) {
          return KeyedSubtree(
            key: _anchorKeyFor(block.name),
            child: textWidget,
          );
        }
        return textWidget;

      case 'paragraph':
      case 'p':
      case 'text':
        if (block.text.isEmpty && block.children.isNotEmpty) {
          return _buildBlocksColumn(
            block.children,
            p,
            fontFamily,
            prefix: blockKey,
          );
        }
        return _buildRichText(block.text, block.entities, bodyStyle, p);

      case 'footer':
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(height: 1, color: p.divider),
              const SizedBox(height: 8),
              _buildRichText(
                block.text,
                block.entities,
                bodyStyle.copyWith(color: p.textSecondary, fontSize: 12.5),
                p,
              ),
            ],
          ),
        );

      case 'author_date':
      case 'authordate':
        final dateStr = _formatDate(block.date);
        final parts = <String>[
          if (block.author.isNotEmpty) block.author,
          if (dateStr.isNotEmpty) dateStr,
          if (block.author.isEmpty && dateStr.isEmpty && block.text.isNotEmpty)
            block.text,
        ];
        return Row(
          children: <Widget>[
            SolarIcon('profile', size: 14, color: p.textSecondary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                parts.join('  •  '),
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.8,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ],
        );

      case 'code':
      case 'preformatted':
        final copied = _copiedCodeKeys.contains(blockKey);
        return Container(
          decoration: BoxDecoration(
            color: p.isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.045),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 4),
                child: Row(
                  children: <Widget>[
                    SolarIcon('code', size: 14, color: p.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        block.language.isNotEmpty ? block.language : 'Code',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: ExteraTypography.monoFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: block.text));
                          setState(() => _copiedCodeKeys.add(blockKey));
                          widget.store.showToast('Code copied');
                          Timer(const Duration(seconds: 2), () {
                            if (mounted) {
                              setState(() => _copiedCodeKeys.remove(blockKey));
                            }
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              SolarIcon(
                                copied ? 'check' : 'copy',
                                size: 13,
                                color: p.accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                copied ? 'Copied' : 'Copy',
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(height: 1, color: p.divider),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(12),
                child: SelectableText(
                  block.text,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.8,
                    height: 1.45,
                    fontFamily: ExteraTypography.monoFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
        );

      case 'divider':
      case 'hr':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Container(height: 1, color: p.divider),
        );

      case 'anchor':
        if (block.name.isEmpty) {
          return const SizedBox.shrink();
        }
        return SizedBox(key: _anchorKeyFor(block.name), height: 1);

      case 'list':
      case 'ordered_list':
      case 'unordered_list':
        final ordered = kind == 'ordered_list' ||
            block.language.toLowerCase() == 'ordered' ||
            block.open;
        if (block.children.isNotEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0; i < block.children.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(
                        width: 24,
                        child: Text(
                          ordered ? '${i + 1}.' : '•',
                          style: bodyStyle.copyWith(
                            color: p.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        child: _buildBlock(
                          block.children[i],
                          p,
                          fontFamily,
                          blockKey: '$blockKey:li:$i',
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var i = 0; i < block.items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 24,
                      child: Text(
                        ordered ? '${i + 1}.' : '•',
                        style: bodyStyle.copyWith(
                          color: p.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SelectableText(
                        block.items[i],
                        style: bodyStyle,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );

      case 'pullquote':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            border: Border.symmetric(
              horizontal: BorderSide(color: p.accent.withValues(alpha: 0.45)),
            ),
          ),
          child: Column(
            children: <Widget>[
              if (block.text.isNotEmpty)
                _buildRichText(
                  block.text,
                  block.entities,
                  bodyStyle.copyWith(
                    fontSize: 16.0,
                    fontStyle: FontStyle.italic,
                    height: 1.45,
                  ),
                  p,
                  textAlign: TextAlign.center,
                ),
              if (block.caption.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  '— ${block.caption}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ],
          ),
        );

      case 'quote':
      case 'blockquote':
        final hasCollapsible = !block.open &&
            (block.children.length > 2 || block.text.length > 280);
        if (!_initializedExpandKeys.contains(blockKey)) {
          _initializedExpandKeys.add(blockKey);
          if (block.open || !hasCollapsible) {
            _expandedKeys.add(blockKey);
          }
        }
        final expanded = _expandedKeys.contains(blockKey);
        return Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
          decoration: BoxDecoration(
            color: p.accent.withValues(alpha: 0.08),
            borderRadius: const BorderRadius.only(
              topRight: Radius.circular(10),
              bottomRight: Radius.circular(10),
            ),
            border: Border(left: BorderSide(color: p.accent, width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (block.text.isNotEmpty)
                _buildRichText(
                  !expanded && block.text.length > 220
                      ? '${block.text.substring(0, 220)}...'
                      : block.text,
                  !expanded && block.text.length > 220
                      ? const <MessageEntity>[]
                      : block.entities,
                  bodyStyle.copyWith(fontSize: 13.8),
                  p,
                ),
              if (block.children.isNotEmpty) ...<Widget>[
                if (block.text.isNotEmpty) const SizedBox(height: 6),
                _buildBlocksColumn(
                  expanded ? block.children : block.children.take(2).toList(),
                  p,
                  fontFamily,
                  prefix: blockKey,
                  compact: true,
                ),
              ],
              if (block.caption.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  block.caption,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.0,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
              if (hasCollapsible) ...<Widget>[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => setState(() {
                        if (expanded) {
                          _expandedKeys.remove(blockKey);
                        } else {
                          _expandedKeys.add(blockKey);
                        }
                      }),
                      child: Text(
                        expanded ? 'Collapse quote' : 'Expand quote',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );

      case 'photo':
      case 'image':
        return _buildMediaCard(
          block,
          p,
          fontFamily,
          icon: 'photo',
          label: 'Photo',
        );

      case 'video':
        return _buildMediaCard(
          block,
          p,
          fontFamily,
          icon: 'video',
          label: 'Video',
          showPlayOverlay: true,
        );

      case 'audio':
      case 'voice':
        return _buildAttachmentBar(
          p,
          fontFamily,
          icon: 'voice',
          title: block.name.isNotEmpty
              ? block.name
              : (block.text.isNotEmpty ? block.text : 'Audio'),
          subtitle: block.caption,
          url: block.url,
        );

      case 'file':
      case 'document':
        return _buildAttachmentBar(
          p,
          fontFamily,
          icon: 'file',
          title: block.name.isNotEmpty
              ? block.name
              : (block.text.isNotEmpty ? block.text : 'Document'),
          subtitle: block.caption,
          url: block.url,
        );

      case 'grouped_media':
      case 'groupedmedia':
      case 'slideshow':
      case 'collage':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: 200,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: block.children.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, idx) => SizedBox(
                  width: 260,
                  child: _buildBlock(
                    block.children[idx],
                    p,
                    fontFamily,
                    blockKey: '$blockKey:gm:$idx',
                  ),
                ),
              ),
            ),
            if (block.caption.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                block.caption,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ],
        );

      case 'embed':
      case 'embed_post':
      case 'embedpost':
      case 'map':
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  SolarIcon('link', size: 16, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      block.author.isNotEmpty
                          ? block.author
                          : (block.name.isNotEmpty ? block.name : 'Embedded Content'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  if (block.url.isNotEmpty)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => _handleLinkTap(block.url),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              SolarIcon('external', size: 13, color: p.accent),
                              const SizedBox(width: 4),
                              Text(
                                'Open',
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (block.text.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                _buildRichText(
                  block.text,
                  block.entities,
                  bodyStyle.copyWith(fontSize: 13.5),
                  p,
                ),
              ],
              if (block.children.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                _buildBlocksColumn(
                  block.children,
                  p,
                  fontFamily,
                  prefix: blockKey,
                  compact: true,
                ),
              ],
            ],
          ),
        );

      case 'channel':
        final title = block.channelTitle.isNotEmpty
            ? block.channelTitle
            : (block.text.isNotEmpty ? block.text : 'Telegram Channel');
        final handle = block.channelUsername.isNotEmpty
            ? '@${block.channelUsername}'
            : block.url;
        return MouseRegion(
          cursor: (block.channelPeerId != 0 || block.url.isNotEmpty)
              ? SystemMouseCursors.click
              : MouseCursor.defer,
          child: GestureDetector(
            onTap: () {
              if (block.channelPeerId != 0) {
                widget.store.openChat(block.channelPeerId);
                Navigator.of(context).pop();
              } else if (block.url.isNotEmpty) {
                _handleLinkTap(block.url);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: p.accentSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.accent.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: SolarIcon('channel', size: 18, color: p.onAccent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (handle.isNotEmpty)
                          Text(
                            handle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 12.0,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                      ],
                    ),
                  ),
                  SolarIcon('chevron_right', size: 16, color: p.accent),
                ],
              ),
            ),
          ),
        );

      case 'math':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: p.isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.black.withValues(alpha: 0.035),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.divider),
          ),
          alignment: Alignment.center,
          child: SelectableText(
            block.text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 14.0,
              fontFamily: ExteraTypography.monoFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        );

      case 'table':
        return _buildTableBlock(block, p, fontFamily);

      case 'details':
        if (!_initializedExpandKeys.contains(blockKey)) {
          _initializedExpandKeys.add(blockKey);
          if (block.open) {
            _expandedKeys.add(blockKey);
          }
        }
        final open = _expandedKeys.contains(blockKey);
        return Container(
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() {
                    if (open) {
                      _expandedKeys.remove(blockKey);
                    } else {
                      _expandedKeys.add(blockKey);
                    }
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            block.text.isNotEmpty ? block.text : 'Details',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.8,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        SolarIcon(
                          open ? 'arrow_down' : 'chevron_right',
                          size: 16,
                          color: p.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (open && block.children.isNotEmpty) ...<Widget>[
                Container(height: 1, color: p.divider),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: _buildBlocksColumn(
                    block.children,
                    p,
                    fontFamily,
                    prefix: blockKey,
                    compact: true,
                  ),
                ),
              ],
            ],
          ),
        );

      case 'related_articles':
      case 'relatedarticles':
      case 'related':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              block.text.isNotEmpty ? block.text : 'Related Articles',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.4,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 8),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: 14,
              children: <Widget>[
                for (final child in block.children)
                  MouseRegion(
                    cursor: child.url.isNotEmpty
                        ? SystemMouseCursors.click
                        : MouseCursor.defer,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: child.url.isNotEmpty
                          ? () => _handleLinkTap(child.url)
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    child.text.isNotEmpty
                                        ? child.text
                                        : child.url,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                  if (child.author.isNotEmpty)
                                    Text(
                                      child.author,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 11.8,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            SolarIcon(
                              'chevron_right',
                              size: 16,
                              color: p.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                for (final item in block.items)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Text(
                      item,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.2,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );

      default:
        if (block.children.isNotEmpty) {
          return _buildBlocksColumn(
            block.children,
            p,
            fontFamily,
            prefix: blockKey,
          );
        }
        if (block.text.isNotEmpty) {
          return _buildRichText(block.text, block.entities, bodyStyle, p);
        }
        return const SizedBox.shrink();
    }
  }

  Widget _buildMediaCard(
    InstantViewBlock block,
    ExteraPalette p,
    String fontFamily, {
    required String icon,
    required String label,
    bool showPlayOverlay = false,
  }) {
    final aspect = (block.width > 0 && block.height > 0)
        ? (block.width / block.height).clamp(0.6, 2.4)
        : 16.0 / 9.0;

    Widget buildMediaBody(Uint8List? bytes) {
      return AspectRatio(
        aspectRatio: aspect,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (bytes != null)
              Image.memory(
                bytes,
                cacheWidth: 960,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              )
            else
              Container(
                color: p.isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.045),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SolarIcon(icon, size: 28, color: p.textSecondary),
                    const SizedBox(height: 6),
                    Text(
                      block.url.isNotEmpty ? 'Open $label' : label,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            if (showPlayOverlay)
              Center(
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const SolarIcon(
                    'play',
                    size: 20,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    if (block.docId != 0) {
      _ensureDocThumb(block.docId);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MouseRegion(
          cursor: (block.docId != 0 || block.url.isNotEmpty)
              ? SystemMouseCursors.click
              : MouseCursor.defer,
          child: GestureDetector(
            onTap: (block.docId != 0 || block.url.isNotEmpty)
                ? () => _showMediaOverlay(block, p, fontFamily)
                : null,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: block.docId != 0
                  ? ValueListenableBuilder<int>(
                      valueListenable:
                          widget.store.docThumbByIdNotifier(block.docId),
                      builder: (_, __, ___) => buildMediaBody(
                        widget.store.docThumbById(block.docId),
                      ),
                    )
                  : buildMediaBody(null),
            ),
          ),
        ),
        if (block.caption.isNotEmpty || block.text.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            block.caption.isNotEmpty ? block.caption : block.text,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.2,
              height: 1.35,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAttachmentBar(
    ExteraPalette p,
    String fontFamily, {
    required String icon,
    required String title,
    required String subtitle,
    required String url,
  }) {
    return MouseRegion(
      cursor: url.isNotEmpty ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        onTap: url.isNotEmpty ? () => _handleLinkTap(url) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.divider),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: SolarIcon(icon, size: 17, color: p.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.4,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.0,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                  ],
                ),
              ),
              if (url.isNotEmpty)
                SolarIcon('external', size: 15, color: p.textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTableBlock(
    InstantViewBlock block,
    ExteraPalette p,
    String fontFamily,
  ) {
    if (block.rows.isEmpty) {
      return const SizedBox.shrink();
    }
    final colCount = block.rows.fold<int>(
      0,
      (maxCols, r) => r.length > maxCols ? r.length : maxCols,
    );
    if (colCount <= 0) {
      return const SizedBox.shrink();
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: p.divider),
          borderRadius: BorderRadius.circular(10),
        ),
        clipBehavior: Clip.antiAlias,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.symmetric(
            inside: BorderSide(color: p.divider),
          ),
          children: <TableRow>[
            for (var r = 0; r < block.rows.length; r++)
              TableRow(
                decoration: BoxDecoration(
                  color: r == 0
                      ? p.accentSoft.withValues(alpha: 0.5)
                      : Colors.transparent,
                ),
                children: <Widget>[
                  for (var c = 0; c < colCount; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: SelectableText(
                        c < block.rows[r].length ? block.rows[r][c] : '',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 12.8,
                          fontWeight:
                              r == 0 ? FontWeight.w600 : FontWeight.w400,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = _resolveReaderPalette(store.palette);
        final cfg = store.config;
        final ff = ExteraTypography.fontFamily(cfg.fontMode);
        final page = store.instantViewPage;
        final activeUrl = page.url.isNotEmpty ? page.url : widget.initialUrl;
        const themeLabels = <String>['Auto', 'Light', 'Sepia', 'Dark'];

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: page.siteName.isNotEmpty ? page.siteName : 'Instant View',
          fontFamily: ff,
          width: 720,
          maxHeight: 780,
          headerActions: <Widget>[
            Tooltip(
              message: 'Decrease text size',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => setState(
                    () => _fontScale = (_fontScale - 0.1).clamp(0.85, 1.45),
                  ),
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: p.hoverRow,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'A-',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w600,
                        fontFamily: ff,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Tooltip(
              message: 'Increase text size',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => setState(
                    () => _fontScale = (_fontScale + 0.1).clamp(0.85, 1.45),
                  ),
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: p.hoverRow,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'A+',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        fontFamily: ff,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: 'Reader theme (${themeLabels[_readerThemeIdx]})',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => setState(
                    () => _readerThemeIdx = (_readerThemeIdx + 1) % 4,
                  ),
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      color: _readerThemeIdx == 0 ? p.hoverRow : p.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      themeLabels[_readerThemeIdx],
                      style: TextStyle(
                        color: _readerThemeIdx == 0 ? p.textPrimary : p.accent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: ff,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: 'Copy Link',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: activeUrl));
                    store.showToast('Link copied');
                  },
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: p.hoverRow,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    alignment: Alignment.center,
                    child: SolarIcon('copy', size: 17, color: p.iconPrimary),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: 'Open in Browser',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => unawaited(openExternalUrl(activeUrl)),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: p.hoverRow,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    alignment: Alignment.center,
                    child:
                        SolarIcon('external', size: 17, color: p.iconPrimary),
                  ),
                ),
              ),
            ),
          ],
          child: Directionality(
            textDirection: page.isRtl ? TextDirection.rtl : TextDirection.ltr,
            child: page.loading
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 64),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          ExteraM3Loader(
                            color: p.accent,
                            size: 28,
                            enabled: store.config.newLoadingStyle,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Loading Instant View...',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.0,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : page.error.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: p.danger.withValues(alpha: 0.11),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: <Widget>[
                                  SolarIcon('info', size: 18, color: p.danger),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      page.error,
                                      style: TextStyle(
                                        color: p.danger,
                                        fontSize: 13.2,
                                        fontFamily: ff,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: ExteraTonalButton(
                                    palette: p,
                                    fontFamily: ff,
                                    icon: 'external',
                                    label: 'Open in Browser',
                                    onTap: () =>
                                        unawaited(openExternalUrl(activeUrl)),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ExteraPrimaryButton(
                                    palette: p,
                                    fontFamily: ff,
                                    label: 'Retry',
                                    onTap: () => store.loadInstantView(
                                      activeUrl,
                                      hash: widget.initialHash,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    : SingleChildScrollView(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            if (page.title.isNotEmpty) ...<Widget>[
                              Text(
                                page.title,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 23.0,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            if (page.subtitle.isNotEmpty) ...<Widget>[
                              Text(
                                page.subtitle,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 15.0,
                                  height: 1.38,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            if (page.author.isNotEmpty ||
                                page.publishedDate > 0 ||
                                page.viewsCount > 0) ...<Widget>[
                              Wrap(
                                spacing: 10,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  if (page.author.isNotEmpty)
                                    Text(
                                      page.author,
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 12.6,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: ff,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  if (page.publishedDate > 0)
                                    Text(
                                      _formatDate(page.publishedDate),
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 12.4,
                                        fontFamily: ff,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  if (page.viewsCount > 0)
                                    Text(
                                      _formatViews(page.viewsCount),
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 12.4,
                                        fontFamily: ff,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (page.title.isNotEmpty ||
                                page.author.isNotEmpty ||
                                page.publishedDate > 0)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: Container(height: 1, color: p.divider),
                              ),
                            if (page.blocks.isEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 32),
                                child: Center(
                                  child: Text(
                                    'No readable content found.',
                                    style: TextStyle(
                                      color: p.textSecondary,
                                      fontSize: 13.5,
                                      fontFamily: ff,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                              )
                            else
                              _buildBlocksColumn(
                                page.blocks,
                                p,
                                ff,
                                prefix: 'root',
                              ),
                            if (page.partial) ...<Widget>[
                              const SizedBox(height: 16),
                              ExteraTonalButton(
                                palette: p,
                                fontFamily: ff,
                                icon: 'external',
                                label: 'View Full Article in Browser',
                                onTap: () =>
                                    unawaited(openExternalUrl(activeUrl)),
                              ),
                            ],
                          ],
                        ),
                      ),
          ),
        );
      },
    );
  }
}
