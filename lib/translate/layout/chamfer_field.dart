import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:image/image.dart' as img;

/// Compact 1-byte chamfer distance field computed on a half-resolution bubble ROI.
///
/// Temporary buffers are strictly bounded (capped to <= 320px per side,
/// 1 byte per pixel) so per-page scratch memory stays well below 1 MB.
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
  });

  /// Normalized ROI rectangle in full-image `[0, 1]` coordinates.
  final Rect roiNorm;

  /// Half-resolution grid dimensions.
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
  /// `halfW` and half-height `halfH` stays completely inside the contour mask.
  bool containsNormBox(double nx, double ny, double halfW, double halfH) {
    if (nx - halfW < roiNorm.left ||
        nx + halfW > roiNorm.right ||
        ny - halfH < roiNorm.top ||
        ny + halfH > roiNorm.bottom) {
      return false;
    }
    // Check center, 4 corners, and 4 edge midpoints against the interior mask
    // so glyphs never clip or spill past curved elliptical bubble borders.
    const eps = 0.95;
    final dx = halfW * eps;
    final dy = halfH * eps;
    return distanceAtNorm(nx, ny) >= 1.0 &&
        distanceAtNorm(nx - dx, ny - dy) > 0 &&
        distanceAtNorm(nx + dx, ny - dy) > 0 &&
        distanceAtNorm(nx - dx, ny + dy) > 0 &&
        distanceAtNorm(nx + dx, ny + dy) > 0 &&
        distanceAtNorm(nx - dx, ny) > 0 &&
        distanceAtNorm(nx + dx, ny) > 0 &&
        distanceAtNorm(nx, ny - dy) > 0 &&
        distanceAtNorm(nx, ny + dy) > 0;
  }

  /// Computes the longest interior vertical span `[topNorm, bottomNorm]` along
  /// normalized column `nx` with minimum erosion margin `marginPx` in grid units.
  (double, double)? verticalSpanAt(double nx, {double marginPx = 1.0}) {
    if (width <= 0 || height <= 0 || roiNorm.width <= 0) {
      return null;
    }
    final gx = ((nx - roiNorm.left) / roiNorm.width * width).floor().clamp(
      0,
      width - 1,
    );
    final threshold = (marginPx * 3.0).ceil();
    var bestStart = -1;
    var bestLen = 0;
    var runStart = -1;
    for (var y = 0; y < height; y++) {
      if (chamfer[y * width + gx] >= threshold) {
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
  (double, double)? horizontalSpanAt(double ny, {double marginPx = 1.0}) {
    if (width <= 0 || height <= 0 || roiNorm.height <= 0) {
      return null;
    }
    final gy = ((ny - roiNorm.top) / roiNorm.height * height).floor().clamp(
      0,
      height - 1,
    );
    final threshold = (marginPx * 3.0).ceil();
    var bestStart = -1;
    var bestLen = 0;
    var runStart = -1;
    final rowOffset = gy * width;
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

/// Computes bubble ROI contour, chamfer distance field, and PNG erasure patch.
class BubbleRoiAnalyzer {
  const BubbleRoiAnalyzer({this.expandRatio = 0.25, this.maxHalfResDim = 256});

  /// Expands textBox by 25% on each side to capture the enclosing bubble.
  final double expandRatio;

  /// Caps half-resolution grid dimension so scratch memory stays well < 1 MB.
  final int maxHalfResDim;

  /// Computes normalized ROI by expanding [textBox] by 25% (and unioning with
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
  }) {
    final roiNorm = computeRoiNorm(textBox, bubbleBox);
    final (gw, gh) = _halfResDims(roiNorm, imageWidth, imageHeight);
    final mask = _buildEllipseMask(
      roiNorm: roiNorm,
      targetBox: bubbleBox ?? textBox,
      gw: gw,
      gh: gh,
    );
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
    );
  }

  /// Analyzes a decoded [sourceImage] within the bubble ROI and optionally
  /// produces a PNG background erasure patch (B5: PNG only).
  ({BubbleContourField field, Uint8List? patchPngBytes}) analyzeAndPatch({
    required img.Image sourceImage,
    required Rect textBox,
    Rect? bubbleBox,
    required bool generatePatch,
  }) {
    final imgW = sourceImage.width;
    final imgH = sourceImage.height;
    final roiNorm = computeRoiNorm(textBox, bubbleBox);
    final rx0 = (roiNorm.left * imgW).floor().clamp(0, imgW - 1);
    final ry0 = (roiNorm.top * imgH).floor().clamp(0, imgH - 1);
    final rx1 = (roiNorm.right * imgW).ceil().clamp(rx0 + 1, imgW);
    final ry1 = (roiNorm.bottom * imgH).ceil().clamp(ry0 + 1, imgH);
    final roiW = rx1 - rx0;
    final roiH = ry1 - ry0;

    final (gw, gh) = _halfResDims(roiNorm, imgW, imgH);
    final halfLuma = Uint8List(gw * gh);
    final halfR = Uint8List(gw * gh);
    final halfG = Uint8List(gw * gh);
    final halfB = Uint8List(gw * gh);

    for (var gy = 0; gy < gh; gy++) {
      final sy = (ry0 + ((gy + 0.5) * roiH / gh).floor()).clamp(ry0, ry1 - 1);
      final rowOff = gy * gw;
      for (var gx = 0; gx < gw; gx++) {
        final sx = (rx0 + ((gx + 0.5) * roiW / gw).floor()).clamp(rx0, rx1 - 1);
        final pixel = sourceImage.getPixel(sx, sy);
        final r = pixel.r.toInt().clamp(0, 255);
        final g = pixel.g.toInt().clamp(0, 255);
        final b = pixel.b.toInt().clamp(0, 255);
        final idx = rowOff + gx;
        halfR[idx] = r;
        halfG[idx] = g;
        halfB[idx] = b;
        halfLuma[idx] = ((r * 77 + g * 150 + b * 29) >> 8).clamp(0, 255);
      }
    }

    // Estimate dominant background color inside the textBox region.
    final bg = _estimateBackgroundColor(
      roiNorm: roiNorm,
      textBox: textBox,
      gw: gw,
      gh: gh,
      rBuf: halfR,
      gBuf: halfG,
      bBuf: halfB,
      lumaBuf: halfLuma,
    );

    // Filter obvious colorful photographic false positives when no explicit
    // bubble box was detected and background is neither near-white nor neutral gray.
    final falsePositive = bubbleBox == null && bg.isColorfulNonBubble;

    // Build flood-filled bubble mask + hole fill.
    final floodResult = _floodFillBubbleMask(
      roiNorm: roiNorm,
      textBox: textBox,
      gw: gw,
      gh: gh,
      rBuf: halfR,
      gBuf: halfG,
      bBuf: halfB,
      bgR: bg.r,
      bgG: bg.g,
      bgB: bg.b,
    );

    final Uint8List mask;
    final bool usedFallback;
    if (floodResult.valid) {
      mask = _fillInternalHoles(floodResult.mask, gw, gh);
      usedFallback = false;
    } else {
      mask = _buildEllipseMask(
        roiNorm: roiNorm,
        targetBox: bubbleBox ?? textBox,
        gw: gw,
        gh: gh,
      );
      usedFallback = true;
    }

    final chamfer = computeChamfer34(mask, gw, gh);
    final bgLuma = (bg.r * 77 + bg.g * 150 + bg.b * 29) >> 8;
    final inkArgb = bgLuma >= 128 ? 0xFF1A1A1A : 0xFFF5F5F5;

    final field = BubbleContourField(
      roiNorm: roiNorm,
      width: gw,
      height: gh,
      chamfer: chamfer,
      bgR: bg.r,
      bgG: bg.g,
      bgB: bg.b,
      inkArgb: inkArgb,
      usedEllipseFallback: usedFallback,
      falsePositive: falsePositive,
    );

    if (!generatePatch || falsePositive) {
      return (field: field, patchPngBytes: null);
    }

    final pngBytes = _renderPatchPng(
      sourceImage: sourceImage,
      rx0: rx0,
      ry0: ry0,
      roiW: roiW,
      roiH: roiH,
      field: field,
      mask: mask,
    );

    return (field: field, patchPngBytes: pngBytes);
  }

  /// Pure 1-byte `Uint8List` 3-4 chamfer distance transform (0 outside, >0 inside).
  static Uint8List computeChamfer34(Uint8List binaryMask, int w, int h) {
    final dist = Uint8List(w * h);
    for (var i = 0; i < dist.length; i++) {
      dist[i] = binaryMask[i] != 0 ? 255 : 0;
    }

    // Treat ROI perimeter pixels as 1 step inside if masked, or 0 if unmasked.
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

  (int, int) _halfResDims(Rect roiNorm, int imgW, int imgH) {
    final fullW = math.max(8, (roiNorm.width * imgW).round());
    final fullH = math.max(8, (roiNorm.height * imgH).round());
    var gw = math.max(8, fullW ~/ 2);
    var gh = math.max(8, fullH ~/ 2);
    final maxSide = math.max(gw, gh);
    if (maxSide > maxHalfResDim) {
      final scale = maxHalfResDim / maxSide;
      gw = math.max(8, (gw * scale).round());
      gh = math.max(8, (gh * scale).round());
    }
    return (gw, gh);
  }

  ({int r, int g, int b, bool isColorfulNonBubble}) _estimateBackgroundColor({
    required Rect roiNorm,
    required Rect textBox,
    required int gw,
    required int gh,
    required Uint8List rBuf,
    required Uint8List gBuf,
    required Uint8List bBuf,
    required Uint8List lumaBuf,
  }) {
    final tx0 = ((textBox.left - roiNorm.left) / roiNorm.width * gw)
        .floor()
        .clamp(0, gw - 1);
    final ty0 = ((textBox.top - roiNorm.top) / roiNorm.height * gh)
        .floor()
        .clamp(0, gh - 1);
    final tx1 = ((textBox.right - roiNorm.left) / roiNorm.width * gw)
        .ceil()
        .clamp(tx0 + 1, gw);
    final ty1 = ((textBox.bottom - roiNorm.top) / roiNorm.height * gh)
        .ceil()
        .clamp(ty0 + 1, gh);

    // Build 16-bin luminance histogram to locate the dominant background tone
    // (either white/light speech bubble or solid dark speech bubble).
    final bins = List<int>.filled(16, 0);
    var chromaSum = 0;
    var sampleCount = 0;
    for (var y = ty0; y < ty1; y++) {
      final row = y * gw;
      for (var x = tx0; x < tx1; x++) {
        final idx = row + x;
        final bin = lumaBuf[idx] >> 4;
        bins[bin]++;
        final r = rBuf[idx];
        final g = gBuf[idx];
        final b = bBuf[idx];
        final maxC = math.max(r, math.max(g, b));
        final minC = math.min(r, math.min(g, b));
        chromaSum += maxC - minC;
        sampleCount++;
      }
    }

    var bestBin = 15;
    var bestCount = -1;
    for (var i = 0; i < 16; i++) {
      if (bins[i] > bestCount) {
        bestCount = bins[i];
        bestBin = i;
      }
    }

    var sumR = 0;
    var sumG = 0;
    var sumB = 0;
    var matchCount = 0;
    for (var y = ty0; y < ty1; y++) {
      final row = y * gw;
      for (var x = tx0; x < tx1; x++) {
        final idx = row + x;
        if ((lumaBuf[idx] >> 4) == bestBin) {
          sumR += rBuf[idx];
          sumG += gBuf[idx];
          sumB += bBuf[idx];
          matchCount++;
        }
      }
    }

    final bgR = matchCount > 0 ? (sumR ~/ matchCount) : 255;
    final bgG = matchCount > 0 ? (sumG ~/ matchCount) : 255;
    final bgB = matchCount > 0 ? (sumB ~/ matchCount) : 255;
    final meanChroma = sampleCount > 0 ? chromaSum / sampleCount : 0.0;
    final dominantRatio = sampleCount > 0 ? bestCount / sampleCount : 1.0;

    // A colorful low-uniformity photo patch with no dominant neutral background
    // is likely a false positive rather than a manga speech/narration bubble.
    final isColorfulNonBubble = meanChroma > 55.0 && dominantRatio < 0.25;
    return (r: bgR, g: bgG, b: bgB, isColorfulNonBubble: isColorfulNonBubble);
  }

  ({Uint8List mask, bool valid}) _floodFillBubbleMask({
    required Rect roiNorm,
    required Rect textBox,
    required int gw,
    required int gh,
    required Uint8List rBuf,
    required Uint8List gBuf,
    required Uint8List bBuf,
    required int bgR,
    required int bgG,
    required int bgB,
  }) {
    final mask = Uint8List(gw * gh);
    final tx0 = ((textBox.left - roiNorm.left) / roiNorm.width * gw)
        .floor()
        .clamp(0, gw - 1);
    final ty0 = ((textBox.top - roiNorm.top) / roiNorm.height * gh)
        .floor()
        .clamp(0, gh - 1);
    final tx1 = ((textBox.right - roiNorm.left) / roiNorm.width * gw)
        .ceil()
        .clamp(tx0 + 1, gw);
    final ty1 = ((textBox.bottom - roiNorm.top) / roiNorm.height * gh)
        .ceil()
        .clamp(ty0 + 1, gh);

    const tolerance = 48;
    bool matchesBg(int idx) =>
        (rBuf[idx] - bgR).abs() <= tolerance &&
        (gBuf[idx] - bgG).abs() <= tolerance &&
        (bBuf[idx] - bgB).abs() <= tolerance;

    final queue = Int32List(gw * gh);
    var head = 0;
    var tail = 0;

    // Seed from background-colored pixels inside the textBox.
    for (var y = ty0; y < ty1; y++) {
      final row = y * gw;
      for (var x = tx0; x < tx1; x++) {
        final idx = row + x;
        if (mask[idx] == 0 && matchesBg(idx)) {
          mask[idx] = 1;
          queue[tail++] = idx;
        }
      }
    }

    var filledCount = tail;
    while (head < tail) {
      final idx = queue[head++];
      final x = idx % gw;
      final y = idx ~/ gw;

      if (x > 0) {
        final n = idx - 1;
        if (mask[n] == 0 && matchesBg(n)) {
          mask[n] = 1;
          queue[tail++] = n;
          filledCount++;
        }
      }
      if (x + 1 < gw) {
        final n = idx + 1;
        if (mask[n] == 0 && matchesBg(n)) {
          mask[n] = 1;
          queue[tail++] = n;
          filledCount++;
        }
      }
      if (y > 0) {
        final n = idx - gw;
        if (mask[n] == 0 && matchesBg(n)) {
          mask[n] = 1;
          queue[tail++] = n;
          filledCount++;
        }
      }
      if (y + 1 < gh) {
        final n = idx + gw;
        if (mask[n] == 0 && matchesBg(n)) {
          mask[n] = 1;
          queue[tail++] = n;
          filledCount++;
        }
      }
    }

    // Check validity: must cover a reasonable portion of textBox and not leak
    // across nearly the entire ROI border (which indicates an open background).
    final textBoxArea = math.max(1, (tx1 - tx0) * (ty1 - ty0));
    var borderHits = 0;
    final perimeter = math.max(1, 2 * (gw + gh));
    for (var x = 0; x < gw; x++) {
      if (mask[x] != 0) {
        borderHits++;
      }
      if (mask[(gh - 1) * gw + x] != 0) {
        borderHits++;
      }
    }
    for (var y = 0; y < gh; y++) {
      if (mask[y * gw] != 0) {
        borderHits++;
      }
      if (mask[y * gw + gw - 1] != 0) {
        borderHits++;
      }
    }

    final valid =
        filledCount >= (textBoxArea * 0.25) && (borderHits / perimeter) < 0.72;
    return (mask: mask, valid: valid);
  }

  /// Fills interior holes (such as ink strokes inside the speech bubble) by
  /// flood-filling the exterior from ROI edges and inverting.
  Uint8List _fillInternalHoles(Uint8List mask, int gw, int gh) {
    final outside = Uint8List(gw * gh);
    final queue = Int32List(gw * gh);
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

    final filled = Uint8List(gw * gh);
    for (var i = 0; i < filled.length; i++) {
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
    final rx = math.max(2.0, (targetBox.width / roiNorm.width * gw) * 0.52);
    final ry = math.max(2.0, (targetBox.height / roiNorm.height * gh) * 0.52);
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

  /// Renders the cleaned ROI patch with transparent exterior and encodes as PNG.
  Uint8List _renderPatchPng({
    required img.Image sourceImage,
    required int rx0,
    required int ry0,
    required int roiW,
    required int roiH,
    required BubbleContourField field,
    required Uint8List mask,
  }) {
    final patch = img.Image(width: roiW, height: roiH, numChannels: 4);
    final gw = field.width;
    final gh = field.height;

    for (var py = 0; py < roiH; py++) {
      final gy = ((py + 0.5) * gh / roiH).floor().clamp(0, gh - 1);
      final maskRow = gy * gw;
      for (var px = 0; px < roiW; px++) {
        final gx = ((px + 0.5) * gw / roiW).floor().clamp(0, gw - 1);
        final dist = field.chamfer[maskRow + gx];
        if (mask[maskRow + gx] == 0 || dist == 0) {
          patch.setPixelRgba(px, py, 0, 0, 0, 0);
          continue;
        }
        // Soft edge feather within 2 grid pixels of the bubble boundary.
        final alpha = dist >= 6
            ? 255
            : ((dist / 6.0) * 255).round().clamp(0, 255);
        patch.setPixelRgba(px, py, field.bgR, field.bgG, field.bgB, alpha);
      }
    }

    // B5: Encode patch strictly as PNG (Dart `image` does not encode WebP).
    return Uint8List.fromList(img.encodePng(patch));
  }
}
