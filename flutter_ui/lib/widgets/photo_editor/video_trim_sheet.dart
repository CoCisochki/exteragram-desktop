import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../extera_m3_controls.dart';
import '../solar_icon.dart';

class VideoTrimResult {
  const VideoTrimResult({
    required this.startSec,
    required this.endSec,
    required this.totalSec,
    required this.muteAudio,
  });

  final double startSec;
  final double endSec;
  final double totalSec;
  final bool muteAudio;

  double get trimmedDurationSec =>
      totalSec > 0 ? (endSec - startSec).clamp(0.0, totalSec) : 0.0;
  bool get isTrimmed =>
      totalSec > 0 && (startSec > 0.05 || endSec < totalSec - 0.05);
  bool get isIdentity => !muteAudio && !isTrimmed;

  String get summaryLabel {
    if (isTrimmed && muteAudio) {
      return '${_formatCompact(startSec)}–${_formatCompact(endSec)} • Muted';
    }
    if (isTrimmed) return '${_formatCompact(startSec)}–${_formatCompact(endSec)}';
    return muteAudio ? 'Muted' : '';
  }
}

String formatVideoTrimTime(double seconds) {
  final tenths = ((seconds.isFinite && seconds > 0 ? seconds : 0.0) * 10).round();
  final mins = (tenths ~/ 600).toString().padLeft(2, '0');
  final secs = ((tenths ~/ 10) % 60).toString().padLeft(2, '0');
  return '$mins:$secs.${tenths % 10}';
}

String _formatCompact(double seconds) {
  final total = (seconds.isFinite && seconds > 0 ? seconds : 0.0).round();
  return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
}

Future<double?> probeVideoDurationSec(String path) async {
  try {
    final res = await Process.run('ffprobe', <String>[
      '-v', 'error', '-show_entries', 'format=duration',
      '-of', 'default=noprint_wrappers=1:nokey=1', path,
    ]);
    if (res.exitCode != 0) return null;
    final parsed = double.tryParse(res.stdout.toString().trim());
    return (parsed != null && parsed.isFinite && parsed > 0.0) ? parsed : null;
  } on Object {
    return null;
  }
}

Future<bool> _runFfmpeg(List<String> args, String outPath) async {
  final outFile = File(outPath);
  try {
    final res = await Process.run('ffmpeg', args);
    if (res.exitCode == 0 && outFile.existsSync() && outFile.lengthSync() > 0) return true;
  } on Object {
    // Missing ffmpeg or process failure handled by cleanup below.
  }
  try {
    if (outFile.existsSync()) outFile.deleteSync();
  } on Object {}
  return false;
}

Future<String?> renderTrimmedVideo(String inputPath, VideoTrimResult trim) async {
  if (trim.isIdentity) return inputPath;
  final outPath = '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'extera_trim_${DateTime.now().microsecondsSinceEpoch}.mp4';
  final hasTrim = trim.isTrimmed && trim.totalSec > 0;
  final start = hasTrim ? trim.startSec.clamp(0.0, math.max(0.0, trim.totalSec - 0.1)) : 0.0;
  final dur = hasTrim
      ? (trim.endSec - start).clamp(math.min(0.1, trim.totalSec), trim.totalSec)
      : 0.0;
  final startStr = start.toStringAsFixed(2);
  final durStr = dur.toStringAsFixed(2);
  final coarseTrim = hasTrim && (start - start.round()).abs() < 0.05 && (dur - dur.round()).abs() < 0.05;

  if (!hasTrim && trim.muteAudio) {
    final ok = await _runFfmpeg(<String>[
      '-y', '-i', inputPath, '-c', 'copy', '-an', '-movflags', '+faststart', outPath,
    ], outPath);
    if (ok) return outPath;
  } else if (coarseTrim) {
    final ok = await _runFfmpeg(<String>[
      '-y', '-ss', startStr, '-i', inputPath, '-t', durStr, '-c', 'copy',
      if (trim.muteAudio) '-an', '-avoid_negative_ts', 'make_zero', '-movflags', '+faststart', outPath,
    ], outPath);
    if (ok) return outPath;
  }

  final ok = await _runFfmpeg(<String>[
    '-y',
    if (hasTrim) ...<String>['-ss', startStr],
    '-i', inputPath,
    if (hasTrim) ...<String>['-t', durStr],
    '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '23',
    if (trim.muteAudio) '-an' else ...<String>['-c:a', 'aac'],
    '-movflags', '+faststart', outPath,
  ], outPath);
  return ok ? outPath : null;
}

Future<VideoTrimResult?> showVideoTrimSheet(
  BuildContext context, {
  required String videoPath,
  required ExteraPalette palette,
  VideoTrimResult? initial,
}) => showExteraDialog<VideoTrimResult>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Close video trim',
  barrierColor: const Color(0x99000000),
  builder: (_) => _VideoTrimSheet(videoPath: videoPath, palette: palette, initial: initial),
);

class _VideoTrimSheet extends StatefulWidget {
  const _VideoTrimSheet({required this.videoPath, required this.palette, this.initial});
  final String videoPath;
  final ExteraPalette palette;
  final VideoTrimResult? initial;
  @override
  State<_VideoTrimSheet> createState() => _VideoTrimSheetState();
}

class _VideoTrimSheetState extends State<_VideoTrimSheet> {
  bool _loading = true;
  bool _probeFailed = false;
  double _totalSec = 0.0;
  double _startSec = 0.0;
  double _endSec = 0.0;
  bool _muteAudio = false;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _muteAudio = init?.muteAudio ?? false;
    if (init != null && init.totalSec > 0.0) {
      _loading = false;
      _totalSec = init.totalSec;
      _startSec = init.startSec.clamp(0.0, _totalSec);
      _endSec = init.endSec.clamp(_startSec, _totalSec);
    } else {
      _probe();
    }
  }

  Future<void> _probe() async {
    final dur = await probeVideoDurationSec(widget.videoPath);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (dur == null || dur <= 0.0) {
        _probeFailed = true;
      } else {
        _probeFailed = false;
        _totalSec = dur;
        _startSec = 0.0;
        _endSec = dur;
      }
    });
  }

  void _onRangeChanged(RangeValues values) {
    if (_totalSec <= 0.0) return;
    final minSpan = math.min(0.5, _totalSec);
    var start = values.start.clamp(0.0, _totalSec);
    var end = values.end.clamp(0.0, _totalSec);
    if (end - start < minSpan) {
      if ((start - _startSec).abs() >= (end - _endSec).abs()) {
        start = (end - minSpan).clamp(0.0, _totalSec);
      } else {
        end = (start + minSpan).clamp(0.0, _totalSec);
      }
    }
    setState(() {
      _startSec = start;
      _endSec = end;
    });
  }

  TextStyle _ts(Color c, double size, FontWeight w, String? ff, {bool tab = false}) => TextStyle(
        color: c, fontSize: size, fontWeight: w,
        fontFeatures: tab ? const <FontFeature>[FontFeature.tabularFigures()] : null,
        fontFamily: ff, fontFamilyFallback: ExteraTypography.fallbackChain,
      );

  Widget _btn(String label, Color fg, Color bg, VoidCallback? onTap, String? ff) => MouseRegion(
        cursor: onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: onTap != null ? bg : bg.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: Text(label, style: _ts(onTap != null ? fg : fg.withValues(alpha: 0.5), 13.2, FontWeight.w600, ff)),
          ),
        ),
      );

  Widget _timePill(String text, ExteraPalette p, String? ff) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: _ts(p.accent, 12, FontWeight.w600, ff, tab: true)),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = DefaultTextStyle.of(context).style.fontFamily;
    final fileName = widget.videoPath.split(RegExp(r'[/\\]')).last;
    final current = VideoTrimResult(startSec: _startSec, endSec: _endSec, totalSec: _totalSec, muteAudio: _muteAudio);
    final panelDeco = BoxDecoration(color: p.searchBg.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(16));

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: Material(
          type: MaterialType.transparency,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                margin: const EdgeInsets.all(20),
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                decoration: BoxDecoration(
                  color: p.cardBg,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: p.divider.withValues(alpha: 0.45)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(children: <Widget>[
                      Container(
                        width: 34, height: 34,
                        decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(10)),
                        alignment: Alignment.center,
                        child: SolarIcon('video', size: 18, color: p.accent),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: <Widget>[
                        Text('Trim & Mute', style: _ts(p.textPrimary, 15.5, FontWeight.w600, ff)),
                        Text(fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(p.textSecondary, 12, FontWeight.w400, ff)),
                      ])),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => Navigator.of(context).pop(),
                          child: SizedBox(width: 30, height: 30, child: Center(child: SolarIcon('close', size: 16, color: p.textSecondary))),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: panelDeco,
                      child: _loading
                          ? Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
                              ExteraM3Loader(color: p.accent, size: 18),
                              const SizedBox(width: 10),
                              Text('Reading video duration…', style: _ts(p.textSecondary, 12.5, FontWeight.w400, ff)),
                            ])
                          : (_probeFailed || _totalSec <= 0.0)
                              ? Row(children: <Widget>[
                                  SolarIcon('info', size: 16, color: p.textSecondary),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(
                                    'Duration unavailable (ffprobe not found). Mute audio still works.',
                                    style: _ts(p.textSecondary, 12.2, FontWeight.w400, ff),
                                  )),
                                ])
                              : Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
                                    _timePill(formatVideoTrimTime(_startSec), p, ff),
                                    Text('Duration ${formatVideoTrimTime(current.trimmedDurationSec)}',
                                        style: _ts(p.textSecondary, 12, FontWeight.w500, ff, tab: true)),
                                    _timePill(formatVideoTrimTime(_endSec), p, ff),
                                  ]),
                                  const SizedBox(height: 8),
                                  SliderTheme(
                                    data: SliderThemeData(
                                      activeTrackColor: p.accent,
                                      inactiveTrackColor: p.textMuted.withValues(alpha: 0.35),
                                      thumbColor: p.accent,
                                      overlayColor: p.accent.withValues(alpha: 0.16),
                                      trackHeight: 4,
                                      rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 7),
                                    ),
                                    child: RangeSlider(values: RangeValues(_startSec, _endSec), min: 0.0, max: _totalSec, onChanged: _onRangeChanged),
                                  ),
                                ]),
                    ),
                    const SizedBox(height: 10),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _muteAudio = !_muteAudio),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: panelDeco,
                          child: Row(children: <Widget>[
                            SolarIcon(_muteAudio ? 'mute' : 'unmute', size: 18, color: _muteAudio ? p.accent : p.textSecondary),
                            const SizedBox(width: 10),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: <Widget>[
                              Text('Mute Audio', style: _ts(p.textPrimary, 13.5, FontWeight.w500, ff)),
                              Text('Strip audio track before sending', style: _ts(p.textSecondary, 11.8, FontWeight.w400, ff)),
                            ])),
                            ExteraM3Switch(palette: p, value: _muteAudio, onChanged: (v) => setState(() => _muteAudio = v)),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(children: <Widget>[
                      _btn('Reset', p.textSecondary, p.searchBg.withValues(alpha: 0.65),
                          current.isIdentity ? null : () => setState(() { _startSec = 0.0; _endSec = _totalSec; _muteAudio = false; }), ff),
                      const Spacer(),
                      _btn('Cancel', p.textSecondary, p.searchBg.withValues(alpha: 0.65), () => Navigator.of(context).pop(), ff),
                      const SizedBox(width: 8),
                      _btn('Apply', p.onAccent, p.accent, () => Navigator.of(context).pop(current), ff),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
