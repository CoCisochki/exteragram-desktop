import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../apple_emoji_atlas.dart';
import '../solar_icon.dart';
import 'photo_editor_bake.dart';
import 'photo_editor_models.dart';

enum _EditorTool { crop, draw, text, stickers, adjust }
enum _CropHandle { none, move, tl, tr, bl, br }

const List<Color> _kSwatches = <Color>[
  Color(0xFFFFFFFF), Color(0xFF0E1116), Color(0xFFFF453A), Color(0xFFFF9F0A),
  Color(0xFFFFD60A), Color(0xFF30D158), Color(0xFF0A84FF), Color(0xFFBF5AF2),
];

const List<String> _kStickerEmojis = <String>[
  '\u{1f600}', '\u{1f602}', '\u{1f923}', '\u{1f60d}', '\u{1f970}', '\u{1f60e}', '\u{1f973}', '\u{1f929}',
  '\u{1f631}', '\u{1f62d}', '\u{1f914}', '\u{1f525}', '\u{2764}', '\u{1f49c}', '\u{1f499}', '\u{1f44d}',
  '\u{1f44e}', '\u{1f44f}', '\u{1f64c}', '\u{1f64f}', '\u{1f4af}', '\u{2b50}', '\u{2728}', '\u{1f389}',
  '\u{1f680}', '\u{1f451}', '\u{1f48e}', '\u{1f3af}', '\u{1f3c6}', '\u{26a1}', '\u{1f308}', '\u{1f31f}',
  '\u{1f4a5}', '\u{1f440}', '\u{1f496}', '\u{1f3b5}', '\u{1f4f8}', '\u{1f338}', '\u{1f33a}', '\u{1f340}',
];

Future<PhotoEditorDocument?> showPhotoEditorModal(
  BuildContext context, {
  required String imagePath,
  PhotoEditorDocument? initial,
  required ExteraPalette palette,
}) => showExteraDialog<PhotoEditorDocument>(
  context: context, barrierDismissible: false, barrierColor: const Color(0xD605070A),
  builder: (_) => _PhotoEditorModal(imagePath: imagePath, initial: initial ?? const PhotoEditorDocument(), palette: palette),
);

class _PhotoEditorModal extends StatefulWidget {
  const _PhotoEditorModal({required this.imagePath, required this.initial, required this.palette});
  final String imagePath;
  final PhotoEditorDocument initial;
  final ExteraPalette palette;
  @override State<_PhotoEditorModal> createState() => _PhotoEditorModalState();
}

class _PhotoEditorModalState extends State<_PhotoEditorModal> {
  late PhotoEditorDocument _doc;
  _EditorTool _tool = _EditorTool.crop;
  ui.Image? _srcImage, _mosaicImage;
  int _mosaicKey = 0;
  Timer? _mosaicDebounce;
  bool _loadFailed = false, _textDraftActive = false, _textBoxed = false;
  _CropHandle _cropHandle = _CropHandle.none;
  EditorBrushKind _brush = EditorBrushKind.pen;
  Color _brushColor = const Color(0xFFFF453A), _textColor = const Color(0xFFFFFFFF);
  double _brushWidth = 6.0, _textSize = 26.0;
  EditorStroke? _activeStroke;
  final List<List<EditorStroke>> _undoStack = <List<EditorStroke>>[], _redoStack = <List<EditorStroke>>[];
  int? _selectedTextIdx, _selectedEmojiIdx;
  final TextEditingController _textCtrl = TextEditingController();
  final FocusNode _textFocus = FocusNode();

  @override
  void initState() { super.initState(); _doc = widget.initial; _decodeImage(); }

  @override
  void dispose() {
    _mosaicDebounce?.cancel();
    _srcImage?.dispose(); _mosaicImage?.dispose(); _textCtrl.dispose(); _textFocus.dispose();
    super.dispose();
  }

  Future<void> _decodeImage() async {
    try {
      final codec = await ui.instantiateImageCodec(await File(widget.imagePath).readAsBytes());
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) { frame.image.dispose(); return; }
      setState(() => _srcImage = frame.image);
      if (_doc.strokes.any((s) => s.kind == EditorBrushKind.blur)) _refreshMosaic();
    } on Object { if (mounted) setState(() => _loadFailed = true); }
  }

  Future<void> _refreshMosaic() async {
    final src = _srcImage;
    if (src == null) return;
    final key = ++_mosaicKey;
    final rot = orientedImageSize(Size(src.width.toDouble(), src.height.toDouble()), _doc.quarterTurns);
    final cw = (_doc.cropRect.width * rot.width).clamp(16.0, rot.width);
    final ch = (_doc.cropRect.height * rot.height).clamp(16.0, rot.height);
    final sc = math.max(cw, ch) > 640.0 ? 640.0 / math.max(cw, ch) : 1.0;
    final w = math.max(1, (cw * sc).round()), h = math.max(1, (ch * sc).round());
    final rec = ui.PictureRecorder();
    paintPhotoBaseImage(Canvas(rec), src, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      quarterTurns: _doc.quarterTurns, flipH: _doc.flipH, flipV: _doc.flipV, cropRect: _doc.cropRect,
      colorMatrix: _doc.adjustments.isIdentity ? null : buildPhotoColorMatrix(_doc.adjustments));
    final pic = rec.endRecording(); final base = await pic.toImage(w, h); pic.dispose();
    final next = await buildMosaicImage(base); base.dispose();
    if (!mounted || key != _mosaicKey) { next.dispose(); return; }
    final prev = _mosaicImage;
    setState(() => _mosaicImage = next);
    if (prev != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => prev.dispose());
    }
  }

  double? _presetAspect(String preset) => switch (preset) { '1:1' => 1.0, '4:3' => 4 / 3, '16:9' => 16 / 9, _ => null };

  Rect _fitCropPreset(Size rot, String preset) {
    final target = _presetAspect(preset);
    if (target == null || rot.width <= 0 || rot.height <= 0) return kFullCropRect;
    final cur = rot.width / rot.height;
    final w = cur > target ? (target / cur).clamp(0.14, 1.0) : 1.0;
    final h = cur > target ? 1.0 : (cur / target).clamp(0.14, 1.0);
    return Rect.fromLTWH((1.0 - w) * 0.5, (1.0 - h) * 0.5, w, h);
  }

  Size get _rotSize => _srcImage == null ? const Size(1, 1)
      : orientedImageSize(Size(_srcImage!.width.toDouble(), _srcImage!.height.toDouble()), _doc.quarterTurns);

  void _setPreset(String preset) => setState(() => _doc = _doc.copyWith(
    cropPreset: preset, cropRect: preset == 'Free' ? const Rect.fromLTWH(0.05, 0.05, 0.90, 0.90) : _fitCropPreset(_rotSize, preset),
  ));

  void _rotate90() {
    final turns = (_doc.quarterTurns + 1) % 4;
    final rot = _srcImage == null ? const Size(1, 1) : orientedImageSize(Size(_srcImage!.width.toDouble(), _srcImage!.height.toDouble()), turns);
    setState(() => _doc = _doc.copyWith(quarterTurns: turns, cropRect: _fitCropPreset(rot, _doc.cropPreset)));
    if (_doc.strokes.any((s) => s.kind == EditorBrushKind.blur)) _refreshMosaic();
  }

  void _undoStroke() {
    if (_undoStack.isEmpty) return;
    setState(() { _redoStack.add(_doc.strokes); _doc = _doc.copyWith(strokes: _undoStack.removeLast()); });
  }

  void _redoStroke() {
    if (_redoStack.isEmpty) return;
    setState(() { _undoStack.add(_doc.strokes); _doc = _doc.copyWith(strokes: _redoStack.removeLast()); });
  }

  void _commitText() {
    final val = _textCtrl.text.trim();
    if (val.isEmpty) { setState(() => _textDraftActive = false); return; }
    final next = List<EditorTextItem>.of(_doc.texts);
    if (_selectedTextIdx != null && _selectedTextIdx! < next.length) {
      next[_selectedTextIdx!] = next[_selectedTextIdx!].copyWith(text: val, color: _textColor, fontSize: _textSize, boxed: _textBoxed);
    } else {
      next.add(EditorTextItem(text: val, position: Offset(0.5, (0.45 + (next.length % 4) * 0.05).clamp(0.15, 0.85)), color: _textColor, fontSize: _textSize, boxed: _textBoxed));
      _selectedTextIdx = next.length - 1;
    }
    setState(() { _doc = _doc.copyWith(texts: next); _textDraftActive = false; });
  }

  void _commitActiveTextIfDirty() {
    final val = _textCtrl.text.trim();
    if (val.isEmpty) return;
    final sel = _selectedTextIdx;
    if (sel != null && sel < _doc.texts.length) {
      if (_doc.texts[sel].text == val) return;
    } else if (!_textDraftActive && !_textFocus.hasFocus) {
      return;
    }
    _commitText();
  }

  void _selectText(int idx) {
    final sameSelection = idx == _selectedTextIdx;
    _commitActiveTextIfDirty();
    if (idx >= _doc.texts.length) return;
    final t = _doc.texts[idx];
    setState(() {
      _selectedTextIdx = idx;
      _textColor = t.color;
      _textSize = t.fontSize;
      _textBoxed = t.boxed;
      if (!sameSelection) _textCtrl.text = t.text;
    });
  }

  void _updateSelectedText({Color? color, double? fontSize, bool? boxed}) {
    final idx = _selectedTextIdx;
    if (idx == null || idx >= _doc.texts.length) return;
    final next = List<EditorTextItem>.of(_doc.texts);
    next[idx] = next[idx].copyWith(color: color, fontSize: fontSize, boxed: boxed);
    setState(() => _doc = _doc.copyWith(texts: next));
  }

  void _addEmoji(String emoji) {
    final next = List<EditorEmojiItem>.of(_doc.emojis);
    final j = (next.length % 5) * 0.04;
    next.add(EditorEmojiItem(emoji: emoji, position: Offset((0.46 + j).clamp(0.15, 0.85), (0.46 + j).clamp(0.15, 0.85))));
    setState(() { _doc = _doc.copyWith(emojis: next); _selectedEmojiIdx = next.length - 1; });
  }

  void _onCropPanStart(Offset pos, double w, double h) {
    final r = _doc.cropRect;
    final px = Rect.fromLTWH(r.left * w, r.top * h, r.width * w, r.height * h);
    const hit = 24.0;
    if ((pos - px.topLeft).distance <= hit) { _cropHandle = _CropHandle.tl; }
    else if ((pos - px.topRight).distance <= hit) { _cropHandle = _CropHandle.tr; }
    else if ((pos - px.bottomLeft).distance <= hit) { _cropHandle = _CropHandle.bl; }
    else if ((pos - px.bottomRight).distance <= hit) { _cropHandle = _CropHandle.br; }
    else if (px.contains(pos)) { _cropHandle = _CropHandle.move; }
    else { _cropHandle = _CropHandle.none; }
  }

  void _onCropPanUpdate(Offset delta, double w, double h) {
    if (w <= 0 || h <= 0 || _cropHandle == _CropHandle.none) return;
    final dx = delta.dx / w, dy = delta.dy / h, r = _doc.cropRect;
    const minSz = 0.14;
    if (_cropHandle == _CropHandle.move) {
      setState(() => _doc = _doc.copyWith(cropRect: Rect.fromLTWH((r.left + dx).clamp(0.0, 1.0 - r.width), (r.top + dy).clamp(0.0, 1.0 - r.height), r.width, r.height)));
      return;
    }
    var l = r.left, t = r.top, ri = r.right, b = r.bottom;
    if (_cropHandle == _CropHandle.tl || _cropHandle == _CropHandle.bl) l = (l + dx).clamp(0.0, ri - minSz);
    if (_cropHandle == _CropHandle.tr || _cropHandle == _CropHandle.br) ri = (ri + dx).clamp(l + minSz, 1.0);
    if (_cropHandle == _CropHandle.tl || _cropHandle == _CropHandle.tr) t = (t + dy).clamp(0.0, b - minSz);
    if (_cropHandle == _CropHandle.bl || _cropHandle == _CropHandle.br) b = (b + dy).clamp(t + minSz, 1.0);
    final target = _presetAspect(_doc.cropPreset);
    if (target != null && _srcImage != null) {
      final normRatio = target / (_rotSize.width / math.max(1.0, _rotSize.height));
      final maxW = (_cropHandle == _CropHandle.tl || _cropHandle == _CropHandle.bl) ? ri : (1.0 - l);
      final maxH = (_cropHandle == _CropHandle.tl || _cropHandle == _CropHandle.tr) ? b : (1.0 - t);
      var nw = math.min(ri - l, maxW), nh = nw / normRatio;
      if (nh > maxH) { nh = maxH; nw = nh * normRatio; }
      final minW = math.min(maxW, math.max(minSz, minSz * normRatio));
      final maxWFit = math.min(maxW, maxH * normRatio);
      if (nw < minW && minW <= maxWFit) { nw = minW; nh = nw / normRatio; }
      if (nw > maxWFit) { nw = maxWFit; nh = nw / normRatio; }
      if (_cropHandle == _CropHandle.tl) { l = ri - nw; t = b - nh; }
      else if (_cropHandle == _CropHandle.tr) { ri = l + nw; t = b - nh; }
      else if (_cropHandle == _CropHandle.bl) { l = ri - nw; b = t + nh; }
      else { ri = l + nw; b = t + nh; }
    }
    setState(() => _doc = _doc.copyWith(cropRect: Rect.fromLTRB(l, t, ri, b)));
  }

  void _resetAll() {
    _mosaicDebounce?.cancel();
    _mosaicKey++;
    final prevMosaic = _mosaicImage;
    setState(() {
      _undoStack.clear(); _redoStack.clear(); _selectedTextIdx = null; _selectedEmojiIdx = null;
      _activeStroke = null; _mosaicImage = null; _textDraftActive = false; _textCtrl.clear();
      _doc = const PhotoEditorDocument();
    });
    if (prevMosaic != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => prevMosaic.dispose());
    }
  }

  void _scheduleMosaicRefresh() {
    if (!_doc.strokes.any((s) => s.kind == EditorBrushKind.blur)) return;
    _mosaicDebounce?.cancel();
    _mosaicDebounce = Timer(const Duration(milliseconds: 120), () {
      if (mounted && _doc.strokes.any((s) => s.kind == EditorBrushKind.blur)) {
        _refreshMosaic();
      }
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      if (_textDraftActive) {
        setState(() => _textDraftActive = false);
      } else {
        Navigator.of(context).pop();
      }
      return KeyEventResult.handled;
    }
    if (_textFocus.hasFocus) return KeyEventResult.ignored;
    final kb = HardwareKeyboard.instance;
    final ctrl = kb.isControlPressed && !kb.isAltPressed && !kb.isMetaPressed;
    if (ctrl && key == LogicalKeyboardKey.keyZ) {
      if (kb.isShiftPressed) {
        _redoStroke();
      } else {
        _undoStroke();
      }
      return KeyEventResult.handled;
    }
    if (ctrl && !kb.isShiftPressed && key == LogicalKeyboardKey.keyY) {
      _redoStroke();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Focus(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Dialog(
          backgroundColor: Colors.transparent, insetPadding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900, maxHeight: 760),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0A0D12), borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x99000000), blurRadius: 36, offset: Offset(0, 12))],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
                _buildTopBar(p),
                Expanded(child: _buildCanvasArea(p)),
                _buildBottomDock(p),
              ]),
            ),
          ),
      ),
    );
  }

  Widget _buildTopBar(ExteraPalette p) => Container(
    height: 54, padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(color: const Color(0xFF0E1219), border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)))),
    child: Row(children: <Widget>[
      _BarAction(icon: 'clear', label: 'Reset', color: _doc.isIdentity ? Colors.white30 : Colors.white70, onTap: _doc.isIdentity ? null : _resetAll),
      const Expanded(child: Text('Edit Photo', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600))),
      _BarAction(icon: 'close', label: 'Cancel', color: Colors.white70, onTap: () => Navigator.of(context).pop()),
      const SizedBox(width: 8),
      _BarAction(icon: 'check', label: 'Done', color: p.onAccent, bg: p.accent, onTap: () {
        _commitActiveTextIfDirty();
        Navigator.of(context).pop(_doc);
      }),
    ]),
  );

  Widget _buildCanvasArea(ExteraPalette p) {
    final src = _srcImage;
    if (_loadFailed) {
      return const Center(child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
        SolarIcon('photo', size: 36, color: Colors.white38), SizedBox(height: 8),
        Text('Unable to decode image', style: TextStyle(color: Colors.white54, fontSize: 13)),
      ]));
    }
    if (src == null) return Center(child: CircularProgressIndicator(color: p.accent, strokeWidth: 2.2));
    final rot = _rotSize, isCrop = _tool == _EditorTool.crop;
    final viewCrop = isCrop ? kFullCropRect : _doc.cropRect;
    final aspect = isCrop ? (rot.width / math.max(1.0, rot.height)) : ((_doc.cropRect.width * rot.width) / math.max(1.0, _doc.cropRect.height * rot.height));
    final matrix = buildPhotoColorMatrix(_doc.adjustments);

    return Container(
      color: const Color(0xFF0A0D12), padding: const EdgeInsets.all(18), alignment: Alignment.center,
      child: AspectRatio(
        aspectRatio: aspect.clamp(0.25, 4.0),
        child: LayoutBuilder(builder: (context, bounds) {
          final w = bounds.maxWidth, h = bounds.maxHeight;
          final cropPx = isCrop ? Rect.fromLTWH(_doc.cropRect.left * w, _doc.cropRect.top * h, _doc.cropRect.width * w, _doc.cropRect.height * h) : Rect.fromLTWH(0, 0, w, h);
          final allStrokes = <EditorStroke>[..._doc.strokes, if (_activeStroke != null) _activeStroke!];
          final refScale = math.min(cropPx.width, cropPx.height) / kEditorReferenceEdge;
          return Stack(clipBehavior: Clip.hardEdge, fit: StackFit.expand, children: <Widget>[
            ColorFiltered(colorFilter: ColorFilter.matrix(matrix), child: CustomPaint(painter: _BaseImagePainter(image: src, quarterTurns: _doc.quarterTurns, flipH: _doc.flipH, flipV: _doc.flipV, cropRect: viewCrop))),
            CustomPaint(painter: _OverlaysPainter(cropPx: cropPx, vignette: _doc.adjustments.vignette, strokes: allStrokes, mosaicImage: _mosaicImage, texts: _doc.texts)),
            for (var i = 0; i < _doc.emojis.length; i++) _buildDraggableItem(
              pos: _doc.emojis[i].position, cropPx: cropPx,
              width: 58.0 * _doc.emojis[i].scale * refScale, height: 58.0 * _doc.emojis[i].scale * refScale,
              selected: _tool == _EditorTool.stickers && _selectedEmojiIdx == i, active: _tool == _EditorTool.stickers,
              accent: p.accent, child: Center(child: AppleEmojiGlyph(emoji: _doc.emojis[i].emoji, size: 53.0 * _doc.emojis[i].scale * refScale)),
              onSelect: () => setState(() => _selectedEmojiIdx = i),
              onMove: (np) { final next = List<EditorEmojiItem>.of(_doc.emojis); next[i] = next[i].copyWith(position: np); setState(() => _doc = _doc.copyWith(emojis: next)); },
            ),
            if (!isCrop) for (var i = 0; i < _doc.texts.length; i++) _buildDraggableItem(
              pos: _doc.texts[i].position, cropPx: cropPx,
              width: math.max(96.0, _doc.texts[i].text.length * _doc.texts[i].fontSize * 0.58 * refScale),
              height: math.max(44.0, _doc.texts[i].fontSize * 1.9 * refScale),
              selected: _tool == _EditorTool.text && _selectedTextIdx == i, active: _tool == _EditorTool.text,
              accent: p.accent, child: const SizedBox.expand(),
              onSelect: () => _selectText(i),
              onMove: (np) { final next = List<EditorTextItem>.of(_doc.texts); next[i] = next[i].copyWith(position: np); setState(() => _doc = _doc.copyWith(texts: next)); },
            ),
            if (isCrop) GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (d) => _onCropPanStart(d.localPosition, w, h),
              onPanUpdate: (d) => _onCropPanUpdate(d.delta, w, h),
              onPanEnd: (_) => _cropHandle = _CropHandle.none, onPanCancel: () => _cropHandle = _CropHandle.none,
              child: CustomPaint(painter: _CropMaskPainter(cropRect: _doc.cropRect, accent: p.accent)),
            ),
            if (_tool == _EditorTool.draw) GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (d) {
                if (_brush == EditorBrushKind.blur && _mosaicImage == null) _refreshMosaic();
                final np = Offset((d.localPosition.dx / w).clamp(0.0, 1.0), (d.localPosition.dy / h).clamp(0.0, 1.0));
                setState(() => _activeStroke = EditorStroke(kind: _brush, points: <Offset>[np], color: _brushColor, strokeWidth: _brushWidth));
              },
              onPanUpdate: (d) {
                final a = _activeStroke; if (a == null) return;
                final np = Offset((d.localPosition.dx / w).clamp(0.0, 1.0), (d.localPosition.dy / h).clamp(0.0, 1.0));
                setState(() => _activeStroke = a.copyWith(points: a.kind == EditorBrushKind.arrow ? <Offset>[a.points.first, np] : <Offset>[...a.points, np]));
              },
              onPanEnd: (_) {
                final a = _activeStroke; if (a == null) return;
                setState(() { _undoStack.add(_doc.strokes); _redoStack.clear(); _doc = _doc.copyWith(strokes: <EditorStroke>[..._doc.strokes, a]); _activeStroke = null; });
              },
              onPanCancel: () => setState(() => _activeStroke = null),
            ),
          ]);
        }),
      ),
    );
  }

  Widget _buildDraggableItem({
    required Offset pos, required Rect cropPx, required double width, required double height,
    required bool selected, required bool active, required Color accent, required Widget child,
    required VoidCallback onSelect, required ValueChanged<Offset> onMove,
  }) => Positioned(
    left: cropPx.left + pos.dx * cropPx.width - width * 0.5, top: cropPx.top + pos.dy * cropPx.height - height * 0.5, width: width, height: height,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: active ? onSelect : null, onPanStart: active ? (_) => onSelect() : null,
      onPanUpdate: active ? (d) => onMove(Offset((pos.dx + d.delta.dx / cropPx.width).clamp(0.04, 0.96), (pos.dy + d.delta.dy / cropPx.height).clamp(0.04, 0.96))) : null,
      child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), border: selected ? Border.all(color: accent, width: 1.6) : null), child: child),
    ),
  );

  Widget _buildBottomDock(ExteraPalette p) => Container(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
    decoration: BoxDecoration(color: const Color(0xFF0E1219), border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.08)))),
    child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
      SizedBox(
        height: 92,
        child: ClipRect(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            layoutBuilder: (currentChild, previousChildren) => Stack(
              alignment: Alignment.center,
              children: <Widget>[
                for (final prev in previousChildren) IgnorePointer(child: prev),
                if (currentChild != null) currentChild,
              ],
            ),
            child: KeyedSubtree(
              key: ValueKey<_EditorTool>(_tool),
              child: _buildToolPanel(p),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      ExteraSlidingPillBar<_EditorTool>(
        selected: _tool, pillColor: p.accent, backgroundColor: Colors.white.withValues(alpha: 0.08),
        activeTextColor: p.onAccent, inactiveTextColor: Colors.white70, height: 36,
        onSelected: (t) { setState(() => _tool = t); if (t != _EditorTool.crop && _doc.strokes.any((s) => s.kind == EditorBrushKind.blur)) _refreshMosaic(); },
        items: const <ExteraPillTabItem<_EditorTool>>[
          ExteraPillTabItem(value: _EditorTool.crop, label: 'Crop'),
          ExteraPillTabItem(value: _EditorTool.draw, label: 'Draw'),
          ExteraPillTabItem(value: _EditorTool.text, label: 'Text'),
          ExteraPillTabItem(value: _EditorTool.stickers, label: 'Stickers'),
          ExteraPillTabItem(value: _EditorTool.adjust, label: 'Adjust'),
        ],
      ),
    ]),
  );

  Widget _buildToolPanel(ExteraPalette p) => switch (_tool) {
    _EditorTool.crop => Center(child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: <Widget>[
      for (final preset in const <String>['Free', '1:1', '4:3', '16:9'])
        _ToolChip(icon: 'maximize', label: preset, active: _doc.cropPreset == preset, accent: p.accent, onTap: () => _setPreset(preset)),
      _ToolChip(icon: 'forward', label: 'Rotate 90°', active: _doc.quarterTurns % 4 != 0, accent: p.accent, onTap: _rotate90),
      _ToolChip(icon: 'back', label: 'Flip H', active: _doc.flipH, accent: p.accent, onTap: () {
        setState(() => _doc = _doc.copyWith(flipH: !_doc.flipH));
        if (_doc.strokes.any((s) => s.kind == EditorBrushKind.blur)) _refreshMosaic();
      }),
      _ToolChip(icon: 'back', label: 'Flip V', rotateIcon: true, active: _doc.flipV, accent: p.accent, onTap: () {
        setState(() => _doc = _doc.copyWith(flipV: !_doc.flipV));
        if (_doc.strokes.any((s) => s.kind == EditorBrushKind.blur)) _refreshMosaic();
      }),
    ])),
    _EditorTool.draw => _buildDrawPanel(p),
    _EditorTool.text => _buildTextPanel(p),
    _EditorTool.stickers => _buildStickersPanel(p),
    _EditorTool.adjust => _buildAdjustPanel(p),
  };

  Widget _buildDrawPanel(ExteraPalette p) => Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
    SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: <Widget>[
      _ToolChip(icon: 'edit', label: 'Pen', active: _brush == EditorBrushKind.pen, accent: p.accent, onTap: () => setState(() => _brush = EditorBrushKind.pen)),
      const SizedBox(width: 6), _ToolChip(icon: 'palette', label: 'Marker', active: _brush == EditorBrushKind.marker, accent: p.accent, onTap: () => setState(() => _brush = EditorBrushKind.marker)),
      const SizedBox(width: 6), _ToolChip(icon: 'chevron_right', label: 'Arrow', active: _brush == EditorBrushKind.arrow, accent: p.accent, onTap: () => setState(() => _brush = EditorBrushKind.arrow)),
      const SizedBox(width: 6), _ToolChip(icon: 'eye_off', label: 'Blur', active: _brush == EditorBrushKind.blur, accent: p.accent, onTap: () { setState(() => _brush = EditorBrushKind.blur); _refreshMosaic(); }),
      const SizedBox(width: 12), _ToolChip(icon: 'reply', label: 'Undo', active: false, accent: p.accent, onTap: _undoStack.isEmpty ? null : _undoStroke),
      const SizedBox(width: 6), _ToolChip(icon: 'forward', label: 'Redo', active: false, accent: p.accent, onTap: _redoStack.isEmpty ? null : _redoStroke),
    ])),
    const SizedBox(height: 8),
    Row(children: <Widget>[
      if (_brush != EditorBrushKind.blur) _SwatchRow(selected: _brushColor, onChanged: (c) => setState(() => _brushColor = c))
      else const Text('Mosaic redaction brush', style: TextStyle(color: Colors.white54, fontSize: 12)),
      const Spacer(), const Text('Size', style: TextStyle(color: Colors.white60, fontSize: 12)),
      SizedBox(width: 150, child: Slider(value: _brushWidth, min: 2, max: 22, activeColor: p.accent, inactiveColor: Colors.white24, onChanged: (v) => setState(() => _brushWidth = v))),
    ]),
  ]);

  Widget _buildTextPanel(ExteraPalette p) {
    final hasSel = _selectedTextIdx != null && _selectedTextIdx! < _doc.texts.length;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
      Row(children: <Widget>[
        Expanded(child: Container(
          height: 34, padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)), alignment: Alignment.center,
          child: TextField(controller: _textCtrl, focusNode: _textFocus, onTap: () => setState(() => _textDraftActive = true), onSubmitted: (_) => _commitText(),
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: const InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: 'Type overlay text…', hintStyle: TextStyle(color: Colors.white38, fontSize: 13))),
        )),
        const SizedBox(width: 6), _ToolChip(icon: hasSel ? 'check' : 'add', label: hasSel ? 'Update' : 'Add', active: true, accent: p.accent, onTap: _commitText),
        const SizedBox(width: 6), _ToolChip(icon: 'add', label: 'New', active: false, accent: p.accent, onTap: () { setState(() { _selectedTextIdx = null; _textDraftActive = true; _textCtrl.clear(); }); _textFocus.requestFocus(); }),
        const SizedBox(width: 6), _ToolChip(icon: 'mini_quote', label: 'Boxed', active: _textBoxed, accent: p.accent, onTap: () { final next = !_textBoxed; setState(() => _textBoxed = next); _updateSelectedText(boxed: next); }),
        if (hasSel) ...<Widget>[const SizedBox(width: 6), _ToolChip(icon: 'delete', label: 'Delete', active: false, accent: p.danger, onTap: () { final next = List<EditorTextItem>.of(_doc.texts)..removeAt(_selectedTextIdx!); setState(() { _doc = _doc.copyWith(texts: next); _selectedTextIdx = null; _textCtrl.clear(); }); })],
      ]),
      const SizedBox(height: 8),
      Row(children: <Widget>[
        _SwatchRow(selected: _textColor, onChanged: (c) { setState(() => _textColor = c); _updateSelectedText(color: c); }),
        const Spacer(), const Text('Size', style: TextStyle(color: Colors.white60, fontSize: 12)),
        SizedBox(width: 140, child: Slider(value: _textSize, min: 14, max: 52, activeColor: p.accent, inactiveColor: Colors.white24, onChanged: (v) { setState(() => _textSize = v); _updateSelectedText(fontSize: v); })),
      ]),
    ]);
  }

  Widget _buildStickersPanel(ExteraPalette p) {
    final hasSel = _selectedEmojiIdx != null && _selectedEmojiIdx! < _doc.emojis.length;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
      SizedBox(height: 44, child: ListView.separated(
        scrollDirection: Axis.horizontal, itemCount: _kStickerEmojis.length, separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) => GestureDetector(
          onTap: () => _addEmoji(_kStickerEmojis[i]),
          child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)), alignment: Alignment.center, child: AppleEmojiGlyph(emoji: _kStickerEmojis[i], size: 26)),
        ),
      )),
      const SizedBox(height: 8),
      Row(children: <Widget>[
        Text(hasSel ? 'Drag stamp on photo to move' : 'Tap a stamp to add it', style: const TextStyle(color: Colors.white54, fontSize: 12)),
        const Spacer(),
        if (hasSel) ...<Widget>[
          const Text('Scale', style: TextStyle(color: Colors.white60, fontSize: 12)),
          SizedBox(width: 140, child: Slider(value: _doc.emojis[_selectedEmojiIdx!].scale, min: 0.5, max: 2.5, activeColor: p.accent, inactiveColor: Colors.white24, onChanged: (v) { final next = List<EditorEmojiItem>.of(_doc.emojis); next[_selectedEmojiIdx!] = next[_selectedEmojiIdx!].copyWith(scale: v); setState(() => _doc = _doc.copyWith(emojis: next)); })),
          _ToolChip(icon: 'delete', label: 'Delete', active: false, accent: p.danger, onTap: () { final next = List<EditorEmojiItem>.of(_doc.emojis)..removeAt(_selectedEmojiIdx!); setState(() { _doc = _doc.copyWith(emojis: next); _selectedEmojiIdx = null; }); }),
        ],
      ]),
    ]);
  }

  Widget _buildAdjustPanel(ExteraPalette p) {
    final a = _doc.adjustments;
    void setAdj(PhotoAdjustments next) {
      setState(() => _doc = _doc.copyWith(adjustments: next));
      _scheduleMosaicRefresh();
    }
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
      Row(children: <Widget>[
        Expanded(child: _AdjSlider(label: 'Brightness', value: a.brightness, min: -1, max: 1, accent: p.accent, onChanged: (v) => setAdj(a.copyWith(brightness: v)))), const SizedBox(width: 10),
        Expanded(child: _AdjSlider(label: 'Contrast', value: a.contrast, min: -1, max: 1, accent: p.accent, onChanged: (v) => setAdj(a.copyWith(contrast: v)))), const SizedBox(width: 10),
        Expanded(child: _AdjSlider(label: 'Saturation', value: a.saturation, min: -1, max: 1, accent: p.accent, onChanged: (v) => setAdj(a.copyWith(saturation: v)))),
      ]),
      const SizedBox(height: 6),
      Row(children: <Widget>[
        Expanded(child: _AdjSlider(label: 'Warmth', value: a.warmth, min: -1, max: 1, accent: p.accent, onChanged: (v) => setAdj(a.copyWith(warmth: v)))), const SizedBox(width: 10),
        Expanded(child: _AdjSlider(label: 'Vignette', value: a.vignette, min: 0, max: 1, accent: p.accent, onChanged: (v) => setAdj(a.copyWith(vignette: v)))), const SizedBox(width: 10),
        const Expanded(child: Align(alignment: Alignment.centerLeft, child: Text('Double-tap slider to reset', style: TextStyle(color: Colors.white38, fontSize: 11.2)))),
      ]),
    ]);
  }
}

class _BaseImagePainter extends CustomPainter {
  const _BaseImagePainter({required this.image, required this.quarterTurns, required this.flipH, required this.flipV, required this.cropRect});
  final ui.Image image; final int quarterTurns; final bool flipH, flipV; final Rect cropRect;
  @override void paint(Canvas canvas, Size size) => paintPhotoBaseImage(canvas, image, Offset.zero & size, quarterTurns: quarterTurns, flipH: flipH, flipV: flipV, cropRect: cropRect);
  @override bool shouldRepaint(covariant _BaseImagePainter old) => old.image != image || old.quarterTurns != quarterTurns || old.flipH != flipH || old.flipV != flipV || old.cropRect != cropRect;
}

class _OverlaysPainter extends CustomPainter {
  const _OverlaysPainter({required this.cropPx, required this.vignette, required this.strokes, required this.mosaicImage, required this.texts});
  final Rect cropPx; final double vignette; final List<EditorStroke> strokes; final ui.Image? mosaicImage; final List<EditorTextItem> texts;
  @override void paint(Canvas canvas, Size size) {
    paintPhotoVignette(canvas, cropPx, vignette);
    paintPhotoStrokes(canvas, cropPx, strokes, mosaicImage: mosaicImage);
    for (final t in texts) { paintPhotoTextItem(canvas, cropPx, t); }
  }
  @override bool shouldRepaint(covariant _OverlaysPainter old) => true;
}

class _CropMaskPainter extends CustomPainter {
  const _CropMaskPainter({required this.cropRect, required this.accent});
  final Rect cropRect; final Color accent;
  @override void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(cropRect.left * size.width, cropRect.top * size.height, cropRect.width * size.width, cropRect.height * size.height);
    canvas.drawPath(Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addRect(rect)), Paint()..color = const Color(0x99000000));
    canvas.drawRect(rect, Paint()..color = accent..style = PaintingStyle.stroke..strokeWidth = 1.8);
    final grid = Paint()..color = Colors.white.withValues(alpha: 0.3)..strokeWidth = 0.8;
    for (var i = 1; i <= 2; i++) {
      final x = rect.left + rect.width * (i / 3), y = rect.top + rect.height * (i / 3);
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), grid); canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), grid);
    }
    final len = math.min(20.0, math.min(rect.width, rect.height) * 0.25);
    final c = Paint()..color = Colors.white..strokeWidth = 3.2..strokeCap = StrokeCap.round;
    void corner(Offset o, double sx, double sy) { canvas.drawLine(o, Offset(o.dx + sx * len, o.dy), c); canvas.drawLine(o, Offset(o.dx, o.dy + sy * len), c); }
    corner(rect.topLeft, 1, 1); corner(rect.topRight, -1, 1); corner(rect.bottomLeft, 1, -1); corner(rect.bottomRight, -1, -1);
  }
  @override bool shouldRepaint(covariant _CropMaskPainter old) => old.cropRect != cropRect || old.accent != accent;
}

class _BarAction extends StatelessWidget {
  const _BarAction({required this.icon, required this.label, required this.color, this.bg, this.onTap});
  final String icon, label; final Color color; final Color? bg; final VoidCallback? onTap;
  @override Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque, onTap: onTap,
    child: MouseRegion(cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click, child: Container(
      height: 32, padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: bg ?? Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
      child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[SolarIcon(icon, size: 14, color: color), const SizedBox(width: 6), Text(label, style: TextStyle(color: color, fontSize: 12.6, fontWeight: FontWeight.w600))]),
    )),
  );
}

class _ToolChip extends StatelessWidget {
  const _ToolChip({required this.icon, required this.label, required this.active, required this.accent, required this.onTap, this.rotateIcon = false});
  final String icon, label; final bool active, rotateIcon; final Color accent; final VoidCallback? onTap;
  @override Widget build(BuildContext context) {
    final fg = onTap == null ? Colors.white30 : (active ? Colors.white : Colors.white70);
    final glyph = SolarIcon(icon, size: 13.5, color: active ? accent : fg);
    return GestureDetector(
      behavior: HitTestBehavior.opaque, onTap: onTap,
      child: MouseRegion(cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click, child: Container(
        height: 30, padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: active ? accent.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(999), border: Border.all(color: active ? accent.withValues(alpha: 0.7) : Colors.transparent)),
        child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[rotateIcon ? Transform.rotate(angle: math.pi / 2, child: glyph) : glyph, const SizedBox(width: 5), Text(label, style: TextStyle(color: fg, fontSize: 11.8, fontWeight: active ? FontWeight.w600 : FontWeight.w500))]),
      )),
    );
  }
}

class _SwatchRow extends StatelessWidget {
  const _SwatchRow({required this.selected, required this.onChanged});
  final Color selected; final ValueChanged<Color> onChanged;
  @override Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
    for (final c in _kSwatches) GestureDetector(
      onTap: () => onChanged(c),
      child: Container(width: 22, height: 22, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: selected == c ? Colors.white : Colors.white24, width: selected == c ? 2.4 : 1.0))),
    ),
  ]);
}

class _AdjSlider extends StatelessWidget {
  const _AdjSlider({required this.label, required this.value, required this.min, required this.max, required this.accent, required this.onChanged});
  final String label; final double value, min, max; final Color accent; final ValueChanged<double> onChanged;
  @override Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque, onDoubleTap: () => onChanged(0.0),
    child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
      Row(children: <Widget>[Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11.2, fontWeight: FontWeight.w500)), const Spacer(), Text((value * 100).round().toString(), style: TextStyle(color: value.abs() > 0.005 ? accent : Colors.white38, fontSize: 11))]),
      SliderTheme(data: SliderThemeData(trackHeight: 2.6, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6), overlayShape: const RoundSliderOverlayShape(overlayRadius: 12), activeTrackColor: accent, inactiveTrackColor: Colors.white24, thumbColor: Colors.white),
        child: Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged)),
    ]),
  );
}
