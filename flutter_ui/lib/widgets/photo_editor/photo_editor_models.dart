import 'dart:ui';

import 'package:flutter/foundation.dart';

const Rect kFullCropRect = Rect.fromLTWH(0.0, 0.0, 1.0, 1.0);
const double kEditorReferenceEdge = 420.0;

@immutable
class PhotoAdjustments {
  const PhotoAdjustments({
    this.brightness = 0.0,
    this.contrast = 0.0,
    this.saturation = 0.0,
    this.warmth = 0.0,
    this.vignette = 0.0,
  });

  final double brightness;
  final double contrast;
  final double saturation;
  final double warmth;
  final double vignette;

  bool get isIdentity =>
      brightness.abs() <= 0.001 &&
      contrast.abs() <= 0.001 &&
      saturation.abs() <= 0.001 &&
      warmth.abs() <= 0.001 &&
      vignette.abs() <= 0.001;

  PhotoAdjustments copyWith({
    double? brightness,
    double? contrast,
    double? saturation,
    double? warmth,
    double? vignette,
  }) => PhotoAdjustments(
    brightness: brightness ?? this.brightness,
    contrast: contrast ?? this.contrast,
    saturation: saturation ?? this.saturation,
    warmth: warmth ?? this.warmth,
    vignette: vignette ?? this.vignette,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PhotoAdjustments &&
          other.brightness == brightness &&
          other.contrast == contrast &&
          other.saturation == saturation &&
          other.warmth == warmth &&
          other.vignette == vignette);

  @override
  int get hashCode =>
      Object.hash(brightness, contrast, saturation, warmth, vignette);
}

enum EditorBrushKind { pen, marker, arrow, blur }

@immutable
class EditorStroke {
  const EditorStroke({
    required this.kind,
    required this.points,
    required this.color,
    required this.strokeWidth,
  });

  final EditorBrushKind kind;
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  EditorStroke copyWith({
    EditorBrushKind? kind,
    List<Offset>? points,
    Color? color,
    double? strokeWidth,
  }) => EditorStroke(
    kind: kind ?? this.kind,
    points: points ?? this.points,
    color: color ?? this.color,
    strokeWidth: strokeWidth ?? this.strokeWidth,
  );
}

@immutable
class EditorTextItem {
  const EditorTextItem({
    required this.text,
    required this.position,
    required this.color,
    this.fontSize = 26.0,
    this.boxed = false,
  });

  final String text;
  final Offset position;
  final Color color;
  final double fontSize;
  final bool boxed;

  EditorTextItem copyWith({
    String? text,
    Offset? position,
    Color? color,
    double? fontSize,
    bool? boxed,
  }) => EditorTextItem(
    text: text ?? this.text,
    position: position ?? this.position,
    color: color ?? this.color,
    fontSize: fontSize ?? this.fontSize,
    boxed: boxed ?? this.boxed,
  );
}

@immutable
class EditorEmojiItem {
  const EditorEmojiItem({
    required this.emoji,
    required this.position,
    this.scale = 1.0,
  });

  final String emoji;
  final Offset position;
  final double scale;

  EditorEmojiItem copyWith({String? emoji, Offset? position, double? scale}) =>
      EditorEmojiItem(
        emoji: emoji ?? this.emoji,
        position: position ?? this.position,
        scale: scale ?? this.scale,
      );
}

@immutable
class PhotoEditorDocument {
  const PhotoEditorDocument({
    this.cropRect = kFullCropRect,
    this.cropPreset = 'Free',
    this.quarterTurns = 0,
    this.flipH = false,
    this.flipV = false,
    this.adjustments = const PhotoAdjustments(),
    this.strokes = const <EditorStroke>[],
    this.texts = const <EditorTextItem>[],
    this.emojis = const <EditorEmojiItem>[],
  });

  final Rect cropRect;
  final String cropPreset;
  final int quarterTurns;
  final bool flipH;
  final bool flipV;
  final PhotoAdjustments adjustments;
  final List<EditorStroke> strokes;
  final List<EditorTextItem> texts;
  final List<EditorEmojiItem> emojis;

  bool get isCropIdentity =>
      cropRect.left.abs() <= 0.005 &&
      cropRect.top.abs() <= 0.005 &&
      (cropRect.width - 1.0).abs() <= 0.005 &&
      (cropRect.height - 1.0).abs() <= 0.005;

  bool get isIdentity =>
      quarterTurns % 4 == 0 &&
      !flipH &&
      !flipV &&
      isCropIdentity &&
      adjustments.isIdentity &&
      strokes.isEmpty &&
      texts.isEmpty &&
      emojis.isEmpty;

  String get summaryLabel {
    final parts = <String>[];
    if (!isCropIdentity) parts.add(cropPreset == 'Free' ? 'Cropped' : cropPreset);
    if (quarterTurns % 4 != 0) parts.add('${(quarterTurns % 4) * 90}°');
    if (flipH || flipV) parts.add('Flipped');
    if (!adjustments.isIdentity) parts.add('Adjusted');
    if (strokes.isNotEmpty) parts.add('Drawn');
    if (texts.isNotEmpty) parts.add('Text');
    if (emojis.isNotEmpty) parts.add('Stickers');
    return parts.isEmpty ? 'Original' : parts.join(', ');
  }

  PhotoEditorDocument copyWith({
    Rect? cropRect,
    String? cropPreset,
    int? quarterTurns,
    bool? flipH,
    bool? flipV,
    PhotoAdjustments? adjustments,
    List<EditorStroke>? strokes,
    List<EditorTextItem>? texts,
    List<EditorEmojiItem>? emojis,
  }) => PhotoEditorDocument(
    cropRect: cropRect ?? this.cropRect,
    cropPreset: cropPreset ?? this.cropPreset,
    quarterTurns: quarterTurns ?? this.quarterTurns,
    flipH: flipH ?? this.flipH,
    flipV: flipV ?? this.flipV,
    adjustments: adjustments ?? this.adjustments,
    strokes: strokes ?? this.strokes,
    texts: texts ?? this.texts,
    emojis: emojis ?? this.emojis,
  );
}
