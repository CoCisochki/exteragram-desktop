import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import 'solar_icon.dart';

const List<({String value, String label})> _kExportFormats =
    <({String value, String label})>[
  (value: 'json', label: 'JSON'),
  (value: 'html', label: 'HTML'),
];

const List<({int value, String label})> _kExportLimits =
    <({int value, String label})>[
  (value: 100, label: '100'),
  (value: 500, label: '500'),
  (value: 2000, label: '2000'),
  (value: 5000, label: '5000'),
  (value: 10000, label: '10000'),
];

Future<void> showChatExportModal(
  BuildContext context,
  ChatStore store,
  int peerId,
  String peerTitle,
) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ChatExportDialog(
      store: store,
      peerId: peerId,
      peerTitle: peerTitle,
    ),
  );
}

class _ChatExportDialog extends StatefulWidget {
  const _ChatExportDialog({
    required this.store,
    required this.peerId,
    required this.peerTitle,
  });

  final ChatStore store;
  final int peerId;
  final String peerTitle;

  @override
  State<_ChatExportDialog> createState() => _ChatExportDialogState();
}

class _ChatExportDialogState extends State<_ChatExportDialog> {
  String _format = 'json';
  int _limit = 2000;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (!widget.store.exportProgress.isRunning ||
          widget.store.exportProgress.peerId == widget.peerId) {
        widget.store.resetExportProgress();
      }
    });
  }

  @override
  void dispose() {
    final prog = widget.store.exportProgress;
    if (prog.isRunning && prog.peerId == widget.peerId) {
      widget.store.cancelExportChat();
    }
    super.dispose();
  }

  void _startExport() {
    widget.store.exportChat(widget.peerId, _format, _limit);
  }

  Future<void> _copyPath(String path) async {
    if (path.isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: path));
    widget.store.showToast('Path copied');
  }

  Widget _buildStatusSection(
    ChatStore store,
    ChatExportProgress progress,
    ExteraPalette p,
    String fontFamily,
    double cardRadius,
  ) {
    if (progress.isRunning) {
      final totalText = progress.total > 0 ? '${progress.total}' : '...';
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: cardRadius,
            showDividers: false,
            padding: const EdgeInsets.all(14),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Exporting messages...',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.4,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  Text(
                    '${progress.fetched} / $totalText',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 13.0,
                      fontWeight: FontWeight.w500,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Container(
                  height: 8,
                  color: p.accent.withValues(alpha: 0.16),
                  alignment: Alignment.centerLeft,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: progress.progress),
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    builder: (_, factor, child) => FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: factor,
                      heightFactor: 1.0,
                      child: child,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: p.accent,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ExteraDangerButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'close',
            label: 'Cancel',
            onTap: store.cancelExportChat,
          ),
        ],
      );
    }

    if (progress.isDone) {
      final countLabel = progress.fetched == 1
          ? '1 message exported'
          : '${progress.fetched} messages exported';
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: cardRadius,
            showDividers: false,
            padding: const EdgeInsets.all(14),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Center(
                      child: SolarIcon('check', size: 16, color: p.accent),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          'Export complete',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (progress.fetched > 0)
                          Text(
                            countLabel,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.2,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (progress.path.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.045)
                        : Colors.black.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SelectableText(
                    progress.path,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 12.0,
                      height: 1.35,
                      fontFamily: ExteraTypography.monoFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          if (progress.path.isNotEmpty) ...<Widget>[
            ExteraTonalButton(
              palette: p,
              fontFamily: fontFamily,
              icon: 'copy',
              label: 'Copy Path',
              onTap: () => _copyPath(progress.path),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: <Widget>[
              Expanded(
                child: ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Export Again',
                  onTap: store.resetExportProgress,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Done',
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ],
      );
    }

    if (progress.isError) {
      final errorText = progress.error.trim().isNotEmpty
          ? progress.error.trim()
          : 'Export failed.';
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: p.danger.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: SolarIcon('info', size: 17, color: p.danger),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    errorText,
                    style: TextStyle(
                      color: p.danger,
                      fontSize: 12.8,
                      height: 1.35,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'download',
            label: 'Retry Export',
            onTap: _startExport,
          ),
        ],
      );
    }

    return ExteraPrimaryButton(
      palette: p,
      fontFamily: fontFamily,
      icon: 'download',
      label: 'Start Export',
      onTap: _startExport,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final cfg = store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final cardRadius = cfg.sectionRadius.clamp(14.0, 22.0);
        final rawProgress = store.exportProgress;
        final progress = (rawProgress.peerId != 0 &&
                rawProgress.peerId != widget.peerId)
            ? const ChatExportProgress.idle()
            : rawProgress;
        final controlsLocked = progress.isRunning;
        final displayTitle = widget.peerTitle.trim().isNotEmpty
            ? widget.peerTitle.trim()
            : 'Chat ${widget.peerId}';

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Export Chat',
          fontFamily: fontFamily,
          width: 440,
          maxHeight: 520,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cardRadius,
                  showDividers: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Center(
                            child: SolarIcon(
                              'save',
                              size: 18,
                              color: p.accent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                'Target Chat',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11.8,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                IgnorePointer(
                  ignoring: controlsLocked,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 140),
                    opacity: controlsLocked ? 0.55 : 1.0,
                    child: ExteraSectionCard(
                      palette: p,
                      margin: EdgeInsets.zero,
                      radius: cardRadius,
                      showDividers: false,
                      padding: const EdgeInsets.all(14),
                      children: <Widget>[
                        Text(
                          'Format',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.2,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ExteraPillSelector<String>(
                          palette: p,
                          fontFamily: fontFamily,
                          options: _kExportFormats,
                          value: _format,
                          onChanged: (next) => setState(() => _format = next),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Message Limit',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.2,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ExteraPillSelector<int>(
                          palette: p,
                          fontFamily: fontFamily,
                          options: _kExportLimits,
                          value: _limit,
                          onChanged: (next) => setState(() => _limit = next),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _buildStatusSection(
                  store,
                  progress,
                  p,
                  fontFamily,
                  cardRadius,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
