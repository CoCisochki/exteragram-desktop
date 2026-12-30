import 'dart:async';
import 'dart:io';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/native_bridge.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'solar_icon.dart';

const List<({String value, String label})> _kExportFormats =
    <({String value, String label})>[
  (value: 'html', label: 'HTML'),
  (value: 'json', label: 'JSON'),
  (value: 'both', label: 'Both'),
];

const List<({int value, String label})> _kMediaSizeLimitsMb =
    <({int value, String label})>[
  (value: 10, label: '10 MB'),
  (value: 50, label: '50 MB'),
  (value: 100, label: '100 MB'),
  (value: 500, label: '500 MB'),
  (value: 2000, label: '2 GB'),
  (value: 0, label: 'Unlimited'),
];

abstract final class ChatExportModal {
  static Future<void> show(
    BuildContext context,
    ChatStore store, {
    int peerId = 0,
    String peerTitle = '',
    bool fullAccount = false,
  }) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _ChatExportDialog(
        store: store,
        peerId: peerId,
        peerTitle: peerTitle,
        fullAccount: fullAccount || peerId == 0,
      ),
    );
  }
}

Future<void> showChatExportModal(
  BuildContext context,
  ChatStore store,
  int peerId,
  String peerTitle,
) {
  return ChatExportModal.show(
    context,
    store,
    peerId: peerId,
    peerTitle: peerTitle,
    fullAccount: peerId == 0,
  );
}

class _ChatExportDialog extends StatefulWidget {
  const _ChatExportDialog({
    required this.store,
    required this.peerId,
    required this.peerTitle,
    required this.fullAccount,
  });

  final ChatStore store;
  final int peerId;
  final String peerTitle;
  final bool fullAccount;

  @override
  State<_ChatExportDialog> createState() => _ChatExportDialogState();
}

class _ChatExportDialogState extends State<_ChatExportDialog> {
  late bool _fullAccount = widget.fullAccount;
  String _format = 'html';
  int _maxMediaMb = 100;

  // Scope / type flags
  bool _personalChats = true;
  bool _privateGroups = true;
  bool _privateChannels = false;
  bool _publicGroups = false;
  bool _publicChannels = false;
  bool _botChats = false;

  // Media flags
  bool _mediaPhotos = true;
  bool _mediaVideos = true;
  bool _mediaVoice = true;
  bool _mediaVideoMessages = true;
  bool _mediaStickers = false;
  bool _mediaGifs = false;
  bool _mediaFiles = true;

  final TextEditingController _fromDateController = TextEditingController();
  final TextEditingController _toDateController = TextEditingController();
  final TextEditingController _outputDirController = TextEditingController();
  static int _dirPickSeq =
      0x30000000 | (DateTime.now().microsecondsSinceEpoch & 0x0FFFFFFF);
  StreamSubscription<BridgeJsonEvent>? _dirPickSub;

  @override
  void initState() {
    super.initState();
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        '';
    if (home.isNotEmpty) {
      final sep = Platform.pathSeparator;
      _outputDirController.text = '$home${sep}Downloads${sep}Telegram Export';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (!widget.store.dataExportProgress.isRunning) {
        widget.store.exportAction(const <String, dynamic>{'action': 'status'});
      }
    });
  }

  @override
  void dispose() {
    _dirPickSub?.cancel();
    _fromDateController.dispose();
    _toDateController.dispose();
    _outputDirController.dispose();
    super.dispose();
  }

  static final RegExp _kIsoDateRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  DateTime? _parseStrictIsoDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final match = _kIsoDateRe.firstMatch(trimmed);
    if (match == null) {
      return null;
    }
    final year = int.tryParse(match.group(1)!) ?? 0;
    final month = int.tryParse(match.group(2)!) ?? 0;
    final day = int.tryParse(match.group(3)!) ?? 0;
    if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1) {
      return null;
    }
    final dt = DateTime(year, month, day);
    if (dt.year != year || dt.month != month || dt.day != day) {
      return null;
    }
    return dt;
  }

  String? _dateValidationError() {
    final fromRaw = _fromDateController.text.trim();
    final toRaw = _toDateController.text.trim();
    final fromDt = fromRaw.isEmpty ? null : _parseStrictIsoDate(fromRaw);
    final toDt = toRaw.isEmpty ? null : _parseStrictIsoDate(toRaw);
    if (fromRaw.isNotEmpty && fromDt == null) {
      return 'Invalid start date. Use YYYY-MM-DD.';
    }
    if (toRaw.isNotEmpty && toDt == null) {
      return 'Invalid end date. Use YYYY-MM-DD.';
    }
    if (fromDt != null && toDt != null && fromDt.isAfter(toDt)) {
      return 'Start date must be on or before end date.';
    }
    return null;
  }

  int _parseDateTimestamp(String raw, {required bool endOfDay}) {
    final dt = _parseStrictIsoDate(raw);
    if (dt == null) {
      return 0;
    }
    final adjusted = endOfDay
        ? DateTime(dt.year, dt.month, dt.day, 23, 59, 59)
        : DateTime(dt.year, dt.month, dt.day);
    return adjusted.millisecondsSinceEpoch ~/ 1000;
  }

  void _pickOutputDirectory() {
    _dirPickSub?.cancel();
    final reqId = ++_dirPickSeq;
    _dirPickSub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'file_picked') {
        return;
      }
      final payloadReqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
      if (payloadReqId != reqId) {
        return;
      }
      _dirPickSub?.cancel();
      _dirPickSub = null;
      final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
      final paths = rawPaths.whereType<String>().toList(growable: false);
      if (paths.isEmpty || !mounted) {
        return;
      }
      final picked = paths.first.trim();
      if (picked.isEmpty) {
        return;
      }
      final isDir = FileSystemEntity.isDirectorySync(picked);
      final targetDir = isDir ? picked : File(picked).parent.path;
      setState(() {
        _outputDirController.text = targetDir;
      });
      if (!isDir) {
        widget.store.showToast('Using parent folder of selected file');
      }
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: false);
  }

  void _applyDatePresetDays(int days) {
    if (days <= 0) {
      _fromDateController.clear();
      _toDateController.clear();
      setState(() {});
      return;
    }
    final now = DateTime.now();
    final from = now.subtract(Duration(days: days));
    _fromDateController.text =
        '${from.year.toString().padLeft(4, '0')}-${from.month.toString().padLeft(2, '0')}-${from.day.toString().padLeft(2, '0')}';
    _toDateController.text =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    setState(() {});
  }

  void _startExport() {
    final dateErr = _dateValidationError();
    if (dateErr != null) {
      widget.store.showToast(dateErr);
      setState(() {});
      return;
    }
    final fullAccount = _fullAccount || widget.peerId == 0;
    final fromTs = _parseDateTimestamp(
      _fromDateController.text,
      endOfDay: false,
    );
    final toTs = _parseDateTimestamp(
      _toDateController.text,
      endOfDay: true,
    );
    var typesMask = 0;
    if (fullAccount) {
      typesMask |= 0x001 | 0x002 | 0x004 | 0x008 | 0x010 | 0x800 | 0x1000;
    }
    if (_personalChats) typesMask |= 0x020;
    if (_botChats) typesMask |= 0x040;
    if (_privateGroups) typesMask |= 0x080;
    if (_publicGroups) typesMask |= 0x100;
    if (_privateChannels) typesMask |= 0x200;
    if (_publicChannels) typesMask |= 0x400;

    var mediaMask = 0;
    if (_mediaPhotos) mediaMask |= 0x01;
    if (_mediaVideos) mediaMask |= 0x02;
    if (_mediaVoice) mediaMask |= 0x04;
    if (_mediaVideoMessages) mediaMask |= 0x08;
    if (_mediaStickers) mediaMask |= 0x10;
    if (_mediaGifs) mediaMask |= 0x20;
    if (_mediaFiles) mediaMask |= 0x40;

    widget.store.exportAction(<String, dynamic>{
      'action': 'start',
      'fullAccount': fullAccount,
      'peerId': fullAccount ? '0' : '${widget.peerId}',
      'format': _format,
      'path': _outputDirController.text.trim(),
      'typesMask': typesMask,
      'mediaMask': mediaMask,
      'mediaSizeLimitMb': _maxMediaMb,
      'fromDate': fromTs,
      'tillDate': toTs,
    });
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) {
      return '0 B';
    }
    if (bytes < 1024) {
      return '$bytes B';
    }
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _copyPath(String path) async {
    if (path.isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: path));
    widget.store.showToast('Path copied');
  }

  Future<void> _openFolder(String outputPath) async {
    final trimmed = outputPath.trim();
    if (trimmed.isEmpty) {
      return;
    }
    var target = trimmed;
    final entityType = FileSystemEntity.typeSync(trimmed);
    if (entityType == FileSystemEntityType.file) {
      target = File(trimmed).parent.path;
    } else if (entityType == FileSystemEntityType.notFound) {
      final dir = Directory(trimmed);
      if (!dir.existsSync()) {
        target = dir.parent.path;
      }
    }
    final ok = await openExternalUrl(target);
    if (!ok) {
      await _copyPath(target);
    }
  }

  Widget _buildCheckboxChip({
    required String label,
    required bool checked,
    required ValueChanged<bool> onChanged,
    required ExteraPalette p,
    required String fontFamily,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!checked),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: checked
                ? p.accentSoft
                : (p.isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.035)),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: checked ? p.accent.withValues(alpha: 0.55) : p.divider,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  color: checked ? p.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: checked ? p.accent : p.textSecondary,
                    width: 1.4,
                  ),
                ),
                alignment: Alignment.center,
                child: checked
                    ? SolarIcon('check', size: 10, color: p.onAccent)
                    : null,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: checked ? p.textPrimary : p.textSecondary,
                  fontSize: 12.2,
                  fontWeight: checked ? FontWeight.w500 : FontWeight.w400,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusSection(
    ChatStore store,
    ExportProgressState progress,
    ExteraPalette p,
    String fontFamily,
    double cardRadius,
  ) {
    if (progress.isRunning) {
      final totalText = progress.total > 0 ? '${progress.total}' : '...';
      final bytesInfo = progress.bytesTotal > 0
          ? '${_formatBytes(progress.bytesDone)} / ${_formatBytes(progress.bytesTotal)}'
          : (progress.bytesDone > 0 ? _formatBytes(progress.bytesDone) : '');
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
                      progress.step.isNotEmpty
                          ? progress.step
                          : 'Exporting data...',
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
                  ),
                  Text(
                    '${progress.done} / $totalText',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 13.0,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
              if (progress.currentItem.isNotEmpty ||
                  bytesInfo.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        progress.currentItem,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.8,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    if (bytesInfo.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 8),
                      Text(
                        bytesInfo,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.6,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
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
          Row(
            children: <Widget>[
              Expanded(
                child: ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'chevron_right',
                  label: 'Skip File',
                  onTap: progress.bytesRandomId.isEmpty
                      ? null
                      : () => store.exportAction(<String, dynamic>{
                            'action': 'skip',
                            'bytesRandomId': progress.bytesRandomId,
                          }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ExteraDangerButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'close',
                  label: 'Cancel',
                  onTap: () => store.exportAction(
                    const <String, dynamic>{'action': 'cancel'},
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    if (progress.isDone) {
      final path = progress.outputPath.isNotEmpty
          ? progress.outputPath
          : _outputDirController.text.trim();
      final countLabel = progress.done > 0
          ? '${progress.done} ${progress.done == 1 ? 'item' : 'items'} exported'
          : 'Export finished';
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
                        Text(
                          countLabel,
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
                ],
              ),
              if (path.isNotEmpty) ...<Widget>[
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
                    path,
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
          if (path.isNotEmpty) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'folder',
                    label: 'Open Folder',
                    onTap: () => unawaited(_openFolder(path)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'copy',
                    label: 'Copy Path',
                    onTap: () => unawaited(_copyPath(path)),
                  ),
                ),
              ],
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
                  onTap: () => store.exportAction(
                    const <String, dynamic>{'action': 'reset'},
                  ),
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
            onTap: _dateValidationError() == null ? _startExport : null,
          ),
        ],
      );
    }

    return ExteraPrimaryButton(
      palette: p,
      fontFamily: fontFamily,
      icon: 'download',
      label: 'Start Export',
      onTap: _dateValidationError() == null ? _startExport : null,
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
        final progress = store.dataExportProgress;
        final controlsLocked = progress.isRunning;
        final displayTitle = _fullAccount || widget.peerId == 0
            ? 'Full Account'
            : (widget.peerTitle.trim().isNotEmpty
                ? widget.peerTitle.trim()
                : 'Chat ${widget.peerId}');

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: _fullAccount ? 'Export Telegram Data' : 'Export Chat',
          fontFamily: fontFamily,
          width: 500,
          maxHeight: 680,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: IgnorePointer(
                  ignoring: controlsLocked,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 140),
                    opacity: controlsLocked ? 0.55 : 1.0,
                    child: Column(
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        'Scope',
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 11.8,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                      Text(
                                        displayTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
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
                            if (widget.peerId != 0) ...<Widget>[
                              const SizedBox(height: 10),
                              ExteraPillSelector<bool>(
                                palette: p,
                                fontFamily: fontFamily,
                                options: const <({bool value, String label})>[
                                  (value: false, label: 'Current Chat'),
                                  (value: true, label: 'Full Account'),
                                ],
                                value: _fullAccount,
                                onChanged: (v) =>
                                    setState(() => _fullAccount = v),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Text(
                              'Format',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.2,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ExteraPillSelector<String>(
                              palette: p,
                              fontFamily: fontFamily,
                              options: _kExportFormats,
                              value: _format,
                              onChanged: (next) =>
                                  setState(() => _format = next),
                            ),
                          ],
                        ),
                        if (_fullAccount || widget.peerId == 0) ...<Widget>[
                          const SizedBox(height: 12),
                          ExteraSectionCard(
                            palette: p,
                            margin: EdgeInsets.zero,
                            radius: cardRadius,
                            showDividers: false,
                            padding: const EdgeInsets.all(14),
                            children: <Widget>[
                              Text(
                                'Chat Types',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: <Widget>[
                                  _buildCheckboxChip(
                                    label: 'Personal Chats',
                                    checked: _personalChats,
                                    onChanged: (v) =>
                                        setState(() => _personalChats = v),
                                    p: p,
                                    fontFamily: fontFamily,
                                  ),
                                  _buildCheckboxChip(
                                    label: 'Private Groups',
                                    checked: _privateGroups,
                                    onChanged: (v) =>
                                        setState(() => _privateGroups = v),
                                    p: p,
                                    fontFamily: fontFamily,
                                  ),
                                  _buildCheckboxChip(
                                    label: 'Private Channels',
                                    checked: _privateChannels,
                                    onChanged: (v) =>
                                        setState(() => _privateChannels = v),
                                    p: p,
                                    fontFamily: fontFamily,
                                  ),
                                  _buildCheckboxChip(
                                    label: 'Public Groups',
                                    checked: _publicGroups,
                                    onChanged: (v) =>
                                        setState(() => _publicGroups = v),
                                    p: p,
                                    fontFamily: fontFamily,
                                  ),
                                  _buildCheckboxChip(
                                    label: 'Public Channels',
                                    checked: _publicChannels,
                                    onChanged: (v) =>
                                        setState(() => _publicChannels = v),
                                    p: p,
                                    fontFamily: fontFamily,
                                  ),
                                  _buildCheckboxChip(
                                    label: 'Bot Chats',
                                    checked: _botChats,
                                    onChanged: (v) =>
                                        setState(() => _botChats = v),
                                    p: p,
                                    fontFamily: fontFamily,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        ExteraSectionCard(
                          palette: p,
                          margin: EdgeInsets.zero,
                          radius: cardRadius,
                          showDividers: false,
                          padding: const EdgeInsets.all(14),
                          children: <Widget>[
                            Text(
                              'Media Export Settings',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.2,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: <Widget>[
                                _buildCheckboxChip(
                                  label: 'Photos',
                                  checked: _mediaPhotos,
                                  onChanged: (v) =>
                                      setState(() => _mediaPhotos = v),
                                  p: p,
                                  fontFamily: fontFamily,
                                ),
                                _buildCheckboxChip(
                                  label: 'Videos',
                                  checked: _mediaVideos,
                                  onChanged: (v) =>
                                      setState(() => _mediaVideos = v),
                                  p: p,
                                  fontFamily: fontFamily,
                                ),
                                _buildCheckboxChip(
                                  label: 'Voice',
                                  checked: _mediaVoice,
                                  onChanged: (v) =>
                                      setState(() => _mediaVoice = v),
                                  p: p,
                                  fontFamily: fontFamily,
                                ),
                                _buildCheckboxChip(
                                  label: 'Video Messages',
                                  checked: _mediaVideoMessages,
                                  onChanged: (v) =>
                                      setState(() => _mediaVideoMessages = v),
                                  p: p,
                                  fontFamily: fontFamily,
                                ),
                                _buildCheckboxChip(
                                  label: 'Stickers',
                                  checked: _mediaStickers,
                                  onChanged: (v) =>
                                      setState(() => _mediaStickers = v),
                                  p: p,
                                  fontFamily: fontFamily,
                                ),
                                _buildCheckboxChip(
                                  label: 'GIFs',
                                  checked: _mediaGifs,
                                  onChanged: (v) =>
                                      setState(() => _mediaGifs = v),
                                  p: p,
                                  fontFamily: fontFamily,
                                ),
                                _buildCheckboxChip(
                                  label: 'Files',
                                  checked: _mediaFiles,
                                  onChanged: (v) =>
                                      setState(() => _mediaFiles = v),
                                  p: p,
                                  fontFamily: fontFamily,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Size Limit',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.0,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ExteraPillSelector<int>(
                              palette: p,
                              fontFamily: fontFamily,
                              options: _kMediaSizeLimitsMb,
                              value: _maxMediaMb,
                              onChanged: (v) =>
                                  setState(() => _maxMediaMb = v),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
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
                                    'Date Range (Optional)',
                                    style: TextStyle(
                                      color: p.textSecondary,
                                      fontSize: 12.2,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () => _applyDatePresetDays(0),
                                    child: Text(
                                      'All',
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 11.8,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () => _applyDatePresetDays(30),
                                    child: Text(
                                      '30d',
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 11.8,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () => _applyDatePresetDays(90),
                                    child: Text(
                                      '90d',
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 11.8,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: ExteraTextField(
                                    controller: _fromDateController,
                                    palette: p,
                                    hintText: 'From (YYYY-MM-DD)',
                                    fontFamily: fontFamily,
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ExteraTextField(
                                    controller: _toDateController,
                                    palette: p,
                                    hintText: 'To (YYYY-MM-DD)',
                                    fontFamily: fontFamily,
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                              ],
                            ),
                            if (_dateValidationError() != null) ...<Widget>[
                              const SizedBox(height: 6),
                              Row(
                                children: <Widget>[
                                  SolarIcon(
                                    'info',
                                    size: 14,
                                    color: p.danger,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      _dateValidationError()!,
                                      style: TextStyle(
                                        color: p.danger,
                                        fontSize: 11.8,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 12),
                            Text(
                              'Output Directory',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.2,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: ExteraTextField(
                                    controller: _outputDirController,
                                    palette: p,
                                    prefixIcon: 'folder',
                                    hintText: 'Export folder path',
                                    fontFamily: fontFamily,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ExteraTonalButton(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  label: 'Browse',
                                  icon: 'folder',
                                  height: 42,
                                  radius: 12,
                                  expanded: false,
                                  onTap: _pickOutputDirectory,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                ),
              ),
              ColoredBox(
                color: p.divider,
                child: const SizedBox(width: double.infinity, height: 1),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: _buildStatusSection(
                  store,
                  progress,
                  p,
                  fontFamily,
                  cardRadius,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
