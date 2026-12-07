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
    this.isFreeText = false,
    this.cachedInkArgb,
    this.cachedOutlineArgb,
    this.cachedOutlineWidthNorm,
    this.cachedBackdropArgb,
    this.cachedSourceEmNorm,
    this.cachedSourceColPitchNorm,
    this.cachedStrokeRatioQ,
    this.cachedSourceColumnCount,
    this.skipLayout = false,
    this.needsPatch = true,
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
        isFreeText: map['isFreeText'] as bool? ?? false,
        cachedInkArgb: map['cachedInkArgb'] as int?,
        cachedOutlineArgb: map['cachedOutlineArgb'] as int?,
        cachedOutlineWidthNorm: (map['cachedOutlineWidthNorm'] as num?)
            ?.toDouble(),
        cachedBackdropArgb: map['cachedBackdropArgb'] as int?,
        cachedSourceEmNorm: (map['cachedSourceEmNorm'] as num?)?.toDouble(),
        cachedSourceColPitchNorm: (map['cachedSourceColPitchNorm'] as num?)
            ?.toDouble(),
        cachedStrokeRatioQ: (map['cachedStrokeRatioQ'] as num?)?.toDouble(),
        cachedSourceColumnCount: map['cachedSourceColumnCount'] as int?,
        skipLayout: map['skipLayout'] as bool? ?? false,
        needsPatch: map['needsPatch'] as bool? ?? true,
      );

  final String bubbleId;
  final int order;
  final BubbleKind kind;
  final Rect textBox;
  final Rect? bubbleBox;
  final TextOrientation orientation;
  final String sourceText;
  final String translatedText;
  final bool isFreeText;
  final int? cachedInkArgb;
  final int? cachedOutlineArgb;
  final double? cachedOutlineWidthNorm;
  final int? cachedBackdropArgb;
  final double? cachedSourceEmNorm;
  final double? cachedSourceColPitchNorm;
  final double? cachedStrokeRatioQ;
  final int? cachedSourceColumnCount;

  /// When true, this bubble participates in twin-bubble boundary clipping and
  /// page-level font-size calibration using its cached metrics, but skips
  /// contour extraction & typesetting because its `CachedBubbleLayout` is
  /// already valid.
  final bool skipLayout;

  /// Whether PNG erasure patch synthesis should run for this bubble when
  /// `PageLayoutInput.generatePatches` is enabled.
  final bool needsPatch;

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
    if (isFreeText) 'isFreeText': isFreeText,
    if (cachedInkArgb != null) 'cachedInkArgb': cachedInkArgb,
    if (cachedOutlineArgb != null) 'cachedOutlineArgb': cachedOutlineArgb,
    if (cachedOutlineWidthNorm != null)
      'cachedOutlineWidthNorm': cachedOutlineWidthNorm,
    if (cachedBackdropArgb != null) 'cachedBackdropArgb': cachedBackdropArgb,
    if (cachedSourceEmNorm != null) 'cachedSourceEmNorm': cachedSourceEmNorm,
    if (cachedSourceColPitchNorm != null)
      'cachedSourceColPitchNorm': cachedSourceColPitchNorm,
    if (cachedStrokeRatioQ != null) 'cachedStrokeRatioQ': cachedStrokeRatioQ,
    if (cachedSourceColumnCount != null)
      'cachedSourceColumnCount': cachedSourceColumnCount,
    if (skipLayout) 'skipLayout': skipLayout,
    if (!needsPatch) 'needsPatch': needsPatch,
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
    this.abortOnDecodeFailure = false,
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

  /// When true and [encodedImageBytes] is provided (with [decodedRgba] null),
  /// aborts immediately with an empty list if `img.decodeImage` fails so the
  /// caller can fall back to Flutter's native codec without burning CPU on a
  /// throwaway synthetic layout pass.
  final bool abortOnDecodeFailure;
}

@immutable
class BubbleLayoutOutput {
  const BubbleLayoutOutput({
    required this.bubbleId,
    required this.glyphs,
    required this.inkArgb,
    required this.usedFontSize,
    this.outlineArgb,
    this.outlineWidthNorm,
    this.backdropArgb,
    this.sourceEmNorm,
    this.sourceColPitchNorm,
    this.strokeRatioQ,
    this.sourceColumnCount,
    this.detectedOrientation,
    this.patchPngBytes,
    this.patchRect,
    this.overflowFallback = false,
    this.falsePositive = false,
    this.hasAnalyzedInk = true,
    this.unifiedFontSizeNorm,
    this.skippedLayout = false,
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
      outlineArgb: map['outlineArgb'] as int?,
      outlineWidthNorm: (map['outlineWidthNorm'] as num?)?.toDouble(),
      backdropArgb: map['backdropArgb'] as int?,
      sourceEmNorm: (map['sourceEmNorm'] as num?)?.toDouble(),
      sourceColPitchNorm: (map['sourceColPitchNorm'] as num?)?.toDouble(),
      strokeRatioQ: (map['strokeRatioQ'] as num?)?.toDouble(),
      sourceColumnCount: map['sourceColumnCount'] as int?,
      detectedOrientation: map['detectedOrientation'] == null
          ? null
          : TextOrientation.values[map['detectedOrientation'] as int],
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
      unifiedFontSizeNorm: (map['unifiedFontSizeNorm'] as num?)?.toDouble(),
      skippedLayout: map['skippedLayout'] as bool? ?? false,
    );
  }

  final String bubbleId;
  final List<GlyphPlacement> glyphs;
  final int inkArgb;
  final double usedFontSize;
  final int? outlineArgb;
  final double? outlineWidthNorm;
  final int? backdropArgb;
  final double? sourceEmNorm;
  final double? sourceColPitchNorm;
  final double? strokeRatioQ;
  final int? sourceColumnCount;
  final TextOrientation? detectedOrientation;
  final Uint8List? patchPngBytes;
  final Rect? patchRect;
  final bool overflowFallback;
  final bool falsePositive;

  /// `true` when [inkArgb] & typography metrics were sampled from real source
  /// pixels; `false` when computed on a synthetic contour without image pixels.
  final bool hasAnalyzedInk;

  /// Unified page font size when `FontSizePolicy.unifyPage` was active.
  final double? unifiedFontSizeNorm;

  /// `true` when this bubble reused its cached layout and skipped contour/typeset.
  final bool skippedLayout;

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
    if (outlineArgb != null) 'outlineArgb': outlineArgb,
    if (outlineWidthNorm != null) 'outlineWidthNorm': outlineWidthNorm,
    if (backdropArgb != null) 'backdropArgb': backdropArgb,
    if (sourceEmNorm != null) 'sourceEmNorm': sourceEmNorm,
    if (sourceColPitchNorm != null) 'sourceColPitchNorm': sourceColPitchNorm,
    if (strokeRatioQ != null) 'strokeRatioQ': strokeRatioQ,
    if (sourceColumnCount != null) 'sourceColumnCount': sourceColumnCount,
    if (detectedOrientation != null)
      'detectedOrientation': detectedOrientation!.index,
    if (patchRect != null) ...{
      'pl': patchRect!.left,
      'pt': patchRect!.top,
      'pr': patchRect!.right,
      'pb': patchRect!.bottom,
    },
    'overflowFallback': overflowFallback,
    'falsePositive': falsePositive,
    'hasAnalyzedInk': hasAnalyzedInk,
    if (unifiedFontSizeNorm != null) 'unifiedFontSizeNorm': unifiedFontSizeNorm,
    if (skippedLayout) 'skippedLayout': skippedLayout,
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
