import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

Future<void> showEditHistoryModal(
  BuildContext context,
  ChatStore store,
  ChatMessage message,
) {
  store.requestEditHistory(message.peerId, message.msgId);
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => _EditHistoryModal(
      store: store,
      message: message,
    ),
  );
}

class _EditHistoryModal extends StatefulWidget {
  const _EditHistoryModal({
    required this.store,
    required this.message,
  });

  final ChatStore store;
  final ChatMessage message;

  @override
  State<_EditHistoryModal> createState() => _EditHistoryModalState();
}

class _EditHistoryModalState extends State<_EditHistoryModal> {
  bool _loaded = false;
  Timer? _timeoutTimer;

  @override
  void initState() {
    super.initState();
    widget.store.messagesTick.addListener(_onMessagesTick);
    _checkLoaded();
    if (!_loaded) {
      _timeoutTimer = Timer(const Duration(seconds: 2), () {
        if (mounted && !_loaded) {
          setState(() => _loaded = true);
        }
      });
    }
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    widget.store.messagesTick.removeListener(_onMessagesTick);
    super.dispose();
  }

  void _checkLoaded() {
    final entries = widget.store.editHistoryFor(
      widget.message.peerId,
      widget.message.msgId,
    );
    if (!identical(entries, const <EditHistoryEntry>[])) {
      _loaded = true;
      _timeoutTimer?.cancel();
    }
  }

  void _onMessagesTick() {
    if (!mounted) {
      return;
    }
    final wasLoaded = _loaded;
    _checkLoaded();
    if (!wasLoaded && _loaded) {
      setState(() {});
    }
  }

  static String _formatTs(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return '$dd.$mo $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final message = widget.message;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final entries = store.editHistoryFor(message.peerId, message.msgId);
        final isLoaded =
            _loaded || !identical(entries, const <EditHistoryEntry>[]);
        final surfaceStyle =
            config.glassSurfaceStyle == GlassSurfaceStyle.solid
                ? GlassSurfaceStyle.frosted
                : config.glassSurfaceStyle;

        final screen = MediaQuery.sizeOf(context);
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
                width: math.min(460.0, math.max(240.0, screen.width - 48)),
                height: math.min(520.0, math.max(260.0, screen.height - 48)),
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
                            child: SolarIcon(
                              'history',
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
                                  'Edit History',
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
                                  '${entries.length} recorded ${entries.length == 1 ? 'version' : 'versions'}',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _CloseCircleButton(
                            palette: p,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ),
                    Container(height: 1, color: p.divider),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: <Widget>[
                          _VersionCard(
                            palette: p,
                            fontFamily: fontFamily,
                            badge: 'Current',
                            timestamp: _formatTs(
                              message.editDate > 0
                                  ? message.editDate
                                  : message.date,
                            ),
                            text: message.text,
                            previousText: entries.isNotEmpty
                                ? entries.first.prevText
                                : null,
                            mediaLabel: message.mediaLabel,
                            highlighted: true,
                            onCopy: () {
                              Clipboard.setData(
                                ClipboardData(text: message.text),
                              );
                              store.showToast('Copied version');
                            },
                          ),
                          if (entries.isEmpty && !isLoaded)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28),
                              child: Center(
                                child: ExteraM3Loader(
                                  color: p.accent,
                                  size: 28,
                                  enabled: config.newLoadingStyle,
                                ),
                              ),
                            )
                          else if (entries.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28),
                              child: Center(
                                child: Text(
                                  'No earlier versions recorded',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 13.0,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            )
                          else
                            for (var i = 0; i < entries.length; i++) ...<Widget>[
                              const SizedBox(height: 10),
                              _VersionCard(
                                palette: p,
                                fontFamily: fontFamily,
                                badge: 'Version ${entries.length - i}',
                                timestamp: _formatTs(entries[i].editedAt),
                                text: entries[i].prevText,
                                previousText: (i + 1 < entries.length)
                                    ? entries[i + 1].prevText
                                    : null,
                                mediaLabel: entries[i].prevMediaLabel,
                                highlighted: false,
                                onCopy: () {
                                  Clipboard.setData(
                                    ClipboardData(text: entries[i].prevText),
                                  );
                                  store.showToast('Copied version');
                                },
                              ),
                            ],
                        ],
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

class _DiffOp {
  const _DiffOp(this.kind, this.token);

  final int kind; // -1 removed, 0 equal, 1 added
  final String token;
}

List<_DiffOp> _computeWordDiff(String previous, String current) {
  final tokenRegex = RegExp(r'\S+|\s+');
  final a = tokenRegex.allMatches(previous).map((m) => m.group(0)!).toList();
  final b = tokenRegex.allMatches(current).map((m) => m.group(0)!).toList();
  if (a.isEmpty) {
    return b.map((t) => _DiffOp(1, t)).toList(growable: false);
  }
  if (b.isEmpty) {
    return a.map((t) => _DiffOp(-1, t)).toList(growable: false);
  }
  // Cap DP table size on very large edits to keep modal opening instant.
  if (a.length * b.length > 60000) {
    return <_DiffOp>[
      _DiffOp(-1, previous),
      const _DiffOp(0, ' '),
      _DiffOp(1, current),
    ];
  }
  final n = a.length;
  final m = b.length;
  final dp = List<List<int>>.generate(
    n + 1,
    (_) => List<int>.filled(m + 1, 0),
    growable: false,
  );
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      if (a[i] == b[j]) {
        dp[i][j] = dp[i + 1][j + 1] + 1;
      } else {
        final down = dp[i + 1][j];
        final right = dp[i][j + 1];
        dp[i][j] = down >= right ? down : right;
      }
    }
  }
  final ops = <_DiffOp>[];
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      ops.add(_DiffOp(0, a[i]));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      ops.add(_DiffOp(-1, a[i]));
      i++;
    } else {
      ops.add(_DiffOp(1, b[j]));
      j++;
    }
  }
  while (i < n) {
    ops.add(_DiffOp(-1, a[i++]));
  }
  while (j < m) {
    ops.add(_DiffOp(1, b[j++]));
  }
  return ops;
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.palette,
    required this.fontFamily,
    required this.badge,
    required this.timestamp,
    required this.text,
    required this.previousText,
    required this.mediaLabel,
    required this.highlighted,
    required this.onCopy,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String badge;
  final String timestamp;
  final String text;
  final String? previousText;
  final String mediaLabel;
  final bool highlighted;
  final VoidCallback onCopy;

  Widget _buildBodyText(ExteraPalette p) {
    final baseStyle = TextStyle(
      color: p.textPrimary,
      fontSize: 13.5,
      height: 1.32,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    if (previousText == null || previousText == text) {
      return SelectableText(text, style: baseStyle);
    }
    final ops = _computeWordDiff(previousText!, text);
    final addedBg = const Color(0xFF34C759).withValues(alpha: p.isDark ? 0.24 : 0.18);
    final addedFg = p.isDark ? const Color(0xFF6EE787) : const Color(0xFF15803D);
    final removedBg = const Color(0xFFFF3B30).withValues(alpha: p.isDark ? 0.22 : 0.15);
    final removedFg = p.isDark ? const Color(0xFFFF7A70) : const Color(0xFFB91C1C);

    final spans = <InlineSpan>[
      for (final op in ops)
        if (op.kind == 0)
          TextSpan(text: op.token)
        else if (op.kind == 1)
          TextSpan(
            text: op.token,
            style: TextStyle(
              color: op.token.trim().isEmpty ? null : addedFg,
              backgroundColor: op.token.trim().isEmpty ? null : addedBg,
              fontWeight: op.token.trim().isEmpty ? null : FontWeight.w600,
            ),
          )
        else
          TextSpan(
            text: op.token,
            style: TextStyle(
              color: op.token.trim().isEmpty ? null : removedFg,
              backgroundColor: op.token.trim().isEmpty ? null : removedBg,
              decoration:
                  op.token.trim().isEmpty ? null : TextDecoration.lineThrough,
              decorationColor: removedFg,
            ),
          ),
    ];

    return SelectableText.rich(
      TextSpan(style: baseStyle, children: spans),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(18),
        border: highlighted
            ? Border.all(color: p.accent.withValues(alpha: 0.45), width: 1)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: highlighted ? p.accentSoft : p.hoverRow,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    color: highlighted ? p.accent : p.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                timestamp,
                style: TextStyle(
                  color: p.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
              const Spacer(),
              if (text.isNotEmpty)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onCopy,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: SolarIcon(
                        'copy',
                        size: 15,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (mediaLabel.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              mediaLabel,
              style: TextStyle(
                color: p.accent,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
          ],
          if (text.isNotEmpty || (previousText != null && previousText!.isNotEmpty)) ...<Widget>[
            const SizedBox(height: 8),
            _buildBodyText(p),
          ],
        ],
      ),
    );
  }
}

class _CloseCircleButton extends StatefulWidget {
  const _CloseCircleButton({
    required this.palette,
    required this.onTap,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_CloseCircleButton> createState() => _CloseCircleButtonState();
}

class _CloseCircleButtonState extends State<_CloseCircleButton> {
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
