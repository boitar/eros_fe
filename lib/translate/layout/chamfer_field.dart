import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:image/image.dart' as img;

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

  /// Whether [inkArgb] was sampled from real source image pixels (`true`) or
  /// defaulted on a synthetic contour (`false`). Warm cache re-layouts without
  /// source pixels must preserve persisted `bubble.inkArgb` when `false`.
  final bool hasAnalyzedInk;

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

  /// Builds a pure geometric ellipse contour when no source image pixels exist.
  BubbleContourField buildSyntheticContour({
    required Rect textBox,
    Rect? bubbleBox,
    int imageWidth = 800,
    int imageHeight = 1200,
    Rect? safeBoundsClip,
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
      inkArgb: 0xFF1A1A1A,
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
  }) {
    final imgW = sourceImage.width;
    final imgH = sourceImage.height;

    // 1. Tight patch window strictly around textBox (+3..5px pad, app.js:33-35).
    final pad = (math.max(imgW, imgH) / 420.0).round().clamp(3, 5);
    final px0 = ((textBox.left * imgW).floor() - pad).clamp(0, imgW - 1);
    final py0 = ((textBox.top * imgH).floor() - pad).clamp(0, imgH - 1);
    final px1 = ((textBox.right * imgW).ceil() + pad).clamp(px0 + 1, imgW);
    final py1 = ((textBox.bottom * imgH).ceil() + pad).clamp(py0 + 1, imgH);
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

    // 2. Analyze textBox luminance, ink connected components, column metrics,
    //    and stroke thickness on the bounded working grid (app.js:32-80).
    final analysis = _analyzeTextRegion(
      sourceImage: sourceImage,
      x0: px0,
      y0: py0,
      bw: bw,
      bh: bh,
      workW: workW,
      workH: workH,
      hasBubbleBox: bubbleBox != null,
    );

    // 3. Build dilated ink mask & SOR inpainted transparent PNG patch
    //    (app.js:81-97).
    final dilateR =
        (math.max(imgW, imgH) > 1200 &&
            workScaleY <= 1.25 &&
            math.min(workW, workH) >= 32)
        ? 3
        : 2;
    final textEraseMask = _dilateMask(analysis.tm, workW, workH, dilateR);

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
    //    (app.js:101-139).
    final contour = _buildDecoupledBubbleContour(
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

    final field = BubbleContourField(
      roiNorm: contour.roiNorm,
      width: contour.gw,
      height: contour.gh,
      chamfer: contour.chamfer,
      bgR: analysis.bgR,
      bgG: analysis.bgG,
      bgB: analysis.bgB,
      inkArgb: analysis.inkArgb,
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

    final sorted = Float32List.fromList(luma)..sort();
    final p005 = sorted[((n - 1) * 0.005).floor()];
    final p02 = sorted[((n - 1) * 0.02).floor()];
    final p15 = sorted[((n - 1) * 0.15).floor()];
    final p50 = sorted[((n - 1) * 0.50).floor()];
    final p85 = sorted[((n - 1) * 0.85).floor()];
    final p98 = sorted[((n - 1) * 0.98).floor()];
    final p995 = sorted[((n - 1) * 0.995).floor()];

    // Determine polarity: normal light/white bubble vs dark/black bubble.
    // Use p005/p995 so sparse short text (<2% area) inside a dark or white
    // bubble still detects true ink luminance accurately.
    final isDarkBubble = p50 < 105.0 && (p995 - p15) >= 35.0;
    final bgLum = isDarkBubble ? p15 : p85;
    final inkLum = isDarkBubble ? math.max(p98, p995) : math.min(p02, p005);
    final rng = math.max(1.0, (bgLum - inkLum).abs());

    // Dominant background RGB & uniformity check.
    var bgSumR = 0;
    var bgSumG = 0;
    var bgSumB = 0;
    var bgCount = 0;
    var midCount = 0;
    for (var k = 0; k < n; k++) {
      final dBg = (luma[k] - bgLum).abs();
      final dInk = (luma[k] - inkLum).abs();
      if (dBg <= 0.14 * rng) {
        bgSumR += rBuf[k];
        bgSumG += gBuf[k];
        bgSumB += bBuf[k];
        bgCount++;
      } else if (dInk > 0.25 * rng && dBg > 0.25 * rng) {
        midCount++;
      }
    }
    final bgR = bgCount > 0 ? (bgSumR ~/ bgCount) : (isDarkBubble ? 20 : 255);
    final bgG = bgCount > 0 ? (bgSumG ~/ bgCount) : (isDarkBubble ? 20 : 255);
    final bgB = bgCount > 0 ? (bgSumB ~/ bgCount) : (isDarkBubble ? 20 : 255);
    final bgRatio = bgCount / math.max(1, n);
    final midRatio = midCount / math.max(1, n);
    final meanChroma = chromaSum / math.max(1, n);

    final falsePositive =
        !hasBubbleBox && meanChroma > 55.0 && bgRatio < 0.25 && midRatio > 0.35;

    // Soft ink threshold captures anti-aliased edges and small furigana/dots
    // (app.js:44: `soft = bg - 0.18 * rng`).
    final softThresh = isDarkBubble
        ? bgLum + math.max(16.0, 0.18 * rng)
        : bgLum - math.max(16.0, 0.18 * rng);
    final strongThresh = isDarkBubble
        ? inkLum - 0.50 * rng
        : inkLum + 0.50 * rng;

    final fgCand = Uint8List(n);
    for (var k = 0; k < n; k++) {
      fgCand[k] = isDarkBubble
          ? (luma[k] > softThresh ? 1 : 0)
          : (luma[k] < softThresh ? 1 : 0);
    }

    // 8-connected components filtering (app.js:47-54): drop border-touching
    // large components (bubble outlines, tails, panel borders, artwork strokes)
    // and thin spanning frame lines while preserving all text strokes, dots,
    // punctuation, and furigana.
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
    var keptPixels = 0;
    for (var i = 0; i < comps.length; i++) {
      final c = comps[i];
      final cw = c.maxX - c.minX + 1;
      final ch = c.maxY - c.minY + 1;
      final touch =
          c.minX == 0 ||
          c.minY == 0 ||
          c.maxX == workW - 1 ||
          c.maxY == workH - 1;
      final isBorderBlock = touch && (cw > 0.35 * workW || ch > 0.35 * workH);
      final isWideSpan = cw > 0.70 * workW && (touch || ch < thinLineH);
      final isTallThinLine = ch > 0.70 * workH && cw < thinLineW;
      final ok = !isBorderBlock && !isWideSpan && !isTallThinLine;
      keep[i] = ok;
      if (ok) {
        keptPixels += c.count;
      }
    }

    final tm = Uint8List(n);
    if (keptPixels > 0) {
      for (var k = 0; k < n; k++) {
        final id = lab[k];
        if (id >= 0 && keep[id]) {
          tm[k] = 1;
        }
      }
    } else if (comps.isNotEmpty) {
      // Extreme fallback (e.g. a single giant bold character touching edge):
      // keep interior pixels of non-thin components so text isn't left un-erased.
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

    // Estimate ink color from strong foreground pixels inside `tm` (app.js:70).
    var fr = 0;
    var fg = 0;
    var fb = 0;
    var fc = 0;
    for (var k = 0; k < n; k++) {
      if (tm[k] == 0) {
        continue;
      }
      final isStrong = isDarkBubble
          ? luma[k] >= strongThresh
          : luma[k] <= strongThresh;
      if (isStrong) {
        fr += rBuf[k];
        fg += gBuf[k];
        fb += bBuf[k];
        fc++;
      }
    }
    final int inkArgb;
    if (fc >= 4) {
      final ir = (fr ~/ fc).clamp(0, 255);
      final ig = (fg ~/ fc).clamp(0, 255);
      final ib = (fb ~/ fc).clamp(0, 255);
      final iLuma = 0.299 * ir + 0.587 * ig + 0.114 * ib;
      if (!isDarkBubble && iLuma > 105) {
        inkArgb = 0xFF1A1A1A;
      } else if (isDarkBubble && iLuma < 165) {
        inkArgb = 0xFFF5F5F5;
      } else {
        inkArgb = 0xFF000000 | (ir << 16) | (ig << 8) | ib;
      }
    } else {
      inkArgb = isDarkBubble ? 0xFFF5F5F5 : 0xFF1A1A1A;
    }

    // Vertical projection -> column width (`colW -> em`), column pitch,
    // and horizontal run-width stroke ratio `q` (app.js:55-69, measure.js:31-43).
    final metrics = _measureSourceTypography(
      tm: tm,
      luma: luma,
      bw: workW,
      bh: workH,
      bgLum: bgLum,
      rng: rng,
      isDarkBubble: isDarkBubble,
    );

    return _TextRegionAnalysis(
      tm: tm,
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
  }) {
    final isHorizontal = bw > bh * 1.35;
    final axisLen = isHorizontal ? bh : bw;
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

    final segs = <(int, int)>[];
    var i = 0;
    while (i < axisLen) {
      if (proj[i] == 0) {
        i++;
        continue;
      }
      var e = i;
      while (e < axisLen && proj[e] > 0) {
        e++;
      }
      segs.add((i, e - 1));
      i = e;
    }
    if (segs.isEmpty) {
      return (emPx: 0, colPitchPx: 0, strokeRatioQ: 0, columnCount: 0);
    }

    // Merge tiny gaps <= 2px (app.js:58).
    for (var k = 1; k < segs.length; k++) {
      if (segs[k].$1 - segs[k - 1].$2 <= 2) {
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
    // Clamp colW so a single wide merged cluster cannot inflate em beyond
    // realistic comic lettering proportions inside the textBox.
    final maxPlausibleColW = math.max(8.0, math.min(bw, bh) * 0.34);
    final colW = rawColW.clamp(6.0, maxPlausibleColW);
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
      columnCount: main.length,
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
    required this.falsePositive,
    required this.emPx,
    required this.colPitchPx,
    required this.strokeRatioQ,
    required this.columnCount,
  });

  final Uint8List tm;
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
  final bool falsePositive;
  final double emPx;
  final double colPitchPx;
  final double strokeRatioQ;
  final int columnCount;
}
