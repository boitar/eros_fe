import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import '../contract/models.dart';
import '../contract/settings.dart';
import 'chamfer_field.dart';

/// v0.7-aligned contour-aware manga typesetter supporting:
/// - Punctuation normalization (`..`/`...` -> `…`, `....+` -> `……`, halfwidth
///   CJK punctuation -> fullwidth)
/// - Unicode vertical punctuation forms (`VMAP`, without double `rotate90`)
/// - Tate-chu-yoko (`isTcy`) for 1-3 digit numbers & paired `!?`/`?!`/`!!`
/// - Balanced column splitting (eliminating single-character orphan columns)
/// - Shared top-line alignment (`blockTop`) yielding gracefully to oval arcs
/// - Hanging kinsoku punctuation with contour overflow fallback down to 60%
/// - Source em-size & stroke-thickness (`q`) font-weight calibration
class ContourTypesetter {
  const ContourTypesetter({
    this.minScale = 0.60,
    this.lineSpacingRatio = 1.36,
    this.glyphAdvanceRatio = 1.04,
  });

  /// Minimum shrink factor (60%) before triggering overflow fallback.
  final double minScale;
  final double lineSpacingRatio;
  final double glyphAdvanceRatio;

  /// Unicode vertical presentation forms matching v0.7 `measure.js:3`.
  /// Characters mapped through this table MUST NOT also set `rotate90: true`.
  static const Map<String, String> verticalPunctuationMap = {
    '，': '︐',
    '、': '︑',
    '。': '︒',
    '：': '︓',
    '；': '︔',
    '！': '︕',
    '？': '︖',
    '「': '﹁',
    '」': '﹂',
    '『': '﹃',
    '』': '﹄',
    '“': '﹃',
    '”': '﹄',
    '…': '︙',
    '—': '︱',
    'ー': '丨',
    '（': '︵',
    '）': '︶',
  };

  /// Characters forbidden at the start of a new column/line (避头标点),
  /// covering both raw and vertical-presentation forms.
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
    '”',
    '’',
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
    '︐',
    '︑',
    '︒',
    '︓',
    '︔',
    '︕',
    '︖',
    '﹂',
    '﹄',
    '︙',
    '︱',
    '丨',
    '︶',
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

  /// Residual punctuation/brackets not covered by [verticalPunctuationMap]
  /// that still require 90° clockwise rotation in vertical mode.
  static const Set<String> verticalRotateChars = {
    '【',
    '】',
    '《',
    '》',
    '〈',
    '〉',
    '〔',
    '〕',
    '～',
    '[',
    ']',
    '-',
    '~',
  };

  static final RegExp _cjkDetectPattern = RegExp(
    r'[\u3040-\u30ff\u3400-\u9fff\uf900-\ufaff]',
  );
  static final RegExp _asciiDigitPattern = RegExp(r'^[0-9]$');

  TextOrientation resolveOrientation(
    TextOrientation source,
    HorizontalTextPolicy policy,
  ) => switch (policy) {
    HorizontalTextPolicy.followSource => source,
    HorizontalTextPolicy.alwaysHorizontal => TextOrientation.horizontal,
    HorizontalTextPolicy.alwaysVertical => TextOrientation.vertical,
  };

  /// Normalizes manga punctuation before typesetting:
  /// - 4+ consecutive `.` / `・` -> `……`
  /// - 2-3 consecutive `.` / `・` -> `…`
  /// - Halfwidth `, ; : ! ? ( )` in CJK context -> fullwidth equivalents
  static String normalizeMangaText(String text) {
    var s = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\t', ' ')
        .replaceAll(RegExp(r' {2,}'), ' ');
    final lines = s
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return '';
    }
    s = lines.join('\n');

    // Normalize repeated dots / nakaguro into proper manga ellipses.
    s = s.replaceAll(RegExp(r'(?:[.・]\s*){4,}'), '……');
    s = s.replaceAll(RegExp(r'(?:[.・]\s*){2,3}'), '…');
    // Collapse stray spaces around ellipses.
    s = s.replaceAll(RegExp(r' *… *'), '…');

    if (_cjkDetectPattern.hasMatch(s)) {
      // Convert halfwidth punctuation to fullwidth (avoid breaking decimal
      // numbers like `3.5` or thousands separators like `1,000`).
      s = s.replaceAllMapped(RegExp(r'(?<![0-9]),|,(?![0-9])'), (_) => '，');
      s = s
          .replaceAll(';', '；')
          .replaceAll(':', '：')
          .replaceAll('!', '！')
          .replaceAll('?', '？')
          .replaceAll('(', '（')
          .replaceAll(')', '）');
    }
    return s.trim();
  }

  /// Maps measured stroke-thickness ratio `q = stroke / colW` to a natural
  /// CSS-style font weight (`400`..`700`) matching the original comic lettering.
  static int calibrateFontWeight(double? strokeRatioQ) {
    if (strokeRatioQ == null || strokeRatioQ <= 0) {
      return 500;
    }
    if (strokeRatioQ <= 0.115) {
      return 400;
    }
    if (strokeRatioQ <= 0.165) {
      return 500;
    }
    if (strokeRatioQ <= 0.215) {
      return 600;
    }
    return 700;
  }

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
    final cleaned = normalizeMangaText(text);
    if (cleaned.isEmpty) {
      return (glyphs: const [], usedFontSize: 0, overflowFallback: false);
    }

    final safeBox = _safeBounds(textBox, bubbleBox);
    final aspect = imageWidth > 0 && imageHeight > 0
        ? imageWidth / imageHeight
        : 1.0;
    final fontWeight = calibrateFontWeight(field.strokeRatioQ);

    final segments = cleaned
        .split('\n')
        .map(
          (line) => orientation == TextOrientation.vertical
              ? _tokenizeVerticalCells(line)
              : _tokenizeHorizontalCells(line),
        )
        .where((seg) => seg.isNotEmpty)
        .toList();
    if (segments.isEmpty) {
      return (glyphs: const [], usedFontSize: 0, overflowFallback: false);
    }

    final totalCells = segments.fold<int>(0, (acc, s) => acc + s.length);
    final baseFontSize =
        baseFontSizeOverride ??
        _resolveBaseFontSize(
          cellCount: totalCells,
          safeBox: safeBox,
          field: field,
          aspect: aspect,
        );
    final minFontSize = math.max(0.008, baseFontSize * minScale);

    List<GlyphPlacement>? lastAttempt;
    var lastFontSize = minFontSize;

    // Smoothly step down from 100% to 60% (`em *= 0.95`, app.js:224).
    var em = baseFontSize;
    for (var step = 0; step < 14; step++) {
      final fontSize = math.max(0.008, em);
      final attempt = orientation == TextOrientation.vertical
          ? _layoutVerticalContour(
              segments: segments,
              safeBox: safeBox,
              field: field,
              fontSize: fontSize,
              aspect: aspect,
              fontWeight: fontWeight,
            )
          : _layoutHorizontalContour(
              segments: segments,
              safeBox: safeBox,
              field: field,
              fontSize: fontSize,
              aspect: aspect,
              fontWeight: fontWeight,
            );
      if (attempt.glyphs.isNotEmpty) {
        lastAttempt = attempt.glyphs;
        lastFontSize = fontSize;
      }
      if (attempt.fitsAll &&
          attempt.glyphs.isNotEmpty &&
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
      if (em <= minFontSize + 1e-6) {
        break;
      }
      em = math.max(minFontSize, em * 0.95);
    }

    // Even at 60% minimum scale, guarantee 0 out-of-bounds glyphs by clipping
    // strictly inside safeBox + contour and marking overflowFallback = true.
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
  ///
  /// When real source `em` measurements exist on the page, uses their median
  /// directly (scaled by `0.96`, matching `app.js:196`) ahead of geometric
  /// area estimates.
  double computeUnifiedPageFontSize({
    required List<({String text, Rect textBox, Rect? bubbleBox})> bubbles,
    required int imageWidth,
    required int imageHeight,
    List<BubbleContourField>? fields,
  }) {
    if (bubbles.isEmpty) {
      return 0.024;
    }
    if (fields != null && fields.isNotEmpty) {
      final measured = <double>[
        for (final f in fields)
          if (!f.falsePositive && f.sourceEmNorm != null && f.sourceEmNorm! > 0)
            (f.sourceEmNorm! * 0.96).clamp(0.011, 0.075),
      ];
      if (measured.isNotEmpty) {
        measured.sort();
        return measured[measured.length ~/ 2];
      }
    }
    final aspect = imageWidth > 0 && imageHeight > 0
        ? imageWidth / imageHeight
        : 1.0;
    final sizes = <double>[];
    for (var i = 0; i < bubbles.length; i++) {
      final b = bubbles[i];
      final cleaned = normalizeMangaText(b.text);
      if (cleaned.isEmpty) {
        continue;
      }
      final safeBox = _safeBounds(b.textBox, b.bubbleBox);
      final field = (fields != null && i < fields.length) ? fields[i] : null;
      final cellCount = _tokenizeVerticalCells(cleaned.replaceAll('\n', ''))
          .length;
      sizes.add(
        field != null
            ? _resolveBaseFontSize(
                cellCount: cellCount,
                safeBox: safeBox,
                field: field,
                aspect: aspect,
              )
            : _estimateGeometricBaseFontSize(
                cellCount: cellCount,
                safeBox: safeBox,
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

  double _resolveBaseFontSize({
    required int cellCount,
    required Rect safeBox,
    required BubbleContourField field,
    required double aspect,
  }) {
    final srcEm = field.sourceEmNorm;
    if (srcEm == null || srcEm <= 0) {
      return _estimateGeometricBaseFontSize(
        cellCount: cellCount,
        safeBox: safeBox,
        aspect: aspect,
      );
    }
    // Use measured original `srcEm * 0.96` (`app.js:196`) directly as the
    // starting target size and ONLY shrink downward if the text cannot fit;
    // never inflate short phrases to fill spare bubble whitespace.
    final boxWInH = safeBox.width * aspect;
    final boxH = safeBox.height;
    final upper = math.max(
      0.014,
      math.min(0.078, math.min(boxWInH, boxH) * 0.72),
    );
    return (srcEm * 0.96).clamp(0.011, upper);
  }

  double _estimateGeometricBaseFontSize({
    required int cellCount,
    required Rect safeBox,
    required double aspect,
  }) {
    final boxWInH = safeBox.width * aspect;
    final boxH = safeBox.height;
    final usableArea = math.max(1e-5, boxWInH * boxH * 0.52);
    final perCharSide = math.sqrt(
      usableArea /
          math.max(1, cellCount * lineSpacingRatio * glyphAdvanceRatio),
    );
    final maxAllowed = math.min(boxWInH, boxH) * 0.44;
    // Allow larger normalized sizes on cropped close-up canvases (e.g. 560x280
    // settings preview card where a single bubble spans 75% of canvas height).
    final upper = math.max(0.014, math.min(0.095, maxAllowed));
    return perCharSide.clamp(0.013, upper);
  }

  /// Tokenizes a vertical paragraph into glyph cells:
  /// - 1-3 consecutive ASCII digits -> single `isTcy: true` cell (`app.js:150`)
  /// - Paired exclamation/question marks (`！？`, `？！`, `！！`, `？？`) ->
  ///   single `isTcy: true` cell
  /// - Other characters mapped via [verticalPunctuationMap] (`rotate90: false`)
  ///   or [verticalRotateChars] (`rotate90: true`).
  static List<_LayoutCell> _tokenizeVerticalCells(String line) {
    final runes = line.runes.map(String.fromCharCode).toList();
    final out = <_LayoutCell>[];
    var i = 0;
    while (i < runes.length) {
      final ch = runes[i];

      // 1-3 consecutive ASCII digits -> tate-chu-yoko (only when run <= 3).
      if (_asciiDigitPattern.hasMatch(ch)) {
        var j = i;
        while (j < runes.length && _asciiDigitPattern.hasMatch(runes[j])) {
          j++;
        }
        final runLen = j - i;
        if (runLen <= 3) {
          final token = runes.sublist(i, j).join();
          out.add(
            _LayoutCell(
              display: token,
              raw: token,
              isTcy: runLen >= 2,
              rotate90: false,
            ),
          );
          i = j;
          continue;
        }
        // 4+ digits (e.g. a year): render digit-by-digit vertically.
        for (var k = i; k < j; k++) {
          out.add(
            _LayoutCell(
              display: runes[k],
              raw: runes[k],
              isTcy: false,
              rotate90: false,
            ),
          );
        }
        i = j;
        continue;
      }

      // Paired `！？` / `？！` / `！！` / `？？` -> compact horizontal tate-chu-yoko
      // pair rendered with proportional ASCII `!?`/`?!`/`!!`/`??` so both marks
      // sit snugly side-by-side inside a single vertical em cell.
      if ((ch == '！' || ch == '？') &&
          i + 1 < runes.length &&
          (runes[i + 1] == '！' || runes[i + 1] == '？') &&
          (i + 2 >= runes.length ||
              (runes[i + 2] != '！' && runes[i + 2] != '？'))) {
        final rawPair = '$ch${runes[i + 1]}';
        final compactPair = rawPair.replaceAll('！', '!').replaceAll('？', '?');
        out.add(
          _LayoutCell(
            display: compactPair,
            raw: rawPair,
            isTcy: true,
            rotate90: false,
            isNoStart: true,
          ),
        );
        i += 2;
        continue;
      }

      final mapped = verticalPunctuationMap[ch];
      if (mapped != null) {
        out.add(
          _LayoutCell(
            display: mapped,
            raw: ch,
            isTcy: false,
            rotate90: false,
            isNoStart:
                lineStartForbidden.contains(mapped) ||
                lineStartForbidden.contains(ch),
          ),
        );
      } else {
        out.add(
          _LayoutCell(
            display: ch,
            raw: ch,
            isTcy: false,
            rotate90: verticalRotateChars.contains(ch),
            isNoStart: lineStartForbidden.contains(ch),
          ),
        );
      }
      i++;
    }
    return out;
  }

  static List<_LayoutCell> _tokenizeHorizontalCells(String line) {
    final out = <_LayoutCell>[];
    for (final rune in line.runes) {
      final ch = String.fromCharCode(rune);
      out.add(
        _LayoutCell(
          display: ch,
          raw: ch,
          isTcy: false,
          rotate90: false,
          isNoStart: lineStartForbidden.contains(ch),
        ),
      );
    }
    return out;
  }

  /// Splits [segments] into columns with per-column capacities [caps], hanging
  /// line-start forbidden punctuation onto the end of the preceding column
  /// (`app.js:181-192`).
  static List<List<_LayoutCell>>? _layoutColsWithHangingKinsoku(
    List<List<_LayoutCell>> segments,
    List<int> caps,
  ) {
    final cols = <List<_LayoutCell>>[];
    var c = 0;
    for (final seg in segments) {
      var i = 0;
      while (i < seg.length) {
        if (c >= caps.length) {
          return null;
        }
        final cap = caps[c];
        if (cap < 1) {
          return null;
        }
        final end = math.min(seg.length, i + cap);
        final part = <_LayoutCell>[...seg.sublist(i, end)];
        i = end;
        // Hang forbidden line-start punctuation at the end of this column
        // (overflow check catches cases where hanging pushes past the arc).
        while (i < seg.length && seg[i].isNoStart) {
          part.add(seg[i]);
          i++;
        }
        cols.add(part);
        c++;
      }
    }
    return cols;
  }

  ({List<GlyphPlacement> glyphs, bool fitsAll}) _layoutVerticalContour({
    required List<List<_LayoutCell>> segments,
    required Rect safeBox,
    required BubbleContourField field,
    required double fontSize,
    required double aspect,
    required int fontWeight,
  }) {
    final glyphW = fontSize / aspect;
    final glyphH = fontSize;
    final adv = glyphH * glyphAdvanceRatio;
    final halfW = glyphW * 0.44;

    final double pitchH;
    if (field.sourceColumnCount > 1 &&
        field.sourceColPitchNorm != null &&
        field.sourceEmNorm != null &&
        field.sourceEmNorm! > 0) {
      final ratio = field.sourceColPitchNorm! / field.sourceEmNorm!;
      pitchH = (fontSize * ratio).clamp(fontSize * 1.22, fontSize * 1.62);
    } else {
      pitchH = fontSize * lineSpacingRatio;
    }
    final pitchX = pitchH / aspect;
    if (pitchX <= 0 || adv <= 0) {
      return (glyphs: const [], fitsAll: false);
    }

    // Contour margin in grid pixels (`app.js:199`: `max(2.5, em*0.22)` scaled
    // to grid resolution) so glyphs keep clean breathing room from black borders.
    final gridScaleY = field.roiNorm.height > 0
        ? field.height / field.roiNorm.height
        : 0.0;
    final mg = math.max(2.5, (fontSize * gridScaleY * 0.28).clamp(2.5, 10.0));
    final halfWGrid =
        halfW *
        (field.roiNorm.width > 0 ? field.width / field.roiNorm.width : 0.0);

    // Locate typographic center `(xc, yc)` inside contour (app.js:204-205).
    var xc = safeBox.center.dx;
    var yc = safeBox.center.dy;
    final h0 = field.horizontalSpanAt(
      yc,
      marginPx: mg + halfWGrid * 0.5,
      seedXNorm: xc,
    );
    if (h0 != null) {
      final l = math.max(safeBox.left, h0.$1);
      final r = math.min(safeBox.right, h0.$2);
      if (r > l) {
        xc = (l + r) * 0.5;
      }
    }
    final v0 = field.verticalSpanAt(
      xc,
      marginPx: mg,
      halfWidthNorm: halfW,
      seedYNorm: yc,
    );
    if (v0 != null) {
      final t = math.max(safeBox.top, v0.$1);
      final b = math.min(safeBox.bottom, v0.$2);
      if (b > t) {
        yc = (t + b) * 0.5;
      }
    }
    final h1 = field.horizontalSpanAt(
      yc,
      marginPx: mg + halfWGrid * 0.5,
      seedXNorm: xc,
    );
    if (h1 != null) {
      final l = math.max(safeBox.left, h1.$1);
      final r = math.min(safeBox.right, h1.$2);
      if (r > l) {
        xc = (l + r) * 0.5;
      }
    }

    List<GlyphPlacement>? bestPartial;

    for (var n = 1; n <= 14; n++) {
      final totalSpanX = (n - 1) * pitchX;
      final xs = <double>[
        for (var j = 0; j < n; j++) xc + totalSpanX * 0.5 - j * pitchX,
      ];

      final runs = <(double, double)>[];
      var validN = true;
      for (final x in xs) {
        if (x - glyphW * 0.5 < safeBox.left - 1e-5 ||
            x + glyphW * 0.5 > safeBox.right + 1e-5) {
          validN = false;
          break;
        }
        final span = field.verticalSpanAt(
          x,
          marginPx: mg,
          halfWidthNorm: halfW,
          seedYNorm: yc,
        );
        if (span == null) {
          validN = false;
          break;
        }
        final top = math.max(safeBox.top, span.$1);
        final bot = math.min(safeBox.bottom, span.$2);
        if (bot - top < glyphH * 0.92) {
          validN = false;
          break;
        }
        runs.add((top, bot));
      }
      if (!validN) {
        if (n > 1) {
          break;
        }
        continue;
      }

      final caps = <int>[
        for (final r in runs)
          math.max(0, ((r.$2 - r.$1 - glyphH + adv) / adv).floor()),
      ];
      var cols = _layoutColsWithHangingKinsoku(segments, caps);
      if (cols == null) {
        continue;
      }

      // Balance column lengths without increasing column count (`app.js:212`):
      // eliminates ugly single-character orphan columns.
      final maxLen0 = cols.fold<int>(
        0,
        (acc, col) => math.max(acc, col.length),
      );
      for (var lim = maxLen0 - 1; lim >= 1; lim--) {
        final capped = <int>[for (final c in caps) math.min(c, lim)];
        final balanced = _layoutColsWithHangingKinsoku(segments, capped);
        if (balanced == null || balanced.length > cols!.length) {
          break;
        }
        cols = balanced;
      }

      // Shared top-line alignment (`app.js:214-219`): center the longest column
      // within its run to determine `blockTop`, then align other columns to
      // `blockTop` unless pushed down/up by the curved bubble contour.
      var longestIdx = 0;
      var longestCells = 0;
      for (var j = 0; j < cols!.length; j++) {
        if (cols[j].length > longestCells) {
          longestCells = cols[j].length;
          longestIdx = j;
        }
      }
      final lMax = longestCells * adv;
      final rm = runs[longestIdx];
      final padHalf = (adv - glyphH) * 0.5;
      final blockTop = _clampRange(
        (rm.$1 + rm.$2) * 0.5 - lMax * 0.5,
        rm.$1 - padHalf,
        rm.$2 - lMax + padHalf,
      );

      // Recenter if fewer columns were used than `n`.
      final usedN = cols.length;
      final usedXs = usedN == n
          ? xs
          : <double>[
              for (var j = 0; j < usedN; j++)
                xc + (usedN - 1) * pitchX * 0.5 - j * pitchX,
            ];
      final usedRuns = usedN == n
          ? runs
          : <(double, double)?>[
              for (final x in usedXs)
                field.verticalSpanAt(
                  x,
                  marginPx: mg,
                  halfWidthNorm: halfW,
                  seedYNorm: yc,
                ),
            ].map((s) => s ?? (safeBox.top, safeBox.bottom)).toList();

      final glyphs = <GlyphPlacement>[];
      for (var j = 0; j < usedN; j++) {
        final col = cols[j];
        final r = usedRuns[j];
        final rTop = math.max(safeBox.top, r.$1);
        final rBot = math.min(safeBox.bottom, r.$2);
        final colL = col.length * adv;
        final colTop = _clampRange(
          blockTop,
          rTop - padHalf,
          rBot - colL + padHalf,
        );
        for (var i = 0; i < col.length; i++) {
          final cell = col[i];
          glyphs.add(
            GlyphPlacement(
              cell.display,
              Offset(usedXs[j], colTop + (i + 0.5) * adv),
              fontSize,
              rotate90: cell.rotate90,
              isTcy: cell.isTcy,
              fontWeight: fontWeight,
            ),
          );
        }
      }

      bestPartial = glyphs;
      // Check hanging kinsoku / edge bounds (`app.js:220`): require clean
      // distance from curved black borders; if any glyph touches the margin,
      // try `n + 1` columns or smoothly shrink font size.
      if (_allGlyphsInBounds(
        glyphs,
        safeBox: safeBox,
        field: field,
        aspect: aspect,
        minDistGridPx: math.max(1.8, mg * 0.65),
      )) {
        return (glyphs: glyphs, fitsAll: true);
      }
    }

    if (bestPartial != null) {
      return (glyphs: bestPartial, fitsAll: false);
    }

    // Fallback: simple grid inside safeBox so caller can clip/shrink cleanly.
    return _layoutVerticalSimpleFallback(
      segments: segments,
      safeBox: safeBox,
      fontSize: fontSize,
      aspect: aspect,
      fontWeight: fontWeight,
    );
  }

  ({List<GlyphPlacement> glyphs, bool fitsAll}) _layoutVerticalSimpleFallback({
    required List<List<_LayoutCell>> segments,
    required Rect safeBox,
    required double fontSize,
    required double aspect,
    required int fontWeight,
  }) {
    final glyphW = fontSize / aspect;
    final glyphH = fontSize;
    final adv = glyphH * glyphAdvanceRatio;
    final pitchX = (fontSize * lineSpacingRatio) / aspect;
    final maxCols = math.max(
      1,
      ((safeBox.width - glyphW) / pitchX).floor() + 1,
    );
    final cap = math.max(1, ((safeBox.height - glyphH) / adv).floor() + 1);
    final flat = <_LayoutCell>[for (final s in segments) ...s];
    final cols = <List<_LayoutCell>>[];
    var i = 0;
    while (i < flat.length && cols.length < maxCols) {
      final end = math.min(flat.length, i + cap);
      cols.add(flat.sublist(i, end));
      i = end;
    }
    final glyphs = <GlyphPlacement>[];
    final totalW = (cols.length - 1) * pitchX;
    for (var j = 0; j < cols.length; j++) {
      final col = cols[j];
      final cx = safeBox.center.dx + totalW * 0.5 - j * pitchX;
      final colH = col.length * adv;
      final top = safeBox.center.dy - colH * 0.5;
      for (var r = 0; r < col.length; r++) {
        final cell = col[r];
        glyphs.add(
          GlyphPlacement(
            cell.display,
            Offset(cx, top + (r + 0.5) * adv),
            fontSize,
            rotate90: cell.rotate90,
            isTcy: cell.isTcy,
            fontWeight: fontWeight,
          ),
        );
      }
    }
    return (glyphs: glyphs, fitsAll: i >= flat.length);
  }

  ({List<GlyphPlacement> glyphs, bool fitsAll}) _layoutHorizontalContour({
    required List<List<_LayoutCell>> segments,
    required Rect safeBox,
    required BubbleContourField field,
    required double fontSize,
    required double aspect,
    required int fontWeight,
  }) {
    final glyphW = fontSize / aspect;
    final glyphH = fontSize;
    final charStepX = glyphW * glyphAdvanceRatio;
    final rowStepY = glyphH * 1.24;

    if (charStepX <= 0 || rowStepY <= 0) {
      return (glyphs: const [], fitsAll: false);
    }

    final maxRows = math.max(
      1,
      ((safeBox.height - glyphH) / rowStepY).floor() + 1,
    );

    List<GlyphPlacement>? bestPartial;
    for (var rowCount = 1; rowCount <= maxRows; rowCount++) {
      final totalH = (rowCount - 1) * rowStepY + glyphH;
      final topMostY = safeBox.center.dy - totalH * 0.5 + glyphH * 0.5;
      final ys = <double>[
        for (var r = 0; r < rowCount; r++) topMostY + r * rowStepY,
      ];

      final spans = <(double, double)>[];
      var validRows = true;
      for (final cy in ys) {
        if (cy - glyphH * 0.5 < safeBox.top - 1e-5 ||
            cy + glyphH * 0.5 > safeBox.bottom + 1e-5) {
          validRows = false;
          break;
        }
        final contourSpan = field.horizontalSpanAt(
          cy,
          marginPx: 1.5,
          seedXNorm: safeBox.center.dx,
        );
        final left = math.max(
          safeBox.left,
          contourSpan == null ? safeBox.left : contourSpan.$1,
        );
        final right = math.min(
          safeBox.right,
          contourSpan == null ? safeBox.right : contourSpan.$2,
        );
        if (right - left < glyphW * 0.92) {
          validRows = false;
          break;
        }
        spans.add((left, right));
      }
      if (!validRows) {
        if (rowCount > 1) {
          break;
        }
        continue;
      }

      final caps = <int>[
        for (final s in spans)
          math.max(0, ((s.$2 - s.$1 - glyphW + charStepX) / charStepX).floor()),
      ];
      var lines = _layoutColsWithHangingKinsoku(segments, caps);
      if (lines == null) {
        continue;
      }

      // Balance horizontal line lengths without adding rows.
      final maxLen0 = lines.fold<int>(0, (acc, l) => math.max(acc, l.length));
      for (var lim = maxLen0 - 1; lim >= 1; lim--) {
        final capped = <int>[for (final c in caps) math.min(c, lim)];
        final balanced = _layoutColsWithHangingKinsoku(segments, capped);
        if (balanced == null || balanced.length > lines!.length) {
          break;
        }
        lines = balanced;
      }

      final usedRows = lines!.length;
      final usedTotalH = (usedRows - 1) * rowStepY + glyphH;
      final usedTopY = safeBox.center.dy - usedTotalH * 0.5 + glyphH * 0.5;
      final glyphs = <GlyphPlacement>[];
      for (var r = 0; r < usedRows; r++) {
        final line = lines[r];
        final cy = usedRows == rowCount ? ys[r] : usedTopY + r * rowStepY;
        final (left, right) = usedRows == rowCount
            ? spans[r]
            : (safeBox.left, safeBox.right);
        final lineW = (line.length - 1) * charStepX + glyphW;
        final startX =
            left + math.max(0.0, (right - left - lineW) * 0.5) + glyphW * 0.5;
        for (var c = 0; c < line.length; c++) {
          glyphs.add(
            GlyphPlacement(
              line[c].display,
              Offset(startX + c * charStepX, cy),
              fontSize,
              fontWeight: fontWeight,
            ),
          );
        }
      }

      bestPartial = glyphs;
      if (_allGlyphsInBounds(
        glyphs,
        safeBox: safeBox,
        field: field,
        aspect: aspect,
      )) {
        return (glyphs: glyphs, fitsAll: true);
      }
    }

    return (glyphs: bestPartial ?? const [], fitsAll: false);
  }

  static double _clampRange(double value, double minVal, double maxVal) {
    if (minVal > maxVal) {
      return (minVal + maxVal) * 0.5;
    }
    if (value < minVal) {
      return minVal;
    }
    if (value > maxVal) {
      return maxVal;
    }
    return value;
  }

  bool _allGlyphsInBounds(
    List<GlyphPlacement> glyphs, {
    required Rect safeBox,
    required BubbleContourField field,
    required double aspect,
    double minDistGridPx = 0.0,
  }) {
    for (final g in glyphs) {
      if (!_glyphInBounds(
        g,
        safeBox: safeBox,
        field: field,
        aspect: aspect,
        minDistGridPx: minDistGridPx,
      )) {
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
    double minDistGridPx = 0.0,
  }) {
    final halfW = (glyph.fontSize / aspect) * 0.48;
    final halfH = glyph.fontSize * 0.48;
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
      minDistGridPx: minDistGridPx,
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
}

class _LayoutCell {
  const _LayoutCell({
    required this.display,
    required this.raw,
    required this.isTcy,
    required this.rotate90,
    this.isNoStart = false,
  });

  final String display;
  final String raw;
  final bool isTcy;
  final bool rotate90;
  final bool isNoStart;
}
