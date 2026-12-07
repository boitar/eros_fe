import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:image/image.dart' as img;

import '../contract/models.dart';

/// Compact 1-byte chamfer distance field computed on a bubble contour ROI.
///
/// Decoupled from the tight text-ink erasure [patchRect]: the contour ROI spans
/// the enclosing speech bubble so typesetting flows naturally along curved
/// borders, while the erasure patch stays tightly bounded to `textBox + pad`
/// with transparent exterior pixels (`alpha == 0`) so bubble outlines, tails,
/// and panel frames remain 100% intact.
class BubbleContourField {
  BubbleContourField({
    required this.roiNorm,
    required this.width,
    required this.height,
    required this.chamfer,
    required this.bgR,
    required this.bgG,
    required this.bgB,
    required this.inkArgb,
    required this.usedEllipseFallback,
    required this.falsePositive,
    this.hasAnalyzedInk = true,
    this.outlineArgb,
    this.outlineWidthNorm,
    this.backdropArgb,
    this.detectedOrientation,
    this.sourceEmNorm,
    this.sourceColPitchNorm,
    this.strokeRatioQ,
    this.sourceColumnCount = 0,
  });

  /// Normalized contour ROI rectangle in full-image `[0, 1]` coordinates.
  final Rect roiNorm;

  /// Contour grid dimensions.
  final int width;
  final int height;

  /// 3-4 chamfer distance field (`0` outside, `3` per orthogonal step, `4` per
  /// diagonal step, saturated at `255`).
  final Uint8List chamfer;

  final int bgR;
  final int bgG;
  final int bgB;
  final int inkArgb;
  final bool usedEllipseFallback;
  final bool falsePositive;

  /// Whether [inkArgb] & typography metrics were sampled from real source
  /// pixels (`true`) or defaulted/restored on a synthetic contour (`false`).
  final bool hasAnalyzedInk;

  /// Optional detected outer stroke / outline color around source glyphs.
  final int? outlineArgb;

  /// Detected outline width normalized to full-image height, or `null`.
  final double? outlineWidthNorm;

  /// Optional subtle soft halo color for complex-background free text without
  /// a clean detected outline.
  final int? backdropArgb;

  /// Text reading direction inferred from ink projection when source pixels
  /// were analyzed.
  final TextOrientation? detectedOrientation;

  /// Measured original source text em-size normalized to full-image height,
  /// or `null` when unavailable (e.g. synthetic contour without source pixels).
  final double? sourceEmNorm;

  /// Measured original column pitch normalized to full-image height, or `null`.
  final double? sourceColPitchNorm;

  /// Measured stroke-width to column-width ratio (`stroke / colW`) for font
  /// weight calibration (`app.js:69, 228`).
  final double? strokeRatioQ;

  /// Number of detected primary columns in the original text.
  final int sourceColumnCount;

  BubbleContourField copyWithSourceEm(double? nextSourceEmNorm) =>
      BubbleContourField(
        roiNorm: roiNorm,
        width: width,
        height: height,
        chamfer: chamfer,
        bgR: bgR,
        bgG: bgG,
        bgB: bgB,
        inkArgb: inkArgb,
        usedEllipseFallback: usedEllipseFallback,
        falsePositive: falsePositive,
        hasAnalyzedInk: hasAnalyzedInk,
        outlineArgb: outlineArgb,
        outlineWidthNorm: outlineWidthNorm,
        backdropArgb: backdropArgb,
        detectedOrientation: detectedOrientation,
        sourceEmNorm: nextSourceEmNorm,
        sourceColPitchNorm: sourceColPitchNorm,
        strokeRatioQ: strokeRatioQ,
        sourceColumnCount: sourceColumnCount,
      );

  /// Peak temporary buffer size in bytes for this contour field.
  int get bufferBytes => chamfer.length;

  /// Normalized distance from `(nx, ny)` to the nearest contour boundary in
  /// grid pixels (`chamfer / 3.0`). Returns 0 outside the ROI.
  double distanceAtNorm(double nx, double ny) {
    if (width <= 0 ||
        height <= 0 ||
        roiNorm.width <= 0 ||
        roiNorm.height <= 0) {
      return 0;
    }
    final gx = ((nx - roiNorm.left) / roiNorm.width * width).floor();
    final gy = ((ny - roiNorm.top) / roiNorm.height * height).floor();
    if (gx < 0 || gx >= width || gy < 0 || gy >= height) {
      return 0;
    }
    return chamfer[gy * width + gx] / 3.0;
  }

  /// Checks whether a normalized box centered at `(nx, ny)` with half-width
  /// `halfW` and half-height `halfH` stays completely inside the contour mask
  /// with at least [minDistGridPx] distance from the contour boundary.
  bool containsNormBox(
    double nx,
    double ny,
    double halfW,
    double halfH, {
    double minDistGridPx = 0.0,
  }) {
    if (nx - halfW < roiNorm.left ||
        nx + halfW > roiNorm.right ||
        ny - halfH < roiNorm.top ||
        ny + halfH > roiNorm.bottom) {
      return false;
    }
    const eps = 0.92;
    final dx = halfW * eps;
    final dy = halfH * eps;
    final centerMin = math.max(1.0, minDistGridPx);
    final edgeMin = minDistGridPx > 0 ? minDistGridPx : 0.01;
    return distanceAtNorm(nx, ny) >= centerMin &&
        distanceAtNorm(nx - dx, ny - dy) >= edgeMin &&
        distanceAtNorm(nx + dx, ny - dy) >= edgeMin &&
        distanceAtNorm(nx - dx, ny + dy) >= edgeMin &&
        distanceAtNorm(nx + dx, ny + dy) >= edgeMin &&
        distanceAtNorm(nx - dx, ny) >= edgeMin &&
        distanceAtNorm(nx + dx, ny) >= edgeMin &&
        distanceAtNorm(nx, ny - dy) >= edgeMin &&
        distanceAtNorm(nx, ny + dy) >= edgeMin;
  }

  /// Computes the longest interior vertical span `[topNorm, bottomNorm]` along
  /// normalized column `nx` with minimum erosion margin `marginPx` in grid units.
  ///
  /// When [halfWidthNorm] > 0, checks left/center/right (`nx - halfWidthNorm`,
  /// `nx`, `nx + halfWidthNorm`) matching `app.js:201` (`okPt`).
  (double, double)? verticalSpanAt(
    double nx, {
    double marginPx = 1.0,
    double halfWidthNorm = 0.0,
    double? seedYNorm,
  }) {
    if (width <= 0 || height <= 0 || roiNorm.width <= 0) {
      return null;
    }
    final gxCenter = ((nx - roiNorm.left) / roiNorm.width * width).floor();
    final gxLeft = halfWidthNorm > 0
        ? ((nx - halfWidthNorm - roiNorm.left) / roiNorm.width * width).floor()
        : gxCenter;
    final gxRight = halfWidthNorm > 0
        ? ((nx + halfWidthNorm - roiNorm.left) / roiNorm.width * width).floor()
        : gxCenter;
    if (gxLeft < 0 || gxRight >= width) {
      return null;
    }
    final threshold = (marginPx * 3.0).ceil();

    bool okRow(int y) {
      final row = y * width;
      return chamfer[row + gxCenter] >= threshold &&
          chamfer[row + gxLeft] >= threshold &&
          chamfer[row + gxRight] >= threshold;
    }

    if (seedYNorm != null) {
      final gySeed = ((seedYNorm - roiNorm.top) / roiNorm.height * height)
          .floor()
          .clamp(0, height - 1);
      if (okRow(gySeed)) {
        var t = gySeed;
        var b = gySeed;
        while (t > 0 && okRow(t - 1)) {
          t--;
        }
        while (b + 1 < height && okRow(b + 1)) {
          b++;
        }
        final top = roiNorm.top + (t / height) * roiNorm.height;
        final bottom = roiNorm.top + ((b + 1) / height) * roiNorm.height;
        return (top, bottom);
      }
    }

    var bestStart = -1;
    var bestLen = 0;
    var runStart = -1;
    for (var y = 0; y < height; y++) {
      if (okRow(y)) {
        runStart = runStart < 0 ? y : runStart;
      } else if (runStart >= 0) {
        final len = y - runStart;
        if (len > bestLen) {
          bestLen = len;
          bestStart = runStart;
        }
        runStart = -1;
      }
    }
    if (runStart >= 0) {
      final len = height - runStart;
      if (len > bestLen) {
        bestLen = len;
        bestStart = runStart;
      }
    }
    if (bestStart < 0 || bestLen <= 0) {
      return null;
    }
    final top = roiNorm.top + (bestStart / height) * roiNorm.height;
    final bottom =
        roiNorm.top + ((bestStart + bestLen) / height) * roiNorm.height;
    return (top, bottom);
  }

  /// Computes the longest interior horizontal span `[leftNorm, rightNorm]` along
  /// normalized row `ny` with minimum erosion margin `marginPx` in grid units.
  (double, double)? horizontalSpanAt(
    double ny, {
    double marginPx = 1.0,
    double? seedXNorm,
  }) {
    if (width <= 0 || height <= 0 || roiNorm.height <= 0) {
      return null;
    }
    final gy = ((ny - roiNorm.top) / roiNorm.height * height).floor().clamp(
      0,
      height - 1,
    );
    final threshold = (marginPx * 3.0).ceil();
    final rowOffset = gy * width;

    if (seedXNorm != null) {
      final gxSeed = ((seedXNorm - roiNorm.left) / roiNorm.width * width)
          .floor()
          .clamp(0, width - 1);
      if (chamfer[rowOffset + gxSeed] >= threshold) {
        var l = gxSeed;
        var r = gxSeed;
        while (l > 0 && chamfer[rowOffset + l - 1] >= threshold) {
          l--;
        }
        while (r + 1 < width && chamfer[rowOffset + r + 1] >= threshold) {
          r++;
        }
        final left = roiNorm.left + (l / width) * roiNorm.width;
        final right = roiNorm.left + ((r + 1) / width) * roiNorm.width;
        return (left, right);
      }
    }

    var bestStart = -1;
    var bestLen = 0;
    var runStart = -1;
    for (var x = 0; x < width; x++) {
      if (chamfer[rowOffset + x] >= threshold) {
        runStart = runStart < 0 ? x : runStart;
      } else if (runStart >= 0) {
        final len = x - runStart;
        if (len > bestLen) {
          bestLen = len;
          bestStart = runStart;
        }
        runStart = -1;
      }
    }
    if (runStart >= 0) {
      final len = width - runStart;
      if (len > bestLen) {
        bestLen = len;
        bestStart = runStart;
      }
    }
    if (bestStart < 0 || bestLen <= 0) {
      return null;
    }
    final left = roiNorm.left + (bestStart / width) * roiNorm.width;
    final right =
        roiNorm.left + ((bestStart + bestLen) / width) * roiNorm.width;
    return (left, right);
  }
}

/// Computes v0.7-aligned ink-only transparent erasure PNG patches (Gauss-Seidel
/// Laplacian diffusion on dilated text-ink pixels only) and decoupled bubble
/// contour chamfer distance fields.
class BubbleRoiAnalyzer {
  const BubbleRoiAnalyzer({
    this.expandRatio = 0.25,
    this.maxHalfResDim = 320,
    this.maxInpaintDim = defaultMaxInpaintDim,
    this.maxInpaintPixels = defaultMaxInpaintPixels,
    this.inpaintIterations = 56,
  });

  /// Maximum single-side pixel dimension for ink analysis & inpainting scratch
  /// buffers so giant images (e.g. 4096x4096) never spike memory or OOM.
  static const int defaultMaxInpaintDim = 768;

  /// Maximum total pixel count (`workW * workH`) for ink analysis & inpainting
  /// scratch buffers (512*512 -> 3 MiB across 3 Float32 channels).
  static const int defaultMaxInpaintPixels = 512 * 512;

  /// Expands ROI when building synthetic fallback contours.
  final double expandRatio;

  /// Caps contour grid dimension so per-bubble scratch memory stays well < 1 MB
  /// while keeping thin 1.5px outlines intact via extremal downsampling.
  final int maxHalfResDim;

  /// Caps single-side dimension of the text-region ink-analysis/inpaint grid.
  final int maxInpaintDim;

  /// Caps total pixel count (`workW * workH`) of the ink-analysis/inpaint grid.
  final int maxInpaintPixels;

  /// Gauss-Seidel/SOR Laplacian diffusion iterations on ink-mask pixels only.
  final int inpaintIterations;

  /// Computes normalized contour ROI by expanding [textBox] (and unioning with
  /// [bubbleBox] when present), clamped to `[0, 1]`.
  Rect computeRoiNorm(Rect textBox, Rect? bubbleBox) {
    final base = bubbleBox == null
        ? textBox
        : Rect.fromLTRB(
            math.min(textBox.left, bubbleBox.left),
            math.min(textBox.top, bubbleBox.top),
            math.max(textBox.right, bubbleBox.right),
            math.max(textBox.bottom, bubbleBox.bottom),
          );
    final padX = textBox.width * expandRatio;
    final padY = textBox.height * expandRatio;
    return Rect.fromLTRB(
      (base.left - padX).clamp(0.0, 1.0),
      (base.top - padY).clamp(0.0, 1.0),
      (base.right + padX).clamp(0.0, 1.0),
      (base.bottom + padY).clamp(0.0, 1.0),
    );
  }

  /// Builds a pure geometric ellipse contour when no source image pixels exist,
  /// optionally carrying persisted typography/color metrics from warm cache so
  /// cold and warm renders match identically.
  BubbleContourField buildSyntheticContour({
    required Rect textBox,
    Rect? bubbleBox,
    int imageWidth = 800,
    int imageHeight = 1200,
    Rect? safeBoundsClip,
    int? inkArgb,
    int? outlineArgb,
    double? outlineWidthNorm,
    int? backdropArgb,
    double? sourceEmNorm,
    double? sourceColPitchNorm,
    double? strokeRatioQ,
    int? sourceColumnCount,
    TextOrientation? orientation,
  }) {
    final roiNorm = computeRoiNorm(textBox, bubbleBox);
    final (gw, gh) = _contourGridDims(roiNorm, imageWidth, imageHeight);
    final mask = _buildEllipseMask(
      roiNorm: roiNorm,
      targetBox: bubbleBox ?? textBox,
      gw: gw,
      gh: gh,
    );
    if (safeBoundsClip != null) {
      _applySafeBoundsClip(mask, roiNorm, safeBoundsClip, gw, gh);
    }
    final chamfer = computeChamfer34(mask, gw, gh);
    return BubbleContourField(
      roiNorm: roiNorm,
      width: gw,
      height: gh,
      chamfer: chamfer,
      bgR: 255,
      bgG: 255,
      bgB: 255,
      inkArgb: inkArgb ?? 0xFF1A1A1A,
      outlineArgb: outlineArgb,
      outlineWidthNorm: outlineWidthNorm,
      backdropArgb: backdropArgb,
      detectedOrientation: orientation,
      sourceEmNorm: sourceEmNorm,
      sourceColPitchNorm: sourceColPitchNorm,
      strokeRatioQ: strokeRatioQ,
      sourceColumnCount: sourceColumnCount ?? 0,
      usedEllipseFallback: true,
      falsePositive: false,
      hasAnalyzedInk: false,
    );
  }

  /// Analyzes a decoded [sourceImage] within [textBox] and optionally produces
  /// an ink-only transparent RGBA PNG erasure patch strictly bounded to
  /// `textBox + pad` (never `bubbleBox + 25%`).
  ({BubbleContourField field, Uint8List? patchPngBytes, Rect? patchRect})
  analyzeAndPatch({
    required img.Image sourceImage,
    required Rect textBox,
    Rect? bubbleBox,
    required bool generatePatch,
    Rect? safeBoundsClip,
    bool isFreeText = false,
    TextOrientation? orientationHint,
    String? sourceText,
  }) {
    final imgW = sourceImage.width;
    final imgH = sourceImage.height;

    // 1. Tight patch window strictly around textBox (+3..5px pad, app.js:33-35).
    final basePad = (math.max(imgW, imgH) / 420.0).round().clamp(3, 5);
    final pad = isFreeText ? math.min(8, basePad + 2) : basePad;
    final rawX0 = (textBox.left * imgW).floor().clamp(0, imgW - 1);
    final rawY0 = (textBox.top * imgH).floor().clamp(0, imgH - 1);
    final rawX1 = (textBox.right * imgW).ceil().clamp(rawX0 + 1, imgW);
    final rawY1 = (textBox.bottom * imgH).ceil().clamp(rawY0 + 1, imgH);
    final px0 = (rawX0 - pad).clamp(0, imgW - 1);
    final py0 = (rawY0 - pad).clamp(0, imgH - 1);
    final px1 = (rawX1 + pad).clamp(px0 + 1, imgW);
    final py1 = (rawY1 + pad).clamp(py0 + 1, imgH);
    final padLeft = rawX0 - px0 >= 2;
    final padTop = rawY0 - py0 >= 2;
    final padRight = px1 - rawX1 >= 2;
    final padBottom = py1 - rawY1 >= 2;
    final bw = px1 - px0;
    final bh = py1 - py0;
    final patchRectNorm = Rect.fromLTRB(
      px0 / imgW,
      py0 / imgH,
      px1 / imgW,
      py1 / imgH,
    );

    // Enforce bounded working dimensions BEFORE allocating any luma, component,
    // or 3-channel float diffusion buffers so high-res pages (e.g. 4096x4096)
    // stay strictly within a few MiB and map back via original `patchRectNorm`.
    final (workW, workH) = computeInpaintWorkDims(
      bw,
      bh,
      maxDim: maxInpaintDim,
      maxPixels: maxInpaintPixels,
    );
    final workScaleY = bh / workH;

    // 2. Analyze textBox luminance, ink connected components, true RGB color,
    //    outer outline, projection orientation, column metrics, and stroke q.
    final analysis = _analyzeTextRegion(
      sourceImage: sourceImage,
      x0: px0,
      y0: py0,
      bw: bw,
      bh: bh,
      workW: workW,
      workH: workH,
      hasBubbleBox: bubbleBox != null,
      isFreeText: isFreeText,
      orientationHint: orientationHint,
      sourceText: sourceText,
      padLeft: padLeft,
      padTop: padTop,
      padRight: padRight,
      padBottom: padBottom,
    );

    // 3. Build dilated ink (+ detected outline) mask & SOR inpainted
    //    transparent PNG patch (app.js:81-97).
    final int dilateR;
    if (isFreeText) {
      // Keep free-text erasure tight so screentone / gradient artwork stays
      // crisp and never turns into a flat gray block.
      dilateR = analysis.outlineMask != null ? 1 : 2;
    } else {
      dilateR =
          (math.max(imgW, imgH) > 1200 &&
              workScaleY <= 1.25 &&
              math.min(workW, workH) >= 32)
          ? 3
          : 2;
    }
    final eraseSeed = analysis.outlineMask == null
        ? analysis.tm
        : _unionMasks(analysis.tm, analysis.outlineMask!);
    final textEraseMask = _dilateMask(eraseSeed, workW, workH, dilateR);

    // Subtract protected speech-bubble border walls (including short corner
    // arcs touching padded ROI edges) AFTER final dilation so thin black
    // borders stay 100% alpha == 0 and untouched. Out-of-bubble free text has
    // no speech-bubble wall (its outer artwork may be screentone stripes), so
    // skip wall subtraction when `isFreeText && bubbleBox == null`.
    if (analysis.borderWallMask != null && (bubbleBox != null || !isFreeText)) {
      final wallGuard = _dilateMaskUnclamped(
        analysis.borderWallMask!,
        workW,
        workH,
        1,
      );
      for (var k = 0; k < textEraseMask.length; k++) {
        if (wallGuard[k] != 0) {
          textEraseMask[k] = 0;
        }
      }
    }

    Uint8List? patchPngBytes;
    if (generatePatch && !analysis.falsePositive) {
      patchPngBytes = _inpaintInkOnlyPatchPng(
        rBuf: analysis.rBuf,
        gBuf: analysis.gBuf,
        bBuf: analysis.bBuf,
        bw: workW,
        bh: workH,
        mask: textEraseMask,
        fgCand: analysis.fgCand,
        bgR: analysis.bgR,
        bgG: analysis.bgG,
        bgB: analysis.bgB,
      );
    }

    // 4. Decoupled bubble contour mask & 3-4 chamfer distance field
    //    (app.js:101-139). Out-of-bubble free text has no speech-bubble wall,
    //    so use a clean ellipse contour over `textBox` (matching
    //    `buildSyntheticContour`) instead of flood-filling textured artwork.
    final contour = (isFreeText && bubbleBox == null)
        ? () {
            final roiNorm = computeRoiNorm(textBox, null);
            final (gw, gh) = _contourGridDims(roiNorm, imgW, imgH);
            final mask = _buildEllipseMask(
              roiNorm: roiNorm,
              targetBox: textBox,
              gw: gw,
              gh: gh,
            );
            if (safeBoundsClip != null) {
              _applySafeBoundsClip(mask, roiNorm, safeBoundsClip, gw, gh);
            }
            return (
              roiNorm: roiNorm,
              gw: gw,
              gh: gh,
              chamfer: computeChamfer34(mask, gw, gh),
              usedEllipseFallback: true,
            );
          }()
        : _buildDecoupledBubbleContour(
            sourceImage: sourceImage,
            imgW: imgW,
            imgH: imgH,
            px0: px0,
            py0: py0,
            bw: bw,
            bh: bh,
            workW: workW,
            workH: workH,
            textBox: textBox,
            bubbleBox: bubbleBox,
            analysis: analysis,
            textEraseMask: textEraseMask,
            safeBoundsClip: safeBoundsClip,
          );

    final scaledEmPx = analysis.emPx > 0 ? analysis.emPx * workScaleY : 0.0;
    final scaledColPitchPx = analysis.colPitchPx > 0
        ? analysis.colPitchPx * workScaleY
        : 0.0;
    final scaledOutlinePx = analysis.outlineWidthPx > 0
        ? analysis.outlineWidthPx * workScaleY
        : 0.0;

    final field = BubbleContourField(
      roiNorm: contour.roiNorm,
      width: contour.gw,
      height: contour.gh,
      chamfer: contour.chamfer,
      bgR: analysis.bgR,
      bgG: analysis.bgG,
      bgB: analysis.bgB,
      inkArgb: analysis.inkArgb,
      outlineArgb: analysis.outlineArgb,
      outlineWidthNorm: scaledOutlinePx > 0
          ? (scaledOutlinePx / imgH).clamp(0.0012, 0.008)
          : null,
      backdropArgb: analysis.backdropArgb,
      detectedOrientation: analysis.detectedOrientation,
      usedEllipseFallback: contour.usedEllipseFallback,
      falsePositive: analysis.falsePositive,
      hasAnalyzedInk: true,
      sourceEmNorm: scaledEmPx > 0 ? scaledEmPx / imgH : null,
      sourceColPitchNorm: scaledColPitchPx > 0 ? scaledColPitchPx / imgH : null,
      strokeRatioQ: analysis.strokeRatioQ > 0 ? analysis.strokeRatioQ : null,
      sourceColumnCount: analysis.columnCount,
    );

    return (
      field: field,
      patchPngBytes: patchPngBytes,
      patchRect: patchPngBytes != null ? patchRectNorm : null,
    );
  }

  /// Shared ink-projection orientation detector usable directly from raw RGBA
  /// image bytes during detection/OCR as well as during layout analysis.
  static TextOrientation detectTextOrientationFromRgba({
    required Uint8List rgba,
    required int imgWidth,
    required int imgHeight,
    required Rect textBox,
    String? sourceText,
  }) {
    if (imgWidth <= 0 ||
        imgHeight <= 0 ||
        rgba.length < imgWidth * imgHeight * 4) {
      return textBox.height >= textBox.width
          ? TextOrientation.vertical
          : TextOrientation.horizontal;
    }
    final x0 = (textBox.left * imgWidth).floor().clamp(0, imgWidth - 1);
    final y0 = (textBox.top * imgHeight).floor().clamp(0, imgHeight - 1);
    final x1 = (textBox.right * imgWidth).ceil().clamp(x0 + 1, imgWidth);
    final y1 = (textBox.bottom * imgHeight).ceil().clamp(y0 + 1, imgHeight);
    final bw = x1 - x0;
    final bh = y1 - y0;
    if (bh >= bw * 1.45) {
      return TextOrientation.vertical;
    }
    if (bw >= bh * 1.55) {
      return TextOrientation.horizontal;
    }

    final (workW, workH) = computeInpaintWorkDims(
      bw,
      bh,
      maxDim: 160,
      maxPixels: 160 * 160,
    );
    final n = workW * workH;
    final luma = Float32List(n);
    for (var y = 0; y < workH; y++) {
      final sy = y0 + (y * bh) ~/ workH;
      final rowOff = y * workW;
      for (var x = 0; x < workW; x++) {
        final sx = x0 + (x * bw) ~/ workW;
        final idx = (sy * imgWidth + sx) * 4;
        luma[rowOff + x] =
            0.299 * rgba[idx] + 0.587 * rgba[idx + 1] + 0.114 * rgba[idx + 2];
      }
    }
    final sorted = Float32List.fromList(luma)..sort();
    final p02 = sorted[((n - 1) * 0.02).floor()];
    final p15 = sorted[((n - 1) * 0.15).floor()];
    final p50 = sorted[((n - 1) * 0.50).floor()];
    final p85 = sorted[((n - 1) * 0.85).floor()];
    final p98 = sorted[((n - 1) * 0.98).floor()];
    final isDark = p50 < 105.0 && (p98 - p15) >= 35.0;
    final bgLum = isDark ? p15 : p85;
    final inkLum = isDark ? p98 : p02;
    final rng = math.max(1.0, (bgLum - inkLum).abs());
    final thresh = isDark
        ? bgLum + math.max(16.0, 0.24 * rng)
        : bgLum - math.max(16.0, 0.24 * rng);

    final fg = Uint8List(n);
    for (var k = 0; k < n; k++) {
      fg[k] = isDark ? (luma[k] > thresh ? 1 : 0) : (luma[k] < thresh ? 1 : 0);
    }
    final tm = _extractNonBorderInkMask(fg, workW, workH).tm;
    return detectTextOrientationFromMask(
      tm: tm,
      bw: workW,
      bh: workH,
      sourceText: sourceText,
    );
  }

  /// Determines [TextOrientation] from a filtered foreground ink mask [tm]
  /// (`bw x bh`) by comparing X-axis (vertical column gutters) vs Y-axis
  /// (horizontal line gutters) ink projections, band elongation, and gutter
  /// widths so aligned vertical characters never get misclassified as
  /// horizontal rows.
  static TextOrientation detectTextOrientationFromMask({
    required Uint8List tm,
    required int bw,
    required int bh,
    String? sourceText,
  }) {
    if (bw <= 0 || bh <= 0) {
      return TextOrientation.vertical;
    }
    if (bh >= bw * 1.45) {
      return TextOrientation.vertical;
    }
    if (bw >= bh * 1.55) {
      return TextOrientation.horizontal;
    }

    final projX = Int32List(bw);
    final projY = Int32List(bh);
    var totalInk = 0;
    for (var y = 0; y < bh; y++) {
      final row = y * bw;
      var rowSum = 0;
      for (var x = 0; x < bw; x++) {
        final v = tm[row + x];
        if (v != 0) {
          projX[x]++;
          rowSum++;
        }
      }
      projY[y] = rowSum;
      totalInk += rowSum;
    }

    if (totalInk < 8) {
      return bw > bh * 1.25
          ? TextOrientation.horizontal
          : TextOrientation.vertical;
    }

    final xStats = _analyzeProjectionAxis(projX, crossLen: bh);
    final yStats = _analyzeProjectionAxis(projY, crossLen: bw);

    // Single-track vs multi-track disambiguation:
    // If one axis has 1 merged track and the other has >= 2 segments, check
    // the segment elongation (`orthogonalSpan / medianSegW`):
    // - Elongated strips (`>= 1.9`) mean true multi-column vertical or
    //   multi-line horizontal tracks (e.g. tight 3-column vertical text where
    //   vertical glyphs merge along Y so `yMainSegs == 1`, `xMainSegs == 3`).
    // - Roughly square chunks (`< 1.9`) mean individual glyphs along a single
    //   column or single line!
    if (xStats.mainSegs == 1 && yStats.mainSegs >= 2) {
      return xStats.activeSpan >= yStats.medianSegW * 1.9
          ? TextOrientation.horizontal
          : TextOrientation.vertical;
    }
    if (yStats.mainSegs == 1 && xStats.mainSegs >= 2) {
      return yStats.activeSpan >= xStats.medianSegW * 1.9
          ? TextOrientation.vertical
          : TextOrientation.horizontal;
    }

    // Pure gutter exclusivity: if one axis has clear inter-track gutters and
    // the orthogonal axis has none, that axis directly separates the tracks.
    if (xStats.cleanGutters >= 1 && yStats.cleanGutters == 0) {
      return TextOrientation.vertical;
    }
    if (yStats.cleanGutters >= 1 && xStats.cleanGutters == 0) {
      // Guard against tall/portrait single-or-tight-column vertical boxes
      // whose glyphs happen to align horizontally while touching slightly
      // across columns.
      if (yStats.activeSpan > xStats.activeSpan * 1.20 &&
          yStats.maxGutterW < xStats.medianSegW * 0.35) {
        return TextOrientation.vertical;
      }
      return TextOrientation.horizontal;
    }

    // Both axes exhibit gutters (e.g. grid-aligned multi-column vertical text
    // or multi-line horizontal text). Compare band elongation (`orthogonalSpan /
    // trackThickness`) and widest gutter width rather than raw gutter count!
    if (xStats.cleanGutters >= 1 && yStats.cleanGutters >= 1) {
      final vertBandElong =
          yStats.activeSpan / math.max(1.0, xStats.medianSegW);
      final horizBandElong =
          xStats.activeSpan / math.max(1.0, yStats.medianSegW);
      final gutterRatio = (xStats.maxGutterW + 1.0) / (yStats.maxGutterW + 1.0);
      final vertMetric =
          vertBandElong * (0.75 + 0.25 * gutterRatio.clamp(0.4, 2.5));
      final horizMetric =
          horizBandElong * (0.75 + 0.25 * (1.0 / gutterRatio).clamp(0.4, 2.5));
      if (horizMetric > vertMetric * 1.30) {
        return TextOrientation.horizontal;
      }
      if (vertMetric > horizMetric * 0.90) {
        return TextOrientation.vertical;
      }
    }

    final latinOnly =
        sourceText != null &&
        sourceText.trim().isNotEmpty &&
        !RegExp(r'[\u3040-\u30FF\u4E00-\u9FFF]').hasMatch(sourceText) &&
        RegExp(r'[A-Za-z]').hasMatch(sourceText);
    if (latinOnly) {
      return bh >= bw * 1.45
          ? TextOrientation.vertical
          : TextOrientation.horizontal;
    }
    if (xStats.activeSpan > 0 && yStats.activeSpan > 0) {
      if (xStats.activeSpan > yStats.activeSpan * 1.35 &&
          yStats.cleanGutters >= xStats.cleanGutters) {
        return TextOrientation.horizontal;
      }
    }
    return bw > bh * 1.28
        ? TextOrientation.horizontal
        : TextOrientation.vertical;
  }

  /// Preserves real sampled hue while guaranteeing readable contrast against
  /// [refR]/[refG]/[refB] (outline color when present, otherwise background).
  static int adjustInkForReadability({
    required int fgR,
    required int fgG,
    required int fgB,
    required int refR,
    required int refG,
    required int refB,
  }) {
    final cRatio = _contrastRatio(fgR, fgG, fgB, refR, refG, refB);
    final refLum = 0.299 * refR + 0.587 * refG + 0.114 * refB;
    if (cRatio >= 3.0) {
      return 0xFF000000 |
          (fgR.clamp(0, 255) << 16) |
          (fgG.clamp(0, 255) << 8) |
          fgB.clamp(0, 255);
    }

    // Preserve hue & saturation via HSL lightness adjustment instead of
    // snapping to neutral black/white.
    final (h, s, l) = _rgbToHsl(fgR, fgG, fgB);
    final darken = refLum >= 128.0;
    var curL = l;
    for (var step = 0; step < 24; step++) {
      curL = darken ? math.max(0.06, curL - 0.04) : math.min(0.95, curL + 0.04);
      final (nr, ng, nb) = _hslToRgb(h, s, curL);
      if (_contrastRatio(nr, ng, nb, refR, refG, refB) >= 3.0) {
        return 0xFF000000 | (nr << 16) | (ng << 8) | nb;
      }
      if ((darken && curL <= 0.06) || (!darken && curL >= 0.95)) {
        return 0xFF000000 | (nr << 16) | (ng << 8) | nb;
      }
    }
    final (nr, ng, nb) = _hslToRgb(h, s, curL);
    return 0xFF000000 | (nr << 16) | (ng << 8) | nb;
  }

  static ({
    int cleanGutters,
    int mainSegs,
    int activeSpan,
    double medianSegW,
    int maxGutterW,
    double score,
  })
  _analyzeProjectionAxis(Int32List proj, {required int crossLen}) {
    final len = proj.length;
    var start = 0;
    while (start < len && proj[start] == 0) {
      start++;
    }
    var end = len - 1;
    while (end > start && proj[end] == 0) {
      end--;
    }
    final activeSpan = end - start + 1;
    if (activeSpan < 4) {
      return (
        cleanGutters: 0,
        mainSegs: 0,
        activeSpan: activeSpan,
        medianSegW: 1.0,
        maxGutterW: 0,
        score: 0,
      );
    }

    var maxVal = 1;
    var sum = 0.0;
    for (var i = start; i <= end; i++) {
      if (proj[i] > maxVal) {
        maxVal = proj[i];
      }
      sum += proj[i];
    }
    final mean = sum / activeSpan;
    var varSum = 0.0;
    for (var i = start; i <= end; i++) {
      final d = proj[i] - mean;
      varSum += d * d;
    }
    final cv = mean > 0 ? math.sqrt(varSum / activeSpan) / mean : 0.0;

    final valleyThresh = math.max(
      1,
      math.min((maxVal * 0.06).floor(), (crossLen * 0.035).floor()),
    );
    final minGutterW = math.max(2, (activeSpan * 0.025).floor());

    var cleanGutters = 0;
    var zeroGutters = 0;
    var maxGutterW = 0;
    var valleyPixels = 0;
    final segs = <(int, int)>[];

    var i = start;
    while (i <= end) {
      if (proj[i] <= valleyThresh) {
        var e = i;
        var allZero = true;
        while (e <= end && proj[e] <= valleyThresh) {
          if (proj[e] > 0) {
            allZero = false;
          }
          e++;
        }
        final gw = e - i;
        valleyPixels += gw;
        if (i > start && e <= end && gw >= minGutterW) {
          cleanGutters++;
          if (gw > maxGutterW) {
            maxGutterW = gw;
          }
          if (allZero) {
            zeroGutters++;
          }
        }
        i = e;
      } else {
        var e = i;
        while (e <= end && proj[e] > valleyThresh) {
          e++;
        }
        segs.add((i, e - 1));
        i = e;
      }
    }

    var maxSegW = 1;
    for (final s in segs) {
      final w = s.$2 - s.$1 + 1;
      if (w > maxSegW) {
        maxSegW = w;
      }
    }
    final mainList = <double>[
      for (final s in segs)
        if (s.$2 - s.$1 + 1 >= math.max(2, (maxSegW * 0.35).floor()))
          (s.$2 - s.$1 + 1).toDouble(),
    ];
    final mainSegs = mainList.length;
    final medianSegW = mainList.isEmpty
        ? maxSegW.toDouble()
        : _median(mainList);
    final valleyRatio = valleyPixels / activeSpan;

    final score =
        zeroGutters * 3.2 +
        (cleanGutters - zeroGutters) * 1.8 +
        (mainSegs >= 2 ? 1.6 : 0.0) +
        valleyRatio * 4.0 +
        cv.clamp(0.0, 2.0) * 1.2;

    return (
      cleanGutters: cleanGutters,
      mainSegs: mainSegs,
      activeSpan: activeSpan,
      medianSegW: medianSegW,
      maxGutterW: maxGutterW,
      score: score,
    );
  }

  static ({
    Uint8List tm,
    Uint8List? borderWallMask,
    List<_ComponentStats> keptComps,
  })
  _extractNonBorderInkMask(
    Uint8List fgCand,
    int workW,
    int workH, {
    bool protectAllPaddedTouches = false,
    bool padLeft = false,
    bool padTop = false,
    bool padRight = false,
    bool padBottom = false,
  }) {
    final n = workW * workH;
    final lab = Int32List(n)..fillRange(0, n, -1);
    final stack = Int32List(n);
    final comps = <_ComponentStats>[];

    for (var k = 0; k < n; k++) {
      if (fgCand[k] == 0 || lab[k] >= 0) {
        continue;
      }
      final id = comps.length;
      var minX = workW;
      var maxX = 0;
      var minY = workH;
      var maxY = 0;
      var cnt = 0;
      var sp = 0;
      lab[k] = id;
      stack[sp++] = k;

      while (sp > 0) {
        final q = stack[--sp];
        final qx = q % workW;
        final qy = q ~/ workW;
        cnt++;
        if (qx < minX) {
          minX = qx;
        }
        if (qx > maxX) {
          maxX = qx;
        }
        if (qy < minY) {
          minY = qy;
        }
        if (qy > maxY) {
          maxY = qy;
        }

        final yStart = qy > 0 ? qy - 1 : 0;
        final yEnd = qy + 1 < workH ? qy + 1 : workH - 1;
        final xStart = qx > 0 ? qx - 1 : 0;
        final xEnd = qx + 1 < workW ? qx + 1 : workW - 1;
        for (var ny = yStart; ny <= yEnd; ny++) {
          final nRow = ny * workW;
          for (var nx = xStart; nx <= xEnd; nx++) {
            final m = nRow + nx;
            if (fgCand[m] != 0 && lab[m] < 0) {
              lab[m] = id;
              stack[sp++] = m;
            }
          }
        }
      }
      comps.add(
        _ComponentStats(
          minX: minX,
          maxX: maxX,
          minY: minY,
          maxY: maxY,
          count: cnt,
        ),
      );
    }

    final thinLineW = math.max(5, (workW * 0.06).round());
    final thinLineH = math.max(5, (workH * 0.06).round());
    final keep = List<bool>.filled(comps.length, false);
    final isWall = List<bool>.filled(comps.length, false);
    final keptComps = <_ComponentStats>[];
    var keptPixels = 0;
    var wallPixels = 0;
    for (var i = 0; i < comps.length; i++) {
      final c = comps[i];
      final cw = c.maxX - c.minX + 1;
      final ch = c.maxY - c.minY + 1;
      final touchLeft = c.minX == 0;
      final touchTop = c.minY == 0;
      final touchRight = c.maxX == workW - 1;
      final touchBottom = c.maxY == workH - 1;
      final touch = touchLeft || touchTop || touchRight || touchBottom;
      final touchPaddedEdge =
          (touchLeft && padLeft) ||
          (touchTop && padTop) ||
          (touchRight && padRight) ||
          (touchBottom && padBottom);
      final isBorderBlock = touch && (cw > 0.35 * workW || ch > 0.35 * workH);
      final isWideSpan = cw > 0.70 * workW && (touch || ch < thinLineH);
      final isTallThinLine = ch > 0.70 * workH && cw < thinLineW;
      // Inside a padded bubble ROI, speech-bubble borders (including short
      // curved arcs grazing a corner like p024 (794,80) / (785,250)) touch
      // the outer padded edge whereas interior glyphs stay inset.
      final isPaddedBorderArc = protectAllPaddedTouches && touchPaddedEdge;
      final ok =
          !isBorderBlock &&
          !isWideSpan &&
          !isTallThinLine &&
          !isPaddedBorderArc;
      keep[i] = ok;
      if (ok) {
        keptPixels += c.count;
        keptComps.add(c);
      } else if (touch || isBorderBlock || isWideSpan || isTallThinLine) {
        isWall[i] = true;
        wallPixels += c.count;
      }
    }

    final tm = Uint8List(n);
    Uint8List? borderWallMask;
    if (wallPixels > 0) {
      borderWallMask = Uint8List(n);
      for (var k = 0; k < n; k++) {
        final id = lab[k];
        if (id >= 0 && isWall[id]) {
          borderWallMask[k] = 1;
        }
      }
    }
    if (keptPixels > 0) {
      for (var k = 0; k < n; k++) {
        final id = lab[k];
        if (id >= 0 && keep[id]) {
          tm[k] = 1;
        }
      }
    } else if (comps.isNotEmpty) {
      for (var k = 0; k < n; k++) {
        final id = lab[k];
        if (id < 0) {
          continue;
        }
        final c = comps[id];
        final cw = c.maxX - c.minX + 1;
        final ch = c.maxY - c.minY + 1;
        final isThinBorder =
            (cw > 0.80 * workW && ch < thinLineH) ||
            (ch > 0.80 * workH && cw < thinLineW);
        if (!isThinBorder) {
          final x = k % workW;
          final y = k ~/ workW;
          if (x >= 2 && x < workW - 2 && y >= 2 && y < workH - 2) {
            tm[k] = 1;
          }
        }
      }
    }
    return (tm: tm, borderWallMask: borderWallMask, keptComps: keptComps);
  }

  static Uint8List _unionMasks(Uint8List a, Uint8List b) {
    final out = Uint8List(a.length);
    for (var i = 0; i < a.length; i++) {
      out[i] = (a[i] != 0 || b[i] != 0) ? 1 : 0;
    }
    return out;
  }

  static double _dist3(int r1, int g1, int b1, int r2, int g2, int b2) {
    final dr = r1 - r2;
    final dg = g1 - g2;
    final db = b1 - b2;
    return math.sqrt(dr * dr + dg * dg + db * db);
  }

  static double _relativeLuminance(int r, int g, int b) {
    double lin(int v) {
      final s = v / 255.0;
      return s <= 0.03928
          ? s / 12.92
          : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
  }

  static double _contrastRatio(int r1, int g1, int b1, int r2, int g2, int b2) {
    final l1 = _relativeLuminance(r1, g1, b1);
    final l2 = _relativeLuminance(r2, g2, b2);
    final hi = math.max(l1, l2);
    final lo = math.min(l1, l2);
    return (hi + 0.05) / (lo + 0.05);
  }

  static (int, int, int) _medianColorRgb(
    List<int> rList,
    List<int> gList,
    List<int> bList,
  ) {
    int channelMedian(List<int> vals) {
      if (vals.isEmpty) {
        return 0;
      }
      final hist = Uint32List(256);
      for (final v in vals) {
        hist[v.clamp(0, 255)]++;
      }
      final half = vals.length ~/ 2;
      var acc = 0;
      for (var i = 0; i < 256; i++) {
        acc += hist[i];
        if (acc > half) {
          return i;
        }
      }
      return 255;
    }

    return (channelMedian(rList), channelMedian(gList), channelMedian(bList));
  }

  static (double, double, double) _rgbToHsl(int r, int g, int b) {
    final rf = r / 255.0;
    final gf = g / 255.0;
    final bf = b / 255.0;
    final maxC = math.max(rf, math.max(gf, bf));
    final minC = math.min(rf, math.min(gf, bf));
    final d = maxC - minC;
    final l = (maxC + minC) * 0.5;
    if (d == 0) {
      return (0.0, 0.0, l);
    }
    final s = l > 0.5 ? d / (2.0 - maxC - minC) : d / (maxC + minC);
    double h;
    if (maxC == rf) {
      h = ((gf - bf) / d + (gf < bf ? 6.0 : 0.0)) / 6.0;
    } else if (maxC == gf) {
      h = ((bf - rf) / d + 2.0) / 6.0;
    } else {
      h = ((rf - gf) / d + 4.0) / 6.0;
    }
    return (h, s, l);
  }

  static (int, int, int) _hslToRgb(double h, double s, double l) {
    if (s == 0) {
      final v = (l * 255.0).round().clamp(0, 255);
      return (v, v, v);
    }
    double hue2rgb(double p, double q, double t) {
      var tt = t;
      if (tt < 0) {
        tt += 1;
      }
      if (tt > 1) {
        tt -= 1;
      }
      if (tt < 1 / 6) {
        return p + (q - p) * 6 * tt;
      }
      if (tt < 1 / 2) {
        return q;
      }
      if (tt < 2 / 3) {
        return p + (q - p) * (2 / 3 - tt) * 6;
      }
      return p;
    }

    final q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    final p = 2 * l - q;
    final r = (hue2rgb(p, q, h + 1 / 3) * 255.0).round().clamp(0, 255);
    final g = (hue2rgb(p, q, h) * 255.0).round().clamp(0, 255);
    final b = (hue2rgb(p, q, h - 1 / 3) * 255.0).round().clamp(0, 255);
    return (r, g, b);
  }

  /// Computes bounded working grid dimensions `(workW, workH)` honoring both
  /// [maxDim] per side and [maxPixels] total pixel count while preserving aspect
  /// ratio.
  static (int, int) computeInpaintWorkDims(
    int bw,
    int bh, {
    int maxDim = defaultMaxInpaintDim,
    int maxPixels = defaultMaxInpaintPixels,
  }) {
    var w = math.max(1, bw);
    var h = math.max(1, bh);
    final maxSide = math.max(w, h);
    if (maxSide > maxDim) {
      final scale = maxDim / maxSide;
      w = math.max(1, (w * scale).round());
      h = math.max(1, (h * scale).round());
    }
    final pixels = w * h;
    if (pixels > maxPixels) {
      final scale = math.sqrt(maxPixels / pixels);
      w = math.max(1, (w * scale).floor());
      h = math.max(1, (h * scale).floor());
    }
    return (w, h);
  }

  /// Pure 1-byte `Uint8List` 3-4 chamfer distance transform (0 outside, >0 inside).
  static Uint8List computeChamfer34(Uint8List binaryMask, int w, int h) {
    final dist = Uint8List(w * h);
    for (var i = 0; i < dist.length; i++) {
      dist[i] = binaryMask[i] != 0 ? 255 : 0;
    }

    for (var x = 0; x < w; x++) {
      if (dist[x] > 3) {
        dist[x] = 3;
      }
      final bottomIdx = (h - 1) * w + x;
      if (dist[bottomIdx] > 3) {
        dist[bottomIdx] = 3;
      }
    }
    for (var y = 0; y < h; y++) {
      final leftIdx = y * w;
      if (dist[leftIdx] > 3) {
        dist[leftIdx] = 3;
      }
      final rightIdx = y * w + (w - 1);
      if (dist[rightIdx] > 3) {
        dist[rightIdx] = 3;
      }
    }

    // Forward pass.
    for (var y = 1; y < h - 1; y++) {
      final row = y * w;
      final prev = (y - 1) * w;
      for (var x = 1; x < w - 1; x++) {
        var d = dist[row + x];
        if (d == 0) {
          continue;
        }
        final dTop = dist[prev + x] + 3;
        final dLeft = dist[row + x - 1] + 3;
        final dTopLeft = dist[prev + x - 1] + 4;
        final dTopRight = dist[prev + x + 1] + 4;
        if (dTop < d) {
          d = dTop;
        }
        if (dLeft < d) {
          d = dLeft;
        }
        if (dTopLeft < d) {
          d = dTopLeft;
        }
        if (dTopRight < d) {
          d = dTopRight;
        }
        dist[row + x] = d > 255 ? 255 : d;
      }
    }

    // Backward pass.
    for (var y = h - 2; y >= 1; y--) {
      final row = y * w;
      final next = (y + 1) * w;
      for (var x = w - 2; x >= 1; x--) {
        var d = dist[row + x];
        if (d == 0) {
          continue;
        }
        final dBottom = dist[next + x] + 3;
        final dRight = dist[row + x + 1] + 3;
        final dBottomRight = dist[next + x + 1] + 4;
        final dBottomLeft = dist[next + x - 1] + 4;
        if (dBottom < d) {
          d = dBottom;
        }
        if (dRight < d) {
          d = dRight;
        }
        if (dBottomRight < d) {
          d = dBottomRight;
        }
        if (dBottomLeft < d) {
          d = dBottomLeft;
        }
        dist[row + x] = d > 255 ? 255 : d;
      }
    }

    return dist;
  }

  _TextRegionAnalysis _analyzeTextRegion({
    required img.Image sourceImage,
    required int x0,
    required int y0,
    required int bw,
    required int bh,
    required int workW,
    required int workH,
    required bool hasBubbleBox,
    required bool isFreeText,
    TextOrientation? orientationHint,
    String? sourceText,
    bool padLeft = false,
    bool padTop = false,
    bool padRight = false,
    bool padBottom = false,
  }) {
    final n = workW * workH;
    final luma = Float32List(n);
    final rBuf = Uint8List(n);
    final gBuf = Uint8List(n);
    final bBuf = Uint8List(n);
    var chromaSum = 0;

    final downscaled = workW != bw || workH != bh;
    for (var y = 0; y < workH; y++) {
      final rowOff = y * workW;
      if (!downscaled) {
        final sy = y0 + y;
        for (var x = 0; x < workW; x++) {
          final p = sourceImage.getPixel(x0 + x, sy);
          final r = p.r.toInt().clamp(0, 255);
          final g = p.g.toInt().clamp(0, 255);
          final b = p.b.toInt().clamp(0, 255);
          final k = rowOff + x;
          rBuf[k] = r;
          gBuf[k] = g;
          bBuf[k] = b;
          luma[k] = 0.299 * r + 0.587 * g + 0.114 * b;
          final maxC = math.max(r, math.max(g, b));
          final minC = math.min(r, math.min(g, b));
          chromaSum += maxC - minC;
        }
      } else {
        final sy0 = y0 + (y * bh) ~/ workH;
        final sy1 = math.max(sy0 + 1, y0 + ((y + 1) * bh) ~/ workH);
        for (var x = 0; x < workW; x++) {
          final sx0 = x0 + (x * bw) ~/ workW;
          final sx1 = math.max(sx0 + 1, x0 + ((x + 1) * bw) ~/ workW);
          var sumR = 0;
          var sumG = 0;
          var sumB = 0;
          var cnt = 0;
          for (var sy = sy0; sy < sy1; sy++) {
            for (var sx = sx0; sx < sx1; sx++) {
              final p = sourceImage.getPixel(sx, sy);
              sumR += p.r.toInt().clamp(0, 255);
              sumG += p.g.toInt().clamp(0, 255);
              sumB += p.b.toInt().clamp(0, 255);
              cnt++;
            }
          }
          final r = sumR ~/ cnt;
          final g = sumG ~/ cnt;
          final b = sumB ~/ cnt;
          final k = rowOff + x;
          rBuf[k] = r;
          gBuf[k] = g;
          bBuf[k] = b;
          luma[k] = 0.299 * r + 0.587 * g + 0.114 * b;
          final maxC = math.max(r, math.max(g, b));
          final minC = math.min(r, math.min(g, b));
          chromaSum += maxC - minC;
        }
      }
    }

    // Sample outer perimeter ring just outside the text box to anchor true
    // background color even when free text sits behind a thick white halo.
    final ringR = <int>[];
    final ringG = <int>[];
    final ringB = <int>[];
    final imgW = sourceImage.width;
    final imgH = sourceImage.height;
    final ringPad = math.max(3, (math.min(bw, bh) * 0.08).round().clamp(3, 10));
    final rx0 = math.max(0, x0 - ringPad);
    final ry0 = math.max(0, y0 - ringPad);
    final rx1 = math.min(imgW, x0 + bw + ringPad);
    final ry1 = math.min(imgH, y0 + bh + ringPad);
    final ringStep = math.max(1, (rx1 - rx0 + ry1 - ry0) ~/ 120);
    for (var y = ry0; y < ry1; y += ringStep) {
      for (var x = rx0; x < rx1; x += ringStep) {
        if (x >= x0 && x < x0 + bw && y >= y0 && y < y0 + bh) {
          continue;
        }
        final p = sourceImage.getPixel(x, y);
        ringR.add(p.r.toInt().clamp(0, 255));
        ringG.add(p.g.toInt().clamp(0, 255));
        ringB.add(p.b.toInt().clamp(0, 255));
      }
    }
    final hasOuterRing = ringR.length >= 8;
    final (outerBgR, outerBgG, outerBgB) = hasOuterRing
        ? _medianColorRgb(ringR, ringG, ringB)
        : (255, 255, 255);
    final outerBgLum = 0.299 * outerBgR + 0.587 * outerBgG + 0.114 * outerBgB;

    final sorted = Float32List.fromList(luma)..sort();
    final p005 = sorted[((n - 1) * 0.005).floor()];
    final p02 = sorted[((n - 1) * 0.02).floor()];
    final p15 = sorted[((n - 1) * 0.15).floor()];
    final p50 = sorted[((n - 1) * 0.50).floor()];
    final p85 = sorted[((n - 1) * 0.85).floor()];
    final p98 = sorted[((n - 1) * 0.98).floor()];
    final p995 = sorted[((n - 1) * 0.995).floor()];

    // Determine polarity: normal light/white bubble vs dark/colored banner
    // with bright/white lettering (including mid-dark teal/blue banners).
    final isDarkBubble =
        (p50 < 105.0 && (p995 - p15) >= 35.0) ||
        (p50 < 132.0 &&
            (p995 - p50) >= 60.0 &&
            (p995 - p50) > (p50 - p005) * 1.30);
    final bgLum = isDarkBubble ? p15 : p85;
    final inkLum = isDarkBubble ? math.max(p98, p995) : math.min(p02, p005);
    final rng = math.max(1.0, (bgLum - inkLum).abs());

    // Dominant background RGB & uniformity check.
    final bgRList = <int>[];
    final bgGList = <int>[];
    final bgBList = <int>[];
    var midCount = 0;
    for (var k = 0; k < n; k++) {
      final dBg = (luma[k] - bgLum).abs();
      final dInk = (luma[k] - inkLum).abs();
      if (dBg <= 0.14 * rng) {
        bgRList.add(rBuf[k]);
        bgGList.add(gBuf[k]);
        bgBList.add(bBuf[k]);
      } else if (dInk > 0.25 * rng && dBg > 0.25 * rng) {
        midCount++;
      }
    }
    final (innerBgR, innerBgG, innerBgB) = bgRList.isNotEmpty
        ? _medianColorRgb(bgRList, bgGList, bgBList)
        : (
            isDarkBubble ? 20 : 255,
            isDarkBubble ? 20 : 255,
            isDarkBubble ? 20 : 255,
          );
    final useOuterRing = isFreeText && hasOuterRing && !isDarkBubble;
    final bgR = useOuterRing ? outerBgR : innerBgR;
    final bgG = useOuterRing ? outerBgG : innerBgG;
    final bgB = useOuterRing ? outerBgB : innerBgB;
    final bgRatio = bgRList.length / math.max(1, n);
    final midRatio = midCount / math.max(1, n);
    final meanChroma = chromaSum / math.max(1, n);

    // Do NOT discard `isFreeText` on colorful/textured comic art; only filter
    // genuine low-contrast non-text photographic patches for non-free boxes.
    final falsePositive =
        !hasBubbleBox &&
        !isFreeText &&
        meanChroma > 55.0 &&
        bgRatio < 0.25 &&
        midRatio > 0.35;

    // Soft ink threshold captures anti-aliased edges and small furigana/dots
    // (app.js:44: `soft = bg - 0.18 * rng`).
    final softThresh = isDarkBubble
        ? bgLum + math.max(16.0, 0.18 * rng)
        : bgLum - math.max(16.0, 0.18 * rng);

    final fgCand = Uint8List(n);
    for (var k = 0; k < n; k++) {
      fgCand[k] = isDarkBubble
          ? (luma[k] > softThresh ? 1 : 0)
          : (luma[k] < softThresh ? 1 : 0);
    }

    // 8-connected components filtering (app.js:47-54).
    final extracted = _extractNonBorderInkMask(
      fgCand,
      workW,
      workH,
      protectAllPaddedTouches: hasBubbleBox || !isFreeText,
      padLeft: padLeft,
      padTop: padTop,
      padRight: padRight,
      padBottom: padBottom,
    );
    final tm = extracted.tm;
    final borderWallMask = extracted.borderWallMask;
    final keptComps = extracted.keptComps;

    // Color-distance foreground sampling (measure.js:51-54): compute 3D RGB
    // distance from reference background inside `tm`, take median RGB of the
    // farthest core pixels (>= 0.80 * maxD / top 20%) so anti-aliased edges
    // never wash out colored inks (teal, pink, red, brown, blue).
    final tmIndices = <int>[];
    final tmDists = <double>[];
    for (var k = 0; k < n; k++) {
      if (tm[k] != 0) {
        tmIndices.add(k);
        tmDists.add(_dist3(rBuf[k], gBuf[k], bBuf[k], bgR, bgG, bgB));
      }
    }

    int fgR = isDarkBubble ? 245 : 26;
    int fgG = isDarkBubble ? 245 : 26;
    int fgB = isDarkBubble ? 245 : 26;
    var maxD = 0.0;
    final coreInk = Uint8List(n);
    var coreCount = 0;

    if (tmIndices.length >= 4) {
      final sortedD = List<double>.of(tmDists)..sort();
      maxD = sortedD[((sortedD.length - 1) * 0.985).floor()];
      final top20Thresh = sortedD[((sortedD.length - 1) * 0.80).floor()];
      final coreThresh = math.min(maxD * 0.80, top20Thresh);

      final fgRList = <int>[];
      final fgGList = <int>[];
      final fgBList = <int>[];
      for (var i = 0; i < tmIndices.length; i++) {
        if (tmDists[i] >= coreThresh) {
          final k = tmIndices[i];
          fgRList.add(rBuf[k]);
          fgGList.add(gBuf[k]);
          fgBList.add(bBuf[k]);
          coreInk[k] = 1;
          coreCount++;
        }
      }
      if (fgRList.length >= 4) {
        (fgR, fgG, fgB) = _medianColorRgb(fgRList, fgGList, fgBList);
      }
    }

    // Outer outline extraction (measure.js:56-64 + monochrome/halftone halo
    // ring detection for free text such as teal glyphs with white outline).
    int? outlineArgb;
    var outlineWidthPx = 0.0;
    Uint8List? outlineMask;

    if (coreCount >= 8 && maxD >= 28.0) {
      // Pass A: classic off-line chromatic outline inside the text box
      // (pixels far from both bg and fg, off the bg->fg RGB line).
      final oR = <int>[];
      final oG = <int>[];
      final oB = <int>[];
      final vx = (fgR - bgR).toDouble();
      final vy = (fgG - bgG).toDouble();
      final vz = (fgB - bgB).toDouble();
      final vv = math.max(1.0, vx * vx + vy * vy + vz * vz);
      for (var k = 0; k < n; k++) {
        final dBg = _dist3(rBuf[k], gBuf[k], bBuf[k], bgR, bgG, bgB);
        if (dBg < 0.30 * maxD) {
          continue;
        }
        final dFg = _dist3(rBuf[k], gBuf[k], bBuf[k], fgR, fgG, fgB);
        if (dFg > 0.30 * maxD) {
          oR.add(rBuf[k]);
          oG.add(gBuf[k]);
          oB.add(bBuf[k]);
        }
      }

      (int, int, int)? detectedOutlineRgb;
      if (oR.length > coreCount * 0.15 && oR.length >= 8) {
        final (cr, cg, cb) = _medianColorRgb(oR, oG, oB);
        final t = (((cr - bgR) * vx + (cg - bgG) * vy + (cb - bgB) * vz) / vv)
            .clamp(0.0, 1.0);
        final pr = (bgR + vx * t).round();
        final pg = (bgG + vy * t).round();
        final pb = (bgB + vz * t).round();
        if (_dist3(cr, cg, cb, pr, pg, pb) > 55.0) {
          detectedOutlineRgb = (cr, cg, cb);
        }
      }

      // Pass B: tight halo ring (1..4px outside `tm`) for monochrome /
      // screentone white-outlined or black-outlined text (e.g. teal glyphs
      // with white stroke on screentone gradient background).
      if (detectedOutlineRgb == null && (isFreeText || !hasBubbleBox)) {
        final dil3 = _dilateMask(tm, workW, workH, 3);
        final haloR = <int>[];
        final haloG = <int>[];
        final haloB = <int>[];
        var haloBrightHits = 0;
        var haloDarkHits = 0;
        final fgLum = 0.299 * fgR + 0.587 * fgG + 0.114 * fgB;
        final bgRefLum = hasOuterRing ? outerBgLum : bgLum;
        final brightHaloFloor = bgRefLum >= 210.0
            ? math.max(226.0, bgRefLum + 8.0)
            : math.max(216.0, bgRefLum + 12.0);
        for (var k = 0; k < n; k++) {
          if (dil3[k] != 0 && tm[k] == 0) {
            haloR.add(rBuf[k]);
            haloG.add(gBuf[k]);
            haloB.add(bBuf[k]);
            if (luma[k] >= brightHaloFloor) {
              haloBrightHits++;
            } else if (luma[k] <= math.min(62.0, bgRefLum - 16.0)) {
              haloDarkHits++;
            }
          }
        }
        if (haloR.length >= 12) {
          final brightFrac = haloBrightHits / haloR.length;
          final darkFrac = haloDarkHits / haloR.length;
          if (!isDarkBubble &&
              fgLum < 165.0 &&
              bgRefLum < 242.0 &&
              brightFrac >= 0.24) {
            final br = <int>[];
            final bg = <int>[];
            final bb = <int>[];
            for (var i = 0; i < haloR.length; i++) {
              final hl = 0.299 * haloR[i] + 0.587 * haloG[i] + 0.114 * haloB[i];
              if (hl >= brightHaloFloor) {
                br.add(haloR[i]);
                bg.add(haloG[i]);
                bb.add(haloB[i]);
              }
            }
            if (br.length >= 8) {
              final cand = _medianColorRgb(br, bg, bb);
              if (_contrastRatio(fgR, fgG, fgB, cand.$1, cand.$2, cand.$3) >=
                  3.0) {
                detectedOutlineRgb = cand;
              }
            }
          } else if (isDarkBubble &&
              fgLum > 120.0 &&
              bgRefLum > 25.0 &&
              darkFrac >= 0.30) {
            final dr = <int>[];
            final dg = <int>[];
            final db = <int>[];
            for (var i = 0; i < haloR.length; i++) {
              final hl = 0.299 * haloR[i] + 0.587 * haloG[i] + 0.114 * haloB[i];
              if (hl <= math.min(62.0, bgRefLum - 16.0)) {
                dr.add(haloR[i]);
                dg.add(haloG[i]);
                db.add(haloB[i]);
              }
            }
            if (dr.length >= 8) {
              final cand = _medianColorRgb(dr, dg, db);
              if (_contrastRatio(fgR, fgG, fgB, cand.$1, cand.$2, cand.$3) >=
                  3.0) {
                detectedOutlineRgb = cand;
              }
            }
          }
        }
      }

      if (detectedOutlineRgb != null) {
        final (or, og, ob) = detectedOutlineRgb;
        outlineArgb = 0xFF000000 | (or << 16) | (og << 8) | ob;

        // Re-verify foreground excluding pixels closer to outline than fg.
        final cleanFgR = <int>[];
        final cleanFgG = <int>[];
        final cleanFgB = <int>[];
        for (var k = 0; k < n; k++) {
          if (coreInk[k] != 0) {
            final df = _dist3(rBuf[k], gBuf[k], bBuf[k], fgR, fgG, fgB);
            final doDist = _dist3(rBuf[k], gBuf[k], bBuf[k], or, og, ob);
            if (df < doDist) {
              cleanFgR.add(rBuf[k]);
              cleanFgG.add(gBuf[k]);
              cleanFgB.add(bBuf[k]);
            }
          }
        }
        if (cleanFgR.length >= 4) {
          (fgR, fgG, fgB) = _medianColorRgb(cleanFgR, cleanFgG, cleanFgB);
        }

        // Build tight outline mask within 4px of `tm` strictly matching the
        // detected outline color (excluding screentone background pixels) so
        // full white halos erase cleanly down to true outer artwork pixels.
        final nearTm = _dilateMask(tm, workW, workH, 4);
        final oMask = Uint8List(n);
        var outlinePx = 0;
        for (var k = 0; k < n; k++) {
          if (nearTm[k] != 0 && tm[k] == 0) {
            final dO = _dist3(rBuf[k], gBuf[k], bBuf[k], or, og, ob);
            final dB = _dist3(rBuf[k], gBuf[k], bBuf[k], bgR, bgG, bgB);
            final dF = _dist3(rBuf[k], gBuf[k], bBuf[k], fgR, fgG, fgB);
            final matchesOutline = isFreeText
                ? (dO < dF && dO < dB * 0.85 && dO < 44.0)
                : (dO < dF && (dO < dB || dO < 42.0));
            if (matchesOutline) {
              oMask[k] = 1;
              outlinePx++;
            }
          }
        }
        var perim = 0;
        for (var y = 1; y < workH - 1; y++) {
          final row = y * workW;
          for (var x = 1; x < workW - 1; x++) {
            final k = row + x;
            if (tm[k] != 0 &&
                (tm[k - 1] == 0 ||
                    tm[k + 1] == 0 ||
                    tm[k - workW] == 0 ||
                    tm[k + workW] == 0)) {
              perim++;
            }
          }
        }
        if (outlinePx >= 8) {
          outlineMask = oMask;
          outlineWidthPx = (outlinePx / math.max(1, perim)).clamp(1.3, 4.8);
        } else {
          outlineArgb = null;
        }
      }
    }

    // Contrast-aware readability check preserving true hue (check against
    // outline when outlined, otherwise against background).
    final int refR;
    final int refG;
    final int refB;
    if (outlineArgb != null) {
      refR = (outlineArgb >> 16) & 0xFF;
      refG = (outlineArgb >> 8) & 0xFF;
      refB = outlineArgb & 0xFF;
    } else {
      refR = bgR;
      refG = bgG;
      refB = bgB;
    }
    final inkArgb = adjustInkForReadability(
      fgR: fgR,
      fgG: fgG,
      fgB: fgB,
      refR: refR,
      refG: refG,
      refB: refB,
    );

    // Subtle soft halo fallback for complex-background free text without a
    // detected outline so glyphs remain effortlessly legible without boxy fills.
    int? backdropArgb;
    if (isFreeText && outlineArgb == null) {
      final inkR = (inkArgb >> 16) & 0xFF;
      final inkG = (inkArgb >> 8) & 0xFF;
      final inkB = inkArgb & 0xFF;
      final cBg = _contrastRatio(inkR, inkG, inkB, bgR, bgG, bgB);
      if (bgRatio < 0.55 || cBg < 4.5) {
        final inkL = 0.299 * inkR + 0.587 * inkG + 0.114 * inkB;
        if (inkL < 140.0) {
          final hr = ((bgR * 0.30) + 255 * 0.70).round().clamp(0, 255);
          final hg = ((bgG * 0.30) + 255 * 0.70).round().clamp(0, 255);
          final hb = ((bgB * 0.30) + 255 * 0.70).round().clamp(0, 255);
          backdropArgb = 0xFF000000 | (hr << 16) | (hg << 8) | hb;
        } else {
          final hr = (bgR * 0.35).round().clamp(0, 255);
          final hg = (bgG * 0.35).round().clamp(0, 255);
          final hb = (bgB * 0.35).round().clamp(0, 255);
          backdropArgb = 0xFF000000 | (hr << 16) | (hg << 8) | hb;
        }
      }
    }

    // Shared projection orientation detector (unified with scheduler stage).
    final detectedOrientation = detectTextOrientationFromMask(
      tm: tm,
      bw: workW,
      bh: workH,
      sourceText: sourceText,
    );

    // Measure column width (`colW -> em`), column pitch, and stroke ratio `q`
    // along the detected orientation, cross-calibrated with component sizes
    // and source character count.
    final metrics = _measureSourceTypography(
      tm: tm,
      luma: luma,
      bw: workW,
      bh: workH,
      bgLum: bgLum,
      rng: rng,
      isDarkBubble: isDarkBubble,
      orientation: orientationHint ?? detectedOrientation,
      keptComps: keptComps,
      sourceText: sourceText,
    );

    return _TextRegionAnalysis(
      tm: tm,
      borderWallMask: borderWallMask,
      outlineMask: outlineMask,
      fgCand: fgCand,
      rBuf: rBuf,
      gBuf: gBuf,
      bBuf: bBuf,
      bgR: bgR,
      bgG: bgG,
      bgB: bgB,
      bgLum: bgLum,
      inkLum: inkLum,
      rng: rng,
      isDarkBubble: isDarkBubble,
      inkArgb: inkArgb,
      outlineArgb: outlineArgb,
      outlineWidthPx: outlineWidthPx,
      backdropArgb: backdropArgb,
      detectedOrientation: detectedOrientation,
      falsePositive: falsePositive,
      emPx: metrics.emPx,
      colPitchPx: metrics.colPitchPx,
      strokeRatioQ: metrics.strokeRatioQ,
      columnCount: metrics.columnCount,
    );
  }

  ({double emPx, double colPitchPx, double strokeRatioQ, int columnCount})
  _measureSourceTypography({
    required Uint8List tm,
    required Float32List luma,
    required int bw,
    required int bh,
    required double bgLum,
    required double rng,
    required bool isDarkBubble,
    required TextOrientation orientation,
    required List<_ComponentStats> keptComps,
    String? sourceText,
  }) {
    final isHorizontal = orientation == TextOrientation.horizontal;
    final axisLen = isHorizontal ? bh : bw;
    final crossLen = isHorizontal ? bw : bh;
    final proj = Int32List(axisLen);
    if (isHorizontal) {
      for (var y = 0; y < bh; y++) {
        final row = y * bw;
        var sum = 0;
        for (var x = 0; x < bw; x++) {
          sum += tm[row + x];
        }
        proj[y] = sum;
      }
    } else {
      for (var y = 0; y < bh; y++) {
        final row = y * bw;
        for (var x = 0; x < bw; x++) {
          proj[x] += tm[row + x];
        }
      }
    }

    var maxProj = 0;
    for (var idx = 0; idx < axisLen; idx++) {
      if (proj[idx] > maxProj) {
        maxProj = proj[idx];
      }
    }
    // Tolerate 1..2px inter-column noise (e.g. faint scanner grain, pink
    // watermark speckles, or waving kana tails) so distinct vertical columns
    // never weld into a single wide blob.
    final valleyThresh = maxProj >= 12
        ? (maxProj * 0.04).floor().clamp(
            0,
            math.max(1, (crossLen * 0.025).floor()),
          )
        : 0;

    final segs = <(int, int)>[];
    var i = 0;
    while (i < axisLen) {
      if (proj[i] <= valleyThresh) {
        i++;
        continue;
      }
      var e = i;
      while (e < axisLen && proj[e] > valleyThresh) {
        e++;
      }
      segs.add((i, e - 1));
      i = e;
    }
    if (segs.isEmpty) {
      return (emPx: 0, colPitchPx: 0, strokeRatioQ: 0, columnCount: 0);
    }

    // Merge narrow intra-glyph gaps (e.g. split kana like `い`, `に`, `は`,
    // `か` whose left/right strokes have a 3..6px gap) without bridging wider
    // inter-column gutters.
    final mergeGap = math.max(
      2,
      (math.min(bw, bh) * 0.032).round().clamp(2, 6),
    );
    for (var k = 1; k < segs.length; k++) {
      if (segs[k].$1 - segs[k - 1].$2 <= mergeGap) {
        segs[k - 1] = (segs[k - 1].$1, segs[k].$2);
        segs.removeAt(k);
        k--;
      }
    }

    var maxW = 1;
    for (final s in segs) {
      final w = s.$2 - s.$1 + 1;
      if (w > maxW) {
        maxW = w;
      }
    }

    // Filter out tiny furigana / punctuation side-columns (< 45% of maxW).
    final main = <(int, int)>[
      for (final s in segs)
        if (s.$2 - s.$1 + 1 >= 0.45 * maxW) s,
    ];
    for (var k = 1; k < main.length; k++) {
      if (main[k].$1 - main[k - 1].$2 < 0.15 * maxW) {
        main[k - 1] = (main[k - 1].$1, main[k].$2);
        main.removeAt(k);
        k--;
      }
    }
    if (main.isEmpty) {
      main.add((0, axisLen - 1));
    }

    final widths = <double>[for (final s in main) (s.$2 - s.$1 + 1).toDouble()];
    final rawColW = _median(widths);

    // Dynamic upper bound based on primary column/line count so narrow 1- or
    // 2-column bubbles are never squashed down to 0.34 * bw.
    double maxPlausibleColW;
    if (main.length == 1) {
      maxPlausibleColW = math.max(8.0, axisLen * 0.90);
    } else if (main.length == 2) {
      maxPlausibleColW = math.max(8.0, axisLen * 0.48);
    } else {
      maxPlausibleColW = math.max(8.0, (axisLen / main.length) * 1.15);
    }

    // Cross-calibrate against connected-component sizes and source character
    // count so merged/touching adjacent columns cannot blow up `colW`.
    final compDims = <double>[];
    for (final c in keptComps) {
      if (c.count < 6) {
        continue;
      }
      final cw = (c.maxX - c.minX + 1).toDouble();
      final ch = (c.maxY - c.minY + 1).toDouble();
      if (cw >= 3 && ch >= 3) {
        compDims.add(isHorizontal ? ch : cw);
      }
    }
    var colW = rawColW.clamp(6.0, maxPlausibleColW);
    if (compDims.length >= 3) {
      compDims.sort();
      final cc75 = compDims[((compDims.length - 1) * 0.75).floor()];
      // Only cap a wide merged projection segment when the box is actually
      // wide enough to contain multiple touching tracks (`axisLen >= 0.45 * crossLen`).
      // Narrow 1-column vertical text (`bw < 0.45 * bh`) cannot be a merged
      // multi-column blob, so thin/outlined kanji strokes must not crush `colW`.
      if (main.length == 1 &&
          axisLen >= crossLen * 0.45 &&
          colW > cc75 * 1.85 &&
          cc75 >= 6.0) {
        colW = (cc75 * 1.35).clamp(6.0, maxPlausibleColW);
      } else if (colW < cc75 * 0.82 && cc75 >= 8.0) {
        // Guard against split-kana columns (e.g. `い`/`に`/`か`) being sliced
        // narrower than actual glyph components.
        colW = (cc75 * 0.92).clamp(6.0, maxPlausibleColW);
      }
    }
    var effectiveColumnCount = main.length;
    if (effectiveColumnCount == 1 &&
        axisLen >= crossLen * 0.45 &&
        rawColW > colW * 1.65 &&
        colW >= 6.0) {
      final inferred = (rawColW / (colW * 1.18)).round().clamp(1, 8);
      if (inferred > effectiveColumnCount) {
        effectiveColumnCount = inferred;
      }
    }
    if (sourceText != null) {
      final charCount = sourceText
          .replaceAll(RegExp(r'[\s\p{P}\p{S}]', unicode: true), '')
          .runes
          .length;
      if (charCount >= 3) {
        final charsPerTrack = math.max(
          1,
          (charCount / effectiveColumnCount).ceil(),
        );
        final trackEmBound = (crossLen / charsPerTrack) * 1.35;
        if (colW / 0.88 > trackEmBound && trackEmBound >= 8.0) {
          colW = (trackEmBound * 0.88).clamp(6.0, maxPlausibleColW);
        }
      }
    }

    final emPx = colW / 0.88;

    double colPitchPx;
    if (main.length > 1) {
      final centers = <double>[for (final s in main) (s.$1 + s.$2) * 0.5]
        ..sort((a, b) => b.compareTo(a));
      final diffs = <double>[
        for (var k = 1; k < centers.length; k++) centers[k - 1] - centers[k],
      ];
      colPitchPx = _median(diffs);
    } else {
      colPitchPx = emPx * 1.4;
    }

    // Horizontal stroke run widths across main columns (app.js:67-69).
    final cov = Float32List(bw * bh);
    for (var k = 0; k < cov.length; k++) {
      if (tm[k] != 0) {
        final diff = isDarkBubble ? (luma[k] - bgLum) : (bgLum - luma[k]);
        cov[k] = (diff / rng).clamp(0.0, 1.0);
      }
    }
    final runs = <double>[];
    if (isHorizontal) {
      for (final s in main) {
        _collectRunWidths(cov, bw, 0, bw, s.$1, s.$2 + 1, runs);
      }
    } else {
      for (final s in main) {
        _collectRunWidths(cov, bw, s.$1, s.$2 + 1, 0, bh, runs);
      }
    }
    final stroke = _strokeOf(runs);
    final q = colW > 1.0 ? (stroke / colW) : 0.0;

    return (
      emPx: emPx,
      colPitchPx: colPitchPx,
      strokeRatioQ: q,
      columnCount: effectiveColumnCount,
    );
  }

  static void _collectRunWidths(
    Float32List cov,
    int bw,
    int x0,
    int x1,
    int y0,
    int y1,
    List<double> out,
  ) {
    for (var y = y0; y < y1; y++) {
      final row = y * bw;
      var w = 0.0;
      for (var x = x0; x < x1; x++) {
        final c = cov[row + x];
        if (c > 0.12) {
          w += c;
        } else if (w > 0) {
          out.add(w);
          w = 0;
        }
      }
      if (w > 0) {
        out.add(w);
      }
    }
  }

  static double _strokeOf(List<double> widths) {
    if (widths.isEmpty) {
      return 0;
    }
    final m = _median(widths);
    var sum = 0.0;
    var cnt = 0;
    for (final w in widths) {
      if (w >= m * 0.5 && w <= m * 1.6) {
        sum += w;
        cnt++;
      }
    }
    return cnt > 0 ? sum / cnt : m;
  }

  static double _median(List<double> values) {
    if (values.isEmpty) {
      return 0;
    }
    final sorted = List<double>.of(values)..sort();
    return sorted[(sorted.length - 1) ~/ 2];
  }

  static Uint8List _dilateMaskUnclamped(Uint8List src, int bw, int bh, int r) {
    final mask = Uint8List(bw * bh);
    if (bw <= 0 || bh <= 0) {
      return mask;
    }
    final horiz = Uint8List(bw * bh);
    for (var y = 0; y < bh; y++) {
      final row = y * bw;
      for (var x = 0; x < bw; x++) {
        if (src[row + x] == 0) {
          continue;
        }
        final xStart = math.max(0, x - r);
        final xEnd = math.min(bw - 1, x + r);
        for (var nx = xStart; nx <= xEnd; nx++) {
          horiz[row + nx] = 1;
        }
      }
    }
    for (var y = 0; y < bh; y++) {
      final row = y * bw;
      for (var x = 0; x < bw; x++) {
        if (horiz[row + x] == 0) {
          continue;
        }
        final yStart = math.max(0, y - r);
        final yEnd = math.min(bh - 1, y + r);
        for (var ny = yStart; ny <= yEnd; ny++) {
          mask[ny * bw + x] = 1;
        }
      }
    }
    return mask;
  }

  static Uint8List _dilateMask(Uint8List tm, int bw, int bh, int r) {
    final mask = Uint8List(bw * bh);
    if (bw <= 2 || bh <= 2) {
      return mask;
    }
    // Separable horizontal then vertical dilation for O(bw * bh * r) speed.
    final horiz = Uint8List(bw * bh);
    for (var y = 0; y < bh; y++) {
      final row = y * bw;
      for (var x = 0; x < bw; x++) {
        if (tm[row + x] == 0) {
          continue;
        }
        final xStart = math.max(1, x - r);
        final xEnd = math.min(bw - 2, x + r);
        for (var nx = xStart; nx <= xEnd; nx++) {
          horiz[row + nx] = 1;
        }
      }
    }
    for (var y = 0; y < bh; y++) {
      final row = y * bw;
      for (var x = 1; x < bw - 1; x++) {
        if (horiz[row + x] == 0) {
          continue;
        }
        final yStart = math.max(1, y - r);
        final yEnd = math.min(bh - 2, y + r);
        for (var ny = yStart; ny <= yEnd; ny++) {
          mask[ny * bw + x] = 1;
        }
      }
    }
    return mask;
  }

  /// Row-linear initialization + Gauss-Seidel Laplacian diffusion strictly on
  /// dilated ink-mask pixels, encoded as RGBA PNG with `alpha == 0` everywhere
  /// outside [mask] (app.js:81-97).
  Uint8List _inpaintInkOnlyPatchPng({
    required Uint8List rBuf,
    required Uint8List gBuf,
    required Uint8List bBuf,
    required int bw,
    required int bh,
    required Uint8List mask,
    required Uint8List fgCand,
    required int bgR,
    required int bgG,
    required int bgB,
  }) {
    final n = bw * bh;
    final chR = Float32List(n);
    final chG = Float32List(n);
    final chB = Float32List(n);

    for (var k = 0; k < n; k++) {
      // Prevent excluded dark/border strokes outside `mask` from bleeding
      // dark color inward during Laplacian diffusion (output PNG still has
      // alpha == 0 on all pixels outside `mask`).
      if (mask[k] == 0 && fgCand[k] != 0) {
        chR[k] = bgR.toDouble();
        chG[k] = bgG.toDouble();
        chB[k] = bgB.toDouble();
      } else {
        chR[k] = rBuf[k].toDouble();
        chG[k] = gBuf[k].toDouble();
        chB[k] = bBuf[k].toDouble();
      }
    }

    // Row-wise linear interpolation initialization across mask spans (app.js:88-89).
    for (var y = 0; y < bh; y++) {
      final row = y * bw;
      var x = 0;
      while (x < bw) {
        if (mask[row + x] == 0) {
          x++;
          continue;
        }
        var e = x;
        while (e < bw && mask[row + e] != 0) {
          e++;
        }
        final leftIdx = x - 1;
        final rightIdx = e;
        final span = math.max(1, rightIdx - leftIdx);
        final ra = leftIdx >= 0 ? chR[row + leftIdx] : bgR.toDouble();
        final ga = leftIdx >= 0 ? chG[row + leftIdx] : bgG.toDouble();
        final ba = leftIdx >= 0 ? chB[row + leftIdx] : bgB.toDouble();
        final rz = rightIdx < bw ? chR[row + rightIdx] : ra;
        final gz = rightIdx < bw ? chG[row + rightIdx] : ga;
        final bz = rightIdx < bw ? chB[row + rightIdx] : ba;
        for (var k = x; k < e; k++) {
          final t = (k - leftIdx) / span;
          chR[row + k] = ra + (rz - ra) * t;
          chG[row + k] = ga + (gz - ga) * t;
          chB[row + k] = ba + (bz - ba) * t;
        }
        x = e;
      }
    }

    // Collect interior mask indices (all mask pixels satisfy 1<=x<=bw-2, 1<=y<=bh-2).
    final maskIndices = <int>[];
    for (var k = 0; k < n; k++) {
      if (mask[k] != 0) {
        maskIndices.add(k);
      }
    }

    // Alternating forward/backward SOR (Successive Over-Relaxation, w=1.55)
    // Laplacian diffusion converges ~4x faster than plain Gauss-Seidel with
    // identical cost, leaving zero gray halo inside dense/bold kanji clusters.
    final count = maskIndices.length;
    if (count > 0) {
      const omega = 1.55;
      const oneMinusOmega = 1.0 - omega;
      for (var it = 0; it < inpaintIterations; it++) {
        final forward = (it & 1) == 0;
        for (var j = 0; j < count; j++) {
          final k = maskIndices[forward ? j : (count - 1 - j)];
          final avgR =
              (chR[k - 1] + chR[k + 1] + chR[k - bw] + chR[k + bw]) * 0.25;
          final avgG =
              (chG[k - 1] + chG[k + 1] + chG[k - bw] + chG[k + bw]) * 0.25;
          final avgB =
              (chB[k - 1] + chB[k + 1] + chB[k - bw] + chB[k + bw]) * 0.25;
          chR[k] = (oneMinusOmega * chR[k] + omega * avgR).clamp(0.0, 255.0);
          chG[k] = (oneMinusOmega * chG[k] + omega * avgG).clamp(0.0, 255.0);
          chB[k] = (oneMinusOmega * chB[k] + omega * avgB).clamp(0.0, 255.0);
        }
      }
    }

    final patch = img.Image(width: bw, height: bh, numChannels: 4);
    for (var y = 0; y < bh; y++) {
      final row = y * bw;
      for (var x = 0; x < bw; x++) {
        final k = row + x;
        if (mask[k] == 0) {
          patch.setPixelRgba(x, y, 0, 0, 0, 0);
          continue;
        }
        // Subtle 1px outer feather on the outermost dilation ring so transitions
        // over halftone/gradient backgrounds blend seamlessly while core ink
        // remains 100% opaque.
        final isOuterRing =
            mask[k - 1] == 0 ||
            mask[k + 1] == 0 ||
            mask[k - bw] == 0 ||
            mask[k + bw] == 0;
        final alpha = isOuterRing ? 215 : 255;
        patch.setPixelRgba(
          x,
          y,
          chR[k].round().clamp(0, 255),
          chG[k].round().clamp(0, 255),
          chB[k].round().clamp(0, 255),
          alpha,
        );
      }
    }

    // B5: Encode patch strictly as PNG (Dart `image` does not encode WebP).
    return Uint8List.fromList(img.encodePng(patch));
  }

  /// Decoupled bubble contour mask for typesetting constraints (app.js:101-139).
  ///
  /// Uses extremal (min for light bubbles, max for dark bubbles) block sampling
  /// when downscaling to `maxHalfResDim` so thin 1.5px black bubble outlines
  /// never break or vanish on high-resolution pages.
  ({Rect roiNorm, int gw, int gh, Uint8List chamfer, bool usedEllipseFallback})
  _buildDecoupledBubbleContour({
    required img.Image sourceImage,
    required int imgW,
    required int imgH,
    required int px0,
    required int py0,
    required int bw,
    required int bh,
    required int workW,
    required int workH,
    required Rect textBox,
    required Rect? bubbleBox,
    required _TextRegionAnalysis analysis,
    required Uint8List textEraseMask,
    required Rect? safeBoundsClip,
  }) {
    final marginPx = math.max(30, (0.9 * math.max(bw, bh)).round());
    var rx0 = (px0 - marginPx).clamp(0, imgW - 1);
    var ry0 = (py0 - marginPx).clamp(0, imgH - 1);
    var rx1 = (px0 + bw + marginPx).clamp(rx0 + 1, imgW);
    var ry1 = (py0 + bh + marginPx).clamp(ry0 + 1, imgH);
    if (bubbleBox != null) {
      rx0 = math.min(rx0, (bubbleBox.left * imgW).floor().clamp(0, imgW - 1));
      ry0 = math.min(ry0, (bubbleBox.top * imgH).floor().clamp(0, imgH - 1));
      rx1 = math.max(rx1, (bubbleBox.right * imgW).ceil().clamp(rx0 + 1, imgW));
      ry1 = math.max(
        ry1,
        (bubbleBox.bottom * imgH).ceil().clamp(ry0 + 1, imgH),
      );
    }

    final roiW = rx1 - rx0;
    final roiH = ry1 - ry0;
    final roiNorm = Rect.fromLTRB(
      rx0 / imgW,
      ry0 / imgH,
      rx1 / imgW,
      ry1 / imgH,
    );

    final (gw, gh) = _contourGridDims(roiNorm, imgW, imgH);
    final n = gw * gh;
    final isDark = analysis.isDarkBubble;

    // Pass threshold matches app.js:106 (`ink + 0.6 * (bg - ink)`).
    final passThresh = isDark
        ? analysis.inkLum - 0.60 * analysis.rng
        : analysis.inkLum + 0.60 * analysis.rng;

    // Sample ROI into contour grid preserving thin borders (min luma on light
    // bubbles / max luma on dark bubbles across each grid cell's footprint).
    final pass = Uint8List(n);
    for (var gy = 0; gy < gh; gy++) {
      final sy0 = (ry0 + (gy * roiH) ~/ gh).clamp(ry0, ry1 - 1);
      final sy1 = (ry0 + ((gy + 1) * roiH + gh - 1) ~/ gh).clamp(sy0 + 1, ry1);
      final rowOff = gy * gw;
      for (var gx = 0; gx < gw; gx++) {
        final sx0 = (rx0 + (gx * roiW) ~/ gw).clamp(rx0, rx1 - 1);
        final sx1 = (rx0 + ((gx + 1) * roiW + gw - 1) ~/ gw).clamp(
          sx0 + 1,
          rx1,
        );
        var extremeLuma = isDark ? 0.0 : 255.0;
        for (var sy = sy0; sy < sy1; sy++) {
          for (var sx = sx0; sx < sx1; sx++) {
            final p = sourceImage.getPixel(sx, sy);
            final l = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
            if (isDark) {
              if (l > extremeLuma) {
                extremeLuma = l;
              }
            } else {
              if (l < extremeLuma) {
                extremeLuma = l;
              }
            }
          }
        }
        pass[rowOff + gx] = isDark
            ? (extremeLuma <= passThresh ? 1 : 0)
            : (extremeLuma >= passThresh ? 1 : 0);
      }
    }

    // Mark textEraseMask pixels as passable and collect seeds from `tm`
    // (app.js:109-110), mapping bounded `(workW, workH)` coordinates cleanly
    // into full-image `(px0..px0+bw, py0..py0+bh)` and contour `(gw, gh)`.
    final seeds = <int>[];
    for (var y = 0; y < workH; y++) {
      final srcY = py0 + (y * bh) ~/ workH;
      final gy = (((srcY - ry0) * gh) ~/ roiH).clamp(0, gh - 1);
      final rowT = y * workW;
      final rowG = gy * gw;
      for (var x = 0; x < workW; x++) {
        final tk = rowT + x;
        if (textEraseMask[tk] != 0) {
          final srcX = px0 + (x * bw) ~/ workW;
          final gx = (((srcX - rx0) * gw) ~/ roiW).clamp(0, gw - 1);
          final q = rowG + gx;
          pass[q] = 1;
          if (analysis.tm[tk] != 0) {
            seeds.add(q);
          }
        }
      }
    }

    // If no ink seeds (e.g. blank synthetic test bubble), seed from textBox center.
    if (seeds.isEmpty) {
      final cx = (((textBox.center.dx * imgW - rx0) * gw) ~/ roiW).clamp(
        0,
        gw - 1,
      );
      final cy = (((textBox.center.dy * imgH - ry0) * gh) ~/ roiH).clamp(
        0,
        gh - 1,
      );
      final centerIdx = cy * gw + cx;
      pass[centerIdx] = 1;
      seeds.add(centerIdx);
    }

    final flood1 = _flood4(pass, seeds, gw, gh);
    final tbGridW = math.max(1.0, bw * gw / roiW);
    final tbGridH = math.max(1.0, bh * gh / roiH);
    final leak = flood1.edge > 0 || flood1.area > 8.0 * tbGridW * tbGridH;

    Uint8List fill = flood1.fill;
    var usedFallback = false;
    if (leak || flood1.area < tbGridW * tbGridH * 0.25) {
      usedFallback = true;
      // Intersect an ellipse enclosing textBox (or clipped bubbleBox) with `pass`
      // pixels so open bubbles / borderless narration still avoid dark artwork
      // (app.js:119-124).
      final target = bubbleBox ?? textBox;
      final cx = (target.center.dx - roiNorm.left) / roiNorm.width * gw;
      final cy = (target.center.dy - roiNorm.top) / roiNorm.height * gh;
      final emFullPx = analysis.emPx > 0 ? analysis.emPx * (bh / workH) : 20.0;
      final emGrid = emFullPx * (gh / roiH);
      final rx = bubbleBox != null
          ? math.max(2.0, (target.width / roiNorm.width * gw) * 0.50)
          : math.max(2.0, tbGridW * 0.5 * 1.3 + emGrid * 0.3);
      final ry = bubbleBox != null
          ? math.max(2.0, (target.height / roiNorm.height * gh) * 0.50)
          : math.max(2.0, tbGridH * 0.5 * 1.15 + emGrid * 0.3);
      final invRx2 = 1.0 / (rx * rx);
      final invRy2 = 1.0 / (ry * ry);

      final clippedOk = Uint8List(n);
      for (var y = 0; y < gh; y++) {
        final dy = y + 0.5 - cy;
        final dy2 = dy * dy * invRy2;
        final row = y * gw;
        for (var x = 0; x < gw; x++) {
          final dx = x + 0.5 - cx;
          if (dx * dx * invRx2 + dy2 <= 1.0 && pass[row + x] != 0) {
            clippedOk[row + x] = 1;
          }
        }
      }
      final flood2 = _flood4(clippedOk, seeds, gw, gh);
      if (flood2.area >= tbGridW * tbGridH * 0.20) {
        fill = flood2.fill;
      } else {
        fill = _buildEllipseMask(
          roiNorm: roiNorm,
          targetBox: target,
          gw: gw,
          gh: gh,
        );
      }
    }

    // Enforce twin-bubble separation boundary directly in the contour mask.
    if (safeBoundsClip != null) {
      _applySafeBoundsClip(fill, roiNorm, safeBoundsClip, gw, gh);
    }

    // Fill interior holes (stray ink specks / dots) (app.js:126-129).
    fill = _fillInternalHoles(fill, gw, gh);
    final chamfer = computeChamfer34(fill, gw, gh);
    return (
      roiNorm: roiNorm,
      gw: gw,
      gh: gh,
      chamfer: chamfer,
      usedEllipseFallback: usedFallback,
    );
  }

  (int, int) _contourGridDims(Rect roiNorm, int imgW, int imgH) {
    final fullW = math.max(8, (roiNorm.width * imgW).round());
    final fullH = math.max(8, (roiNorm.height * imgH).round());
    // Keep native 1:1 resolution for typical bubbles up to `maxHalfResDim`,
    // only downscaling very large ROIs so thin outlines stay crisp and fast.
    var gw = fullW;
    var gh = fullH;
    final maxSide = math.max(gw, gh);
    if (maxSide > maxHalfResDim) {
      final scale = maxHalfResDim / maxSide;
      gw = math.max(8, (gw * scale).round());
      gh = math.max(8, (gh * scale).round());
    }
    return (gw, gh);
  }

  static ({Uint8List fill, int area, int edge}) _flood4(
    Uint8List ok,
    List<int> starts,
    int gw,
    int gh,
  ) {
    final n = gw * gh;
    final fill = Uint8List(n);
    final stack = Int32List(n);
    var sp = 0;
    var area = 0;
    var edge = 0;

    for (final q in starts) {
      if (q >= 0 && q < n && ok[q] != 0 && fill[q] == 0) {
        fill[q] = 1;
        stack[sp++] = q;
      }
    }

    while (sp > 0) {
      final q = stack[--sp];
      area++;
      final x = q % gw;
      final y = q ~/ gw;
      if (x == 0 || y == 0 || x == gw - 1 || y == gh - 1) {
        edge++;
      }
      if (x > 0 && ok[q - 1] != 0 && fill[q - 1] == 0) {
        fill[q - 1] = 1;
        stack[sp++] = q - 1;
      }
      if (x + 1 < gw && ok[q + 1] != 0 && fill[q + 1] == 0) {
        fill[q + 1] = 1;
        stack[sp++] = q + 1;
      }
      if (y > 0 && ok[q - gw] != 0 && fill[q - gw] == 0) {
        fill[q - gw] = 1;
        stack[sp++] = q - gw;
      }
      if (y + 1 < gh && ok[q + gw] != 0 && fill[q + gw] == 0) {
        fill[q + gw] = 1;
        stack[sp++] = q + gw;
      }
    }
    return (fill: fill, area: area, edge: edge);
  }

  static void _applySafeBoundsClip(
    Uint8List mask,
    Rect roiNorm,
    Rect safeBoundsClip,
    int gw,
    int gh,
  ) {
    final x0 = ((safeBoundsClip.left - roiNorm.left) / roiNorm.width * gw)
        .floor()
        .clamp(0, gw);
    final y0 = ((safeBoundsClip.top - roiNorm.top) / roiNorm.height * gh)
        .floor()
        .clamp(0, gh);
    final x1 = ((safeBoundsClip.right - roiNorm.left) / roiNorm.width * gw)
        .ceil()
        .clamp(0, gw);
    final y1 = ((safeBoundsClip.bottom - roiNorm.top) / roiNorm.height * gh)
        .ceil()
        .clamp(0, gh);

    for (var y = 0; y < gh; y++) {
      final row = y * gw;
      if (y < y0 || y >= y1) {
        mask.fillRange(row, row + gw, 0);
        continue;
      }
      if (x0 > 0) {
        mask.fillRange(row, row + x0, 0);
      }
      if (x1 < gw) {
        mask.fillRange(row + x1, row + gw, 0);
      }
    }
  }

  Uint8List _fillInternalHoles(Uint8List mask, int gw, int gh) {
    final n = gw * gh;
    final outside = Uint8List(n);
    final queue = Int32List(n);
    var head = 0;
    var tail = 0;

    void enqueueIfZero(int idx) {
      if (mask[idx] == 0 && outside[idx] == 0) {
        outside[idx] = 1;
        queue[tail++] = idx;
      }
    }

    for (var x = 0; x < gw; x++) {
      enqueueIfZero(x);
      enqueueIfZero((gh - 1) * gw + x);
    }
    for (var y = 0; y < gh; y++) {
      enqueueIfZero(y * gw);
      enqueueIfZero(y * gw + gw - 1);
    }

    while (head < tail) {
      final idx = queue[head++];
      final x = idx % gw;
      final y = idx ~/ gw;
      if (x > 0) {
        enqueueIfZero(idx - 1);
      }
      if (x + 1 < gw) {
        enqueueIfZero(idx + 1);
      }
      if (y > 0) {
        enqueueIfZero(idx - gw);
      }
      if (y + 1 < gh) {
        enqueueIfZero(idx + gw);
      }
    }

    final filled = Uint8List(n);
    for (var i = 0; i < n; i++) {
      filled[i] = outside[i] == 0 ? 1 : 0;
    }
    return filled;
  }

  Uint8List _buildEllipseMask({
    required Rect roiNorm,
    required Rect targetBox,
    required int gw,
    required int gh,
  }) {
    final mask = Uint8List(gw * gh);
    final cx = (targetBox.center.dx - roiNorm.left) / roiNorm.width * gw;
    final cy = (targetBox.center.dy - roiNorm.top) / roiNorm.height * gh;
    final rx = math.max(2.0, (targetBox.width / roiNorm.width * gw) * 0.50);
    final ry = math.max(2.0, (targetBox.height / roiNorm.height * gh) * 0.50);
    final invRx2 = 1.0 / (rx * rx);
    final invRy2 = 1.0 / (ry * ry);

    for (var y = 0; y < gh; y++) {
      final dy = y + 0.5 - cy;
      final dyTerm = dy * dy * invRy2;
      final row = y * gw;
      for (var x = 0; x < gw; x++) {
        final dx = x + 0.5 - cx;
        if (dx * dx * invRx2 + dyTerm <= 1.0) {
          mask[row + x] = 1;
        }
      }
    }
    return mask;
  }
}

class _ComponentStats {
  const _ComponentStats({
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
    required this.count,
  });

  final int minX;
  final int maxX;
  final int minY;
  final int maxY;
  final int count;
}

class _TextRegionAnalysis {
  const _TextRegionAnalysis({
    required this.tm,
    required this.borderWallMask,
    required this.outlineMask,
    required this.fgCand,
    required this.rBuf,
    required this.gBuf,
    required this.bBuf,
    required this.bgR,
    required this.bgG,
    required this.bgB,
    required this.bgLum,
    required this.inkLum,
    required this.rng,
    required this.isDarkBubble,
    required this.inkArgb,
    required this.outlineArgb,
    required this.outlineWidthPx,
    required this.backdropArgb,
    required this.detectedOrientation,
    required this.falsePositive,
    required this.emPx,
    required this.colPitchPx,
    required this.strokeRatioQ,
    required this.columnCount,
  });

  final Uint8List tm;
  final Uint8List? borderWallMask;
  final Uint8List? outlineMask;
  final Uint8List fgCand;
  final Uint8List rBuf;
  final Uint8List gBuf;
  final Uint8List bBuf;
  final int bgR;
  final int bgG;
  final int bgB;
  final double bgLum;
  final double inkLum;
  final double rng;
  final bool isDarkBubble;
  final int inkArgb;
  final int? outlineArgb;
  final double outlineWidthPx;
  final int? backdropArgb;
  final TextOrientation detectedOrientation;
  final bool falsePositive;
  final double emPx;
  final double colPitchPx;
  final double strokeRatioQ;
  final int columnCount;
}
