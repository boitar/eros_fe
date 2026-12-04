import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import '../contract/models.dart';
import '../contract/settings.dart';
import 'chamfer_field.dart';

/// Contour-aware manga typesetter supporting vertical columns, horizontal rows,
/// kinsoku (line-start forbidden punctuation), per-glyph boundary checks, and
/// shrink-to-fit down to 60% minimum scale.
class ContourTypesetter {
  const ContourTypesetter({
    this.minScale = 0.60,
    this.lineSpacingRatio = 1.18,
    this.glyphAdvanceRatio = 1.05,
  });

  /// Minimum shrink factor (60%) before triggering overflow fallback.
  final double minScale;
  final double lineSpacingRatio;
  final double glyphAdvanceRatio;

  /// Characters forbidden at the start of a new column/line (避头标点).
  static const Set<String> lineStartForbidden = {
    '。',
    '、',
    '，',
    '．',
    '！',
    '？',
    '：',
    '；',
    '…',
    '」',
    '』',
    '）',
    '】',
    '》',
    '〉',
    '〕',
    '｝',
    '～',
    '・',
    'ー',
    '—',
    '.',
    ',',
    '!',
    '?',
    ';',
    ':',
    ')',
    ']',
    '}',
  };

  /// Characters that should rotate 90° when rendered in vertical mode.
  static const Set<String> verticalRotateChars = {
    '—',
    '…',
    '「',
    '」',
    '『',
    '』',
    '（',
    '）',
    '【',
    '】',
    '《',
    '》',
    '〈',
    '〉',
    '〔',
    '〕',
    '～',
    'ー',
    '(',
    ')',
    '[',
    ']',
    '-',
    '~',
  };

  TextOrientation resolveOrientation(
    TextOrientation source,
    HorizontalTextPolicy policy,
  ) => switch (policy) {
    HorizontalTextPolicy.followSource => source,
    HorizontalTextPolicy.alwaysHorizontal => TextOrientation.horizontal,
    HorizontalTextPolicy.alwaysVertical => TextOrientation.vertical,
  };

  /// Computes normalized [GlyphPlacement]s for a single bubble.
  ///
  /// `fontSize` is normalized to full-image height (so `fontSize * imageHeight`
  /// yields pixel font size); glyph `center` is normalized to `[0, 1] x [0, 1]`.
  ({List<GlyphPlacement> glyphs, double usedFontSize, bool overflowFallback})
  typeset({
    required String text,
    required Rect textBox,
    Rect? bubbleBox,
    required BubbleContourField field,
    required TextOrientation orientation,
    required int imageWidth,
    required int imageHeight,
    double? baseFontSizeOverride,
  }) {
    final cleaned = _normalizeText(text);
    if (cleaned.isEmpty) {
      return (glyphs: const [], usedFontSize: 0, overflowFallback: false);
    }

    final safeBox = _safeBounds(textBox, bubbleBox);
    final aspect = imageWidth > 0 && imageHeight > 0
        ? imageWidth / imageHeight
        : 1.0;
    final chars = cleaned.runes.map(String.fromCharCode).toList();
    final baseFontSize =
        baseFontSizeOverride ??
        _estimateBaseFontSize(
          charCount: chars.length,
          safeBox: safeBox,
          aspect: aspect,
        );

    // Try candidate scales from 100% down to 60% in smooth steps.
    const steps = 9;
    List<GlyphPlacement>? lastAttempt;
    double lastFontSize = baseFontSize * minScale;

    for (var s = 0; s < steps; s++) {
      final t = steps == 1 ? 0.0 : s / (steps - 1);
      final scale = 1.0 - t * (1.0 - minScale);
      final fontSize = math.max(0.008, baseFontSize * scale);
      final attempt = orientation == TextOrientation.vertical
          ? _layoutVertical(
              chars: chars,
              safeBox: safeBox,
              field: field,
              fontSize: fontSize,
              aspect: aspect,
            )
          : _layoutHorizontal(
              chars: chars,
              safeBox: safeBox,
              field: field,
              fontSize: fontSize,
              aspect: aspect,
            );
      lastAttempt = attempt.glyphs;
      lastFontSize = fontSize;
      if (attempt.fitsAll &&
          _allGlyphsInBounds(
            attempt.glyphs,
            safeBox: safeBox,
            field: field,
            aspect: aspect,
          )) {
        return (
          glyphs: attempt.glyphs,
          usedFontSize: fontSize,
          overflowFallback: false,
        );
      }
    }

    // Even at 60% minimum scale, guarantee 0 out-of-bounds glyphs by clipping
    // strictly inside safeBox + contour and marking overflowFallback = true.
    final minFontSize = math.max(0.008, baseFontSize * minScale);
    final fallback = _clipToBounds(
      lastAttempt ?? const [],
      safeBox: safeBox,
      field: field,
      aspect: aspect,
    );
    return (
      glyphs: fallback,
      usedFontSize: lastFontSize.clamp(0.008, minFontSize),
      overflowFallback: true,
    );
  }

  /// Estimates a page-unified font size when [FontSizePolicy.unifyPage] is active.
  double computeUnifiedPageFontSize({
    required List<({String text, Rect textBox, Rect? bubbleBox})> bubbles,
    required int imageWidth,
    required int imageHeight,
  }) {
    if (bubbles.isEmpty) {
      return 0.024;
    }
    final aspect = imageWidth > 0 && imageHeight > 0
        ? imageWidth / imageHeight
        : 1.0;
    final sizes = <double>[];
    for (final b in bubbles) {
      final cleaned = _normalizeText(b.text);
      if (cleaned.isEmpty) {
        continue;
      }
      sizes.add(
        _estimateBaseFontSize(
          charCount: cleaned.runes.length,
          safeBox: _safeBounds(b.textBox, b.bubbleBox),
          aspect: aspect,
        ),
      );
    }
    if (sizes.isEmpty) {
      return 0.024;
    }
    sizes.sort();
    return sizes[sizes.length ~/ 2];
  }

  Rect _safeBounds(Rect textBox, Rect? bubbleBox) {
    final base = bubbleBox == null
        ? textBox
        : Rect.fromLTRB(
            math.min(textBox.left, bubbleBox.left),
            math.min(textBox.top, bubbleBox.top),
            math.max(textBox.right, bubbleBox.right),
            math.max(textBox.bottom, bubbleBox.bottom),
          );
    return Rect.fromLTRB(
      base.left.clamp(0.0, 1.0),
      base.top.clamp(0.0, 1.0),
      base.right.clamp(0.0, 1.0),
      base.bottom.clamp(0.0, 1.0),
    );
  }

  double _estimateBaseFontSize({
    required int charCount,
    required Rect safeBox,
    required double aspect,
  }) {
    final boxWInH = safeBox.width * aspect;
    final boxH = safeBox.height;
    final usableArea = math.max(1e-5, boxWInH * boxH * 0.62);
    final perCharSide = math.sqrt(
      usableArea /
          math.max(1, charCount * lineSpacingRatio * glyphAdvanceRatio),
    );
    final maxAllowed = math.min(boxWInH, boxH) * 0.55;
    final upper = math.max(0.012, math.min(0.11, maxAllowed));
    return perCharSide.clamp(0.012, upper);
  }

  ({List<GlyphPlacement> glyphs, bool fitsAll}) _layoutVertical({
    required List<String> chars,
    required Rect safeBox,
    required BubbleContourField field,
    required double fontSize,
    required double aspect,
  }) {
    final glyphW = fontSize / aspect;
    final glyphH = fontSize;
    final colStepX = glyphW * lineSpacingRatio;
    final rowStepY = glyphH * glyphAdvanceRatio;

    if (colStepX <= 0 || rowStepY <= 0) {
      return (glyphs: const [], fitsAll: false);
    }

    // Determine usable column x-coordinates (right-to-left for vertical manga).
    final maxCols = math.max(
      1,
      ((safeBox.width - glyphW) / colStepX).floor() + 1,
    );

    // Split characters into columns honoring contour vertical spans and kinsoku.
    final columns = <List<String>>[];
    final colCenterXs = <double>[];
    final colSpans = <(double, double)>[];

    var cursor = 0;
    // Try placing columns centered around the safeBox center; expand outward
    // by first estimating how many columns we need.
    final avgCap = math.max(
      1,
      ((safeBox.height - glyphH) / rowStepY).floor() + 1,
    );
    final estCols = ((chars.length + avgCap - 1) ~/ avgCap).clamp(1, maxCols);

    for (var colCount = estCols; colCount <= maxCols; colCount++) {
      columns.clear();
      colCenterXs.clear();
      colSpans.clear();
      cursor = 0;

      final totalWidth = (colCount - 1) * colStepX + glyphW;
      final rightMostX = safeBox.center.dx + totalWidth / 2 - glyphW / 2;

      var validColumns = true;
      for (var c = 0; c < colCount && cursor < chars.length; c++) {
        final cx = rightMostX - c * colStepX;
        if (cx - glyphW * 0.5 < safeBox.left - 1e-6 ||
            cx + glyphW * 0.5 > safeBox.right + 1e-6) {
          validColumns = false;
          break;
        }
        final contourSpan = field.verticalSpanAt(cx, marginPx: 1.5);
        final top = math.max(
          safeBox.top,
          contourSpan == null ? safeBox.top : contourSpan.$1,
        );
        final bottom = math.min(
          safeBox.bottom,
          contourSpan == null ? safeBox.bottom : contourSpan.$2,
        );
        final availH = bottom - top;
        final cap = availH < glyphH
            ? 0
            : ((availH - glyphH) / rowStepY).floor() + 1;
        if (cap <= 0) {
          continue;
        }
        final take = _takeLineWithKinsoku(chars, cursor, cap);
        if (take <= 0) {
          continue;
        }
        columns.add(chars.sublist(cursor, cursor + take));
        colCenterXs.add(cx);
        colSpans.add((top, bottom));
        cursor += take;
      }

      if (validColumns && cursor >= chars.length) {
        break;
      }
    }

    final glyphs = <GlyphPlacement>[];
    for (var i = 0; i < columns.length; i++) {
      final col = columns[i];
      final cx = colCenterXs[i];
      final (top, bottom) = colSpans[i];
      final colHeight = (col.length - 1) * rowStepY + glyphH;
      final startY =
          top + math.max(0.0, (bottom - top - colHeight) / 2) + glyphH / 2;
      for (var r = 0; r < col.length; r++) {
        final ch = col[r];
        final cy = startY + r * rowStepY;
        glyphs.add(
          GlyphPlacement(
            ch,
            Offset(cx, cy),
            fontSize,
            rotate90: verticalRotateChars.contains(ch),
          ),
        );
      }
    }

    return (glyphs: glyphs, fitsAll: cursor >= chars.length);
  }

  ({List<GlyphPlacement> glyphs, bool fitsAll}) _layoutHorizontal({
    required List<String> chars,
    required Rect safeBox,
    required BubbleContourField field,
    required double fontSize,
    required double aspect,
  }) {
    final glyphW = fontSize / aspect;
    final glyphH = fontSize;
    final charStepX = glyphW * glyphAdvanceRatio;
    final rowStepY = glyphH * lineSpacingRatio;

    if (charStepX <= 0 || rowStepY <= 0) {
      return (glyphs: const [], fitsAll: false);
    }

    final maxRows = math.max(
      1,
      ((safeBox.height - glyphH) / rowStepY).floor() + 1,
    );
    final avgCap = math.max(
      1,
      ((safeBox.width - glyphW) / charStepX).floor() + 1,
    );
    final estRows = ((chars.length + avgCap - 1) ~/ avgCap).clamp(1, maxRows);

    final lines = <List<String>>[];
    final lineCenterYs = <double>[];
    final lineSpans = <(double, double)>[];
    var cursor = 0;

    for (var rowCount = estRows; rowCount <= maxRows; rowCount++) {
      lines.clear();
      lineCenterYs.clear();
      lineSpans.clear();
      cursor = 0;

      final totalH = (rowCount - 1) * rowStepY + glyphH;
      final topMostY = safeBox.center.dy - totalH / 2 + glyphH / 2;

      var validRows = true;
      for (var r = 0; r < rowCount && cursor < chars.length; r++) {
        final cy = topMostY + r * rowStepY;
        if (cy - glyphH * 0.5 < safeBox.top - 1e-6 ||
            cy + glyphH * 0.5 > safeBox.bottom + 1e-6) {
          validRows = false;
          break;
        }
        final contourSpan = field.horizontalSpanAt(cy, marginPx: 1.5);
        final left = math.max(
          safeBox.left,
          contourSpan == null ? safeBox.left : contourSpan.$1,
        );
        final right = math.min(
          safeBox.right,
          contourSpan == null ? safeBox.right : contourSpan.$2,
        );
        final availW = right - left;
        final cap = availW < glyphW
            ? 0
            : ((availW - glyphW) / charStepX).floor() + 1;
        if (cap <= 0) {
          continue;
        }
        final take = _takeLineWithKinsoku(chars, cursor, cap);
        if (take <= 0) {
          continue;
        }
        lines.add(chars.sublist(cursor, cursor + take));
        lineCenterYs.add(cy);
        lineSpans.add((left, right));
        cursor += take;
      }

      if (validRows && cursor >= chars.length) {
        break;
      }
    }

    final glyphs = <GlyphPlacement>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final cy = lineCenterYs[i];
      final (left, right) = lineSpans[i];
      final lineW = (line.length - 1) * charStepX + glyphW;
      final startX =
          left + math.max(0.0, (right - left - lineW) / 2) + glyphW / 2;
      for (var c = 0; c < line.length; c++) {
        final cx = startX + c * charStepX;
        glyphs.add(GlyphPlacement(line[c], Offset(cx, cy), fontSize));
      }
    }

    return (glyphs: glyphs, fitsAll: cursor >= chars.length);
  }

  /// Takes up to [cap] characters starting at [start], preventing the next line
  /// from starting with a kinsoku (line-start forbidden) punctuation character.
  int _takeLineWithKinsoku(List<String> chars, int start, int cap) {
    final remaining = chars.length - start;
    if (remaining <= cap) {
      return remaining;
    }
    var take = cap;
    // If the first character of the next line is forbidden at line-start,
    // pull back one character so that character moves to the next line with
    // a non-punctuation leader (provided current line still has >= 1 char).
    while (take > 1 && lineStartForbidden.contains(chars[start + take])) {
      take--;
    }
    return take;
  }

  bool _allGlyphsInBounds(
    List<GlyphPlacement> glyphs, {
    required Rect safeBox,
    required BubbleContourField field,
    required double aspect,
  }) {
    for (final g in glyphs) {
      if (!_glyphInBounds(g, safeBox: safeBox, field: field, aspect: aspect)) {
        return false;
      }
    }
    return true;
  }

  bool _glyphInBounds(
    GlyphPlacement glyph, {
    required Rect safeBox,
    required BubbleContourField field,
    required double aspect,
  }) {
    final halfW = (glyph.fontSize / aspect) * 0.5;
    final halfH = glyph.fontSize * 0.5;
    const eps = 1e-4;
    if (glyph.center.dx - halfW < safeBox.left - eps ||
        glyph.center.dx + halfW > safeBox.right + eps ||
        glyph.center.dy - halfH < safeBox.top - eps ||
        glyph.center.dy + halfH > safeBox.bottom + eps) {
      return false;
    }
    return field.containsNormBox(
      glyph.center.dx,
      glyph.center.dy,
      halfW,
      halfH,
    );
  }

  List<GlyphPlacement> _clipToBounds(
    List<GlyphPlacement> glyphs, {
    required Rect safeBox,
    required BubbleContourField field,
    required double aspect,
  }) {
    final kept = <GlyphPlacement>[];
    for (final g in glyphs) {
      if (_glyphInBounds(g, safeBox: safeBox, field: field, aspect: aspect)) {
        kept.add(g);
      }
    }
    return kept;
  }

  String _normalizeText(String text) => text
      .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
      .replaceAll(RegExp(r' {2,}'), ' ')
      .trim();
}
