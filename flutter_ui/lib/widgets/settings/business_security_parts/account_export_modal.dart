part of '../business_security_extra_pages.dart';

Future<void> showFullAccountExportModal(
  BuildContext context,
  ChatStore store,
) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _FullAccountExportDialog(store: store),
  );
}

class _FullAccountExportDialog extends StatefulWidget {
  const _FullAccountExportDialog({required this.store});

  final ChatStore store;

  @override
  State<_FullAccountExportDialog> createState() =>
      _FullAccountExportDialogState();
}

class _FullAccountExportDialogState extends State<_FullAccountExportDialog> {
  String _format = 'html';
  int _mediaLimitMb = 16;

  static const List<({String value, String label})> _formats =
      <({String value, String label})>[
    (value: 'html', label: 'HTML'),
    (value: 'json', label: 'JSON'),
    (value: 'both', label: 'Both'),
  ];

  static const List<({int value, String label})> _mediaLimits =
      <({int value, String label})>[
    (value: 8, label: '8 MB'),
    (value: 16, label: '16 MB'),
    (value: 64, label: '64 MB'),
    (value: 256, label: '256 MB'),
    (value: 1000, label: '1 GB'),
  ];

  void _startExport() {
    widget.store.exportAction(<String, dynamic>{
      'action': 'start',
      'fullAccount': true,
      'format': _format,
      'mediaSizeLimitMb': _mediaLimitMb,
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final cfg = store.config;
        final p = store.palette;
        final ff = ExteraTypography.fontFamily(cfg.fontMode);
        final prog = store.dataExportProgress;
        final st = prog.state;
        final isRunning = st == 'running' ||
            st == 'processing' ||
            st == 'password_check';
        final isDone = st == 'done' || st == 'finished';
        final isError = st == 'error' ||
            st == 'api_error' ||
            st == 'output_error';

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Export Telegram Data',
          fontFamily: ff,
          width: 440,
          maxHeight: 540,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cfg.sectionRadius,
                  showDividers: false,
                  padding: const EdgeInsets.all(14),
                  children: <Widget>[
                    Text(
                      'Export a local copy of your account profile, contacts, '
                      'sessions, chats, and media using Telegram Desktop\'s '
                      'built-in exporter.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.8,
                        height: 1.35,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Format',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 8),
                    IgnorePointer(
                      ignoring: isRunning,
                      child: ExteraPillSelector<String>(
                        palette: p,
                        fontFamily: ff,
                        options: _formats,
                        value: _format,
                        onChanged: (v) => setState(() => _format = v),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Media File Size Limit',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 8),
                    IgnorePointer(
                      ignoring: isRunning,
                      child: ExteraPillSelector<int>(
                        palette: p,
                        fontFamily: ff,
                        options: _mediaLimits,
                        value: _mediaLimitMb,
                        onChanged: (v) => setState(() => _mediaLimitMb = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (isRunning) ...<Widget>[
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: cfg.sectionRadius,
                    showDividers: false,
                    padding: const EdgeInsets.all(14),
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              prog.step.isNotEmpty
                                  ? 'Exporting: ${prog.step}'
                                  : 'Exporting Telegram data...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13.4,
                                fontWeight: FontWeight.w500,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          if (prog.total > 0)
                            Text(
                              '${prog.done}/${prog.total}',
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                        ],
                      ),
                      if (prog.currentItem.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          prog.currentItem,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.0,
                            fontFamily: ff,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: Container(
                          height: 8,
                          color: p.accent.withValues(alpha: 0.16),
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: prog.total > 0
                                ? (prog.progress.isFinite
                                    ? prog.progress.clamp(0.0, 1.0)
                                    : 0.0)
                                : 0.35,
                            heightFactor: 1.0,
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
                    fontFamily: ff,
                    icon: 'close',
                    label: 'Cancel Export',
                    onTap: () => store.exportAction(
                      const <String, dynamic>{'action': 'cancel'},
                    ),
                  ),
                ] else if (isDone) ...<Widget>[
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: cfg.sectionRadius,
                    showDividers: false,
                    padding: const EdgeInsets.all(14),
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          SolarIcon('check_circle', size: 20, color: p.accent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Export finished',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13.8,
                                fontWeight: FontWeight.w500,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (prog.outputPath.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          prog.outputPath,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.0,
                            fontFamily: ExteraTypography.monoFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          icon: 'copy',
                          label: 'Copy Output Path',
                          onTap: () {
                            Clipboard.setData(
                              ClipboardData(text: prog.outputPath),
                            );
                            store.showToast('Path copied');
                          },
                        ),
                      ],
                    ],
                  ),
                ] else ...<Widget>[
                  if (isError && prog.error.isNotEmpty) ...<Widget>[
                    Text(
                      prog.error,
                      style: TextStyle(
                        color: p.danger,
                        fontSize: 12.5,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'download',
                    label: 'Start Export',
                    onTap: _startExport,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
