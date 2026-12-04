import 'dart:ui' show Offset, Rect;

import 'package:flutter/foundation.dart';

import '../contract/models.dart';
import '../contract/settings.dart';

@immutable
class BubbleLayoutInput {
  const BubbleLayoutInput({
    required this.bubbleId,
    required this.order,
    required this.kind,
    required this.textBox,
    this.bubbleBox,
    required this.orientation,
    required this.sourceText,
    required this.translatedText,
  });

  factory BubbleLayoutInput.fromMap(Map<String, Object?> map) =>
      BubbleLayoutInput(
        bubbleId: map['bubbleId'] as String,
        order: map['order'] as int,
        kind: BubbleKind.values[map['kind'] as int],
        textBox: Rect.fromLTRB(
          (map['tl'] as num).toDouble(),
          (map['tt'] as num).toDouble(),
          (map['tr'] as num).toDouble(),
          (map['tb'] as num).toDouble(),
        ),
        bubbleBox: map['bl'] == null
            ? null
            : Rect.fromLTRB(
                (map['bl'] as num).toDouble(),
                (map['bt'] as num).toDouble(),
                (map['br'] as num).toDouble(),
                (map['bb'] as num).toDouble(),
              ),
        orientation: TextOrientation.values[map['orientation'] as int],
        sourceText: map['sourceText'] as String,
        translatedText: map['translatedText'] as String,
      );

  final String bubbleId;
  final int order;
  final BubbleKind kind;
  final Rect textBox;
  final Rect? bubbleBox;
  final TextOrientation orientation;
  final String sourceText;
  final String translatedText;

  Map<String, Object?> toMap() => {
    'bubbleId': bubbleId,
    'order': order,
    'kind': kind.index,
    'tl': textBox.left,
    'tt': textBox.top,
    'tr': textBox.right,
    'tb': textBox.bottom,
    if (bubbleBox != null) ...{
      'bl': bubbleBox!.left,
      'bt': bubbleBox!.top,
      'br': bubbleBox!.right,
      'bb': bubbleBox!.bottom,
    },
    'orientation': orientation.index,
    'sourceText': sourceText,
    'translatedText': translatedText,
  };
}

@immutable
class PageLayoutInput {
  const PageLayoutInput({
    required this.imageWidth,
    required this.imageHeight,
    required this.bubbles,
    this.encodedImageBytes,
    this.decodedRgba,
    this.fontSizePolicy = FontSizePolicy.perBubble,
    this.horizontalPolicy = HorizontalTextPolicy.followSource,
    this.generatePatches = true,
  });

  final int imageWidth;
  final int imageHeight;
  final List<BubbleLayoutInput> bubbles;
  final Uint8List? encodedImageBytes;

  /// Optional pre-decoded RGBA pixel buffer (`imageWidth * imageHeight * 4`)
  /// used when `img.decodeImage` cannot decode formats such as AVIF/HEIC/WebP.
  final Uint8List? decodedRgba;
  final FontSizePolicy fontSizePolicy;
  final HorizontalTextPolicy horizontalPolicy;
  final bool generatePatches;
}

@immutable
class BubbleLayoutOutput {
  const BubbleLayoutOutput({
    required this.bubbleId,
    required this.glyphs,
    required this.inkArgb,
    required this.usedFontSize,
    this.patchPngBytes,
    this.patchRect,
    this.overflowFallback = false,
    this.falsePositive = false,
    this.hasAnalyzedInk = true,
  });

  factory BubbleLayoutOutput.fromMap(
    Map<String, Object?> map, {
    Uint8List? patchBytes,
  }) {
    final rawGlyphs = map['glyphs'] as List<Object?>;
    final glyphs = <GlyphPlacement>[
      for (final item in rawGlyphs) _glyphFromList(item as List<Object?>),
    ];
    return BubbleLayoutOutput(
      bubbleId: map['bubbleId'] as String,
      glyphs: glyphs,
      inkArgb: map['inkArgb'] as int,
      usedFontSize: (map['usedFontSize'] as num).toDouble(),
      patchPngBytes: patchBytes,
      patchRect: map['pl'] == null
          ? null
          : Rect.fromLTRB(
              (map['pl'] as num).toDouble(),
              (map['pt'] as num).toDouble(),
              (map['pr'] as num).toDouble(),
              (map['pb'] as num).toDouble(),
            ),
      overflowFallback: map['overflowFallback'] as bool? ?? false,
      falsePositive: map['falsePositive'] as bool? ?? false,
      hasAnalyzedInk: map['hasAnalyzedInk'] as bool? ?? true,
    );
  }

  final String bubbleId;
  final List<GlyphPlacement> glyphs;
  final int inkArgb;
  final double usedFontSize;
  final Uint8List? patchPngBytes;
  final Rect? patchRect;
  final bool overflowFallback;
  final bool falsePositive;

  /// `true` when [inkArgb] was sampled from real source pixels; `false` when
  /// computed on a synthetic contour without image pixels (warm cache).
  final bool hasAnalyzedInk;

  Map<String, Object?> toMetaMap() => {
    'bubbleId': bubbleId,
    'glyphs': [
      for (final g in glyphs)
        <Object>[
          g.char,
          g.center.dx,
          g.center.dy,
          g.fontSize,
          g.rotate90,
          g.isTcy,
          g.fontWeight,
        ],
    ],
    'inkArgb': inkArgb,
    'usedFontSize': usedFontSize,
    if (patchRect != null) ...{
      'pl': patchRect!.left,
      'pt': patchRect!.top,
      'pr': patchRect!.right,
      'pb': patchRect!.bottom,
    },
    'overflowFallback': overflowFallback,
    'falsePositive': falsePositive,
    'hasAnalyzedInk': hasAnalyzedInk,
  };

  static GlyphPlacement _glyphFromList(List<Object?> raw) => GlyphPlacement(
    raw[0] as String,
    Offset((raw[1] as num).toDouble(), (raw[2] as num).toDouble()),
    (raw[3] as num).toDouble(),
    rotate90: raw[4] as bool,
    isTcy: raw.length > 5 && raw[5] as bool,
    fontWeight: raw.length > 6 ? (raw[6] as num).toInt() : 500,
  );
}
