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

class _EditHistoryModal extends StatelessWidget {
  const _EditHistoryModal({
    required this.store,
    required this.message,
  });

  final ChatStore store;
  final ChatMessage message;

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
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final entries = store.editHistoryFor(message.peerId, message.msgId);
        final surfaceStyle =
            config.glassSurfaceStyle == GlassSurfaceStyle.solid
                ? GlassSurfaceStyle.frosted
                : config.glassSurfaceStyle;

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
            width: 460,
            height: 520,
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
                              '${entries.length} recorded versions',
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
                Divider(height: 1, color: p.divider),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: <Widget>[
                      _VersionCard(
                        palette: p,
                        fontFamily: fontFamily,
                        badge: 'Current',
                        timestamp: _formatTs(
                          message.editDate > 0 ? message.editDate : message.date,
                        ),
                        text: message.text,
                        mediaLabel: message.mediaLabel,
                        highlighted: true,
                        onCopy: () {
                          Clipboard.setData(ClipboardData(text: message.text));
                          store.showToast('Copied version');
                        },
                      ),
                      if (entries.isEmpty && message.editHistoryCount > 0)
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
                      else
                        for (var i = 0; i < entries.length; i++) ...<Widget>[
                          const SizedBox(height: 10),
                          _VersionCard(
                            palette: p,
                            fontFamily: fontFamily,
                            badge: 'Version ${entries.length - i}',
                            timestamp: _formatTs(entries[i].editedAt),
                            text: entries[i].prevText,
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
        );
      },
    );
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.palette,
    required this.fontFamily,
    required this.badge,
    required this.timestamp,
    required this.text,
    required this.mediaLabel,
    required this.highlighted,
    required this.onCopy,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String badge;
  final String timestamp;
  final String text;
  final String mediaLabel;
  final bool highlighted;
  final VoidCallback onCopy;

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
          if (text.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            SelectableText(
              text,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13.5,
                height: 1.32,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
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
