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
  static final RegExp _hangulDetectPattern = RegExp(
    r'[\uac00-\ud7af\u1100-\u11ff\u3130-\u318f]',
  );
  static final RegExp _asciiDigitPattern = RegExp(r'^[0-9]$');
  static final RegExp _asciiAlnumPattern = RegExp(r'^[0-9A-Za-z]$');
  static const Set<String> _wideAsciiChars = {'W', 'M', 'w', 'm', '@', '%'};
  static const Set<String> _mediumWideAsciiChars = {
    'A',
    'B',
    'C',
    'D',
    'E',
    'G',
    'H',
    'K',
    'N',
    'O',
    'P',
    'Q',
    'R',
    'S',
    'U',
    'V',
    'X',
    'Y',
    'Z',
    '&',
    '#',
  };
  static const Set<String> _narrowAsciiLetters = {'i', 'l', 'I', 'j'};
  static const Set<String> _narrowHorizontalChars = {
    '.',
    ',',
    '!',
    '?',
    ';',
    ':',
    "'",
    '"',
    '(',
    ')',
    '[',
    ']',
    '-',
    '/',
  };

  /// Conservative horizontal glyph advance factor relative to `1.0 em`,
  /// distinguishing wide (`W`/`M`), medium-wide uppercase, standard, and
  /// narrow Latin/punctuation glyphs so mixed Korean + Latin runs never
  /// overlap.
  static double horizontalWidthFactorFor(String ch) {
    if (ch == ' ') {
      return 0.45;
    }
    if (_wideAsciiChars.contains(ch)) {
      return 0.96;
    }
    if (_mediumWideAsciiChars.contains(ch)) {
      return 0.78;
    }
    if (_narrowAsciiLetters.contains(ch)) {
      return 0.50;
    }
    if (_narrowHorizontalChars.contains(ch)) {
      return 0.55;
    }
    if (_asciiAlnumPattern.hasMatch(ch)) {
      return 0.66;
    }
    return 1.0;
  }

  /// Returns `true` when [text] contains Hangul (Korean), which modern manga
  /// typesets horizontally with space-delimited word wrapping unless the user
  /// explicitly forces [HorizontalTextPolicy.alwaysVertical].
  static bool prefersHorizontalLayout(String text) =>
      _hangulDetectPattern.hasMatch(text);

  TextOrientation resolveOrientation(
    TextOrientation source,
    HorizontalTextPolicy policy, {
    String? translatedText,
  }) => switch (policy) {
    HorizontalTextPolicy.followSource =>
      translatedText != null && prefersHorizontalLayout(translatedText)
          ? TextOrientation.horizontal
          : source,
    HorizontalTextPolicy.alwaysHorizontal => TextOrientation.horizontal,
    HorizontalTextPolicy.alwaysVertical => TextOrientation.vertical,
  };

  /// Normalizes manga punctuation before typesetting:
  /// - 4+ consecutive `.` / `・` -> `……`
  /// - 2-3 consecutive `.` / `・` -> `…`
  /// - Halfwidth `, ; : ! ? ( )` in CJK (non-Hangul) context -> fullwidth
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

    // Normalize repeated dots / nakaguro into proper manga ellipses without
    // consuming trailing word-separating spaces after the final dot.
    s = s.replaceAll(RegExp(r'[.・](?:\s*[.・]){3,}'), '……');
    s = s.replaceAll(RegExp(r'[.・](?:\s*[.・]){1,2}'), '…');

    if (_cjkDetectPattern.hasMatch(s) && !_hangulDetectPattern.hasMatch(s)) {
      // Collapse stray spaces around ellipses in CJK (Chinese/Japanese).
      s = s.replaceAll(RegExp(r' *… *'), '…');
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
    } else {
      // Preserve word-separating spaces after ellipses in spaced scripts such
      // as Korean (`잠깐… 뭐야?`), while removing stray spaces before ellipses.
      s = s.replaceAll(RegExp(r' +…'), '…');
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
    final expectedVisibleCells = orientation == TextOrientation.horizontal
        ? segments.fold<int>(
            0,
            (acc, s) => acc + s.where((c) => !c.isSpace).length,
          )
        : totalCells;
    if (expectedVisibleCells == 0) {
      return (glyphs: const [], usedFontSize: 0, overflowFallback: false);
    }
    final weightedCells = orientation == TextOrientation.horizontal
        ? segments
              .fold<double>(
                0.0,
                (acc, s) =>
                    acc + s.fold<double>(0.0, (sum, c) => sum + c.widthFactor),
              )
              .ceil()
              .clamp(1, totalCells)
        : totalCells;
    final baseFontSize =
        baseFontSizeOverride ??
        _resolveBaseFontSize(
          cellCount: weightedCells,
          safeBox: safeBox,
          field: field,
          aspect: aspect,
        );
    final minNormalFontSize = math.max(0.008, baseFontSize * minScale);
    final deepMinFontSize = math.max(0.0045, baseFontSize * 0.22);

    // Phase 1: smooth step down from 100% to 60% (`em *= 0.95`, app.js:224).
    // Phase 2 (zero-drop guarantee): if long translated text still does not
    // fit at 60%, continue shrinking smoothly down to `deepMinFontSize` so
    // every single translated cell stays inside the contour without dropping
    // a single character.
    var em = baseFontSize;
    for (var step = 0; step < 36; step++) {
      final fontSize = math.max(deepMinFontSize, em);
      final attempt = orientation == TextOrientation.vertical
          ? _layoutVerticalContour(
              segments: segments,
              totalCells: totalCells,
              safeBox: safeBox,
              field: field,
              fontSize: fontSize,
              aspect: aspect,
              fontWeight: fontWeight,
            )
          : _layoutHorizontalContour(
              segments: segments,
              expectedVisibleCells: expectedVisibleCells,
              safeBox: safeBox,
              field: field,
              fontSize: fontSize,
              aspect: aspect,
              fontWeight: fontWeight,
              allowMidWordBreak: fontSize <= minNormalFontSize + 1e-6,
            );
      if (attempt.fitsAll &&
          attempt.glyphs.length == expectedVisibleCells &&
          _allGlyphsInBounds(
            attempt.glyphs,
            safeBox: safeBox,
            field: field,
            aspect: aspect,
          )) {
        return (
          glyphs: attempt.glyphs,
          usedFontSize: fontSize,
          overflowFallback: fontSize < minNormalFontSize - 1e-6,
        );
      }
      if (em <= deepMinFontSize + 1e-6) {
        break;
      }
      final factor = em > minNormalFontSize ? 0.95 : 0.90;
      em = math.max(deepMinFontSize, em * factor);
    }

    // Phase 3: guaranteed complete-fit grid inside safeBox. NEVER delete or
    // truncate any translated character (`glyphs.length == totalCells`).
    final complete = _layoutGuaranteedCompleteGrid(
      segments: segments,
      orientation: orientation,
      safeBox: safeBox,
      startFontSize: deepMinFontSize,
      aspect: aspect,
      fontWeight: fontWeight,
    );
    return (
      glyphs: complete.glyphs,
      usedFontSize: complete.usedFontSize,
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
      final isSpace = ch == ' ';
      out.add(
        _LayoutCell(
          display: ch,
          raw: ch,
          isTcy: false,
          rotate90: false,
          isNoStart: lineStartForbidden.contains(ch),
          isSpace: isSpace,
          widthFactor: horizontalWidthFactorFor(ch),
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
    required int totalCells,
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
    final mg = math.max(2.0, (fontSize * gridScaleY * 0.25).clamp(2.0, 9.0));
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

    final validCandidates =
        <
          ({
            List<GlyphPlacement> glyphs,
            int usedCols,
            int minColLen,
            int spread,
          })
        >[];
    final seenColCounts = <int>{};

    void evaluatePartition(
      List<List<_LayoutCell>> cols,
      int n,
      List<double> xs,
      List<(double, double)> runs,
    ) {
      final usedN = cols.length;
      if (usedN == 0 || seenColCounts.contains(usedN)) {
        return;
      }
      var cellTotal = 0;
      var longestIdx = 0;
      var longestCells = 0;
      var shortestCells = 1 << 30;
      for (var j = 0; j < usedN; j++) {
        final len = cols[j].length;
        cellTotal += len;
        if (len > longestCells) {
          longestCells = len;
          longestIdx = j;
        }
        if (len < shortestCells) {
          shortestCells = len;
        }
      }
      if (cellTotal != totalCells) {
        return;
      }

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

      final lMax = longestCells * adv;
      final rm = usedRuns[longestIdx];
      final rmTop = math.max(safeBox.top, rm.$1);
      final rmBot = math.min(safeBox.bottom, rm.$2);
      final padHalf = (adv - glyphH) * 0.5;
      final blockTop = _clampRange(
        (rmTop + rmBot) * 0.5 - lMax * 0.5,
        rmTop - padHalf,
        rmBot - lMax + padHalf,
      );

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

      if (_allGlyphsInBounds(
        glyphs,
        safeBox: safeBox,
        field: field,
        aspect: aspect,
        minDistGridPx: math.max(1.6, mg * 0.60),
      )) {
        seenColCounts.add(usedN);
        validCandidates.add((
          glyphs: glyphs,
          usedCols: usedN,
          minColLen: shortestCells,
          spread: longestCells - shortestCells,
        ));
      }
    }

    for (var n = 1; n <= 16; n++) {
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

      // Balance column lengths without increasing column count (`app.js:212`).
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
      evaluatePartition(cols!, n, xs, runs);

      // Multi-column preservation (Important C): when greedy filling collapsed
      // into fewer than `n` columns (e.g. a 2-column original collapsing into
      // 1 skinny column), also evaluate an evenly-balanced `n`-column split!
      if (n >= 2 && cols.length < n && totalCells >= n * 2) {
        final targetMax = (totalCells / n).ceil();
        for (var lim = targetMax; lim <= targetMax + 2; lim++) {
          final capped = <int>[for (final c in caps) math.min(c, lim)];
          final multi = _layoutColsWithHangingKinsoku(segments, capped);
          if (multi != null && multi.length == n) {
            evaluatePartition(multi, n, xs, runs);
            break;
          }
        }
      }
    }

    if (validCandidates.isEmpty) {
      return (glyphs: const [], fitsAll: false);
    }

    final wantMultiCol = field.sourceColumnCount >= 2 && totalCells >= 4;
    if (wantMultiCol) {
      final multiChoices = validCandidates
          .where((c) => c.usedCols >= 2 && c.minColLen >= 2)
          .toList();
      if (multiChoices.isNotEmpty) {
        final target = field.sourceColumnCount;
        multiChoices.sort((a, b) {
          final da = (a.usedCols - target).abs();
          final db = (b.usedCols - target).abs();
          if (da != db) {
            return da.compareTo(db);
          }
          if (a.spread != b.spread) {
            return a.spread.compareTo(b.spread);
          }
          return a.usedCols.compareTo(b.usedCols);
        });
        return (glyphs: multiChoices.first.glyphs, fitsAll: true);
      }
    }

    validCandidates.sort((a, b) {
      if (a.usedCols != b.usedCols) {
        return a.usedCols.compareTo(b.usedCols);
      }
      return a.spread.compareTo(b.spread);
    });
    return (glyphs: validCandidates.first.glyphs, fitsAll: true);
  }

  /// Guaranteed zero-drop fallback grid inside [safeBox] used only when even
  /// `deepMinFontSize` could not fit inside the chamfer contour. Solves for the
  /// largest font size that fits 100% of [segments] cells with zero truncation.
  ({List<GlyphPlacement> glyphs, double usedFontSize})
  _layoutGuaranteedCompleteGrid({
    required List<List<_LayoutCell>> segments,
    required TextOrientation orientation,
    required Rect safeBox,
    required double startFontSize,
    required double aspect,
    required int fontWeight,
  }) {
    final flat = orientation == TextOrientation.horizontal
        ? <_LayoutCell>[
            for (final s in segments)
              for (final c in s)
                if (!c.isSpace) c,
          ]
        : <_LayoutCell>[for (final s in segments) ...s];
    if (flat.isEmpty) {
      return (glyphs: const [], usedFontSize: startFontSize);
    }
    const minFallbackEm = 0.0035;
    final boxW = math.max(1e-4, safeBox.width);
    final boxH = math.max(1e-4, safeBox.height);
    final areaEm = math.sqrt(
      (boxW * aspect * boxH) /
          (flat.length * glyphAdvanceRatio * lineSpacingRatio),
    );
    var em = math.min(startFontSize, areaEm * 1.15).clamp(minFallbackEm, 0.12);

    for (var iter = 0; iter < 40; iter++) {
      final placed = _trySimpleGrid(
        segments: segments,
        flat: flat,
        orientation: orientation,
        safeBox: safeBox,
        fontSize: em,
        aspect: aspect,
        fontWeight: fontWeight,
      );
      if (placed != null) {
        return (glyphs: placed, usedFontSize: em);
      }
      if (em <= minFallbackEm + 1e-6) {
        break;
      }
      em = math.max(minFallbackEm, em * 0.88);
    }

    final n = flat.length;
    final isVert = orientation == TextOrientation.vertical;
    final tracks = math
        .sqrt(n * (isVert ? (boxW * aspect) / boxH : boxH / (boxW * aspect)))
        .ceil()
        .clamp(1, n);
    final perTrack = (n / tracks).ceil();
    final stepMain = isVert ? boxH / perTrack : boxW / perTrack;
    final stepCross = isVert ? boxW / tracks : boxH / tracks;
    // Allow the last-resort grid to follow the exact cell pitch without
    // clamping upward to `minFallbackEm` so ultra-dense text never overlaps
    // adjacent cells.
    final cellPitchEm =
        math.min(
          isVert ? stepMain : stepCross,
          (isVert ? stepCross : stepMain) * aspect,
        ) *
        0.92;
    final finalEm = math.max(1e-4, math.min(cellPitchEm, startFontSize));

    final glyphs = <GlyphPlacement>[];
    for (var idx = 0; idx < n; idx++) {
      final t = idx ~/ perTrack;
      final r = idx % perTrack;
      final cx = isVert
          ? safeBox.right - (t + 0.5) * stepCross
          : safeBox.left + (r + 0.5) * stepMain;
      final cy = isVert
          ? safeBox.top + (r + 0.5) * stepMain
          : safeBox.top + (t + 0.5) * stepCross;
      final cell = flat[idx];
      glyphs.add(
        GlyphPlacement(
          cell.display,
          Offset(cx, cy),
          finalEm,
          rotate90: cell.rotate90,
          isTcy: cell.isTcy,
          fontWeight: fontWeight,
        ),
      );
    }
    return (glyphs: glyphs, usedFontSize: finalEm);
  }

  List<GlyphPlacement>? _trySimpleGrid({
    required List<List<_LayoutCell>> segments,
    required List<_LayoutCell> flat,
    required TextOrientation orientation,
    required Rect safeBox,
    required double fontSize,
    required double aspect,
    required int fontWeight,
  }) {
    final glyphW = fontSize / aspect;
    final glyphH = fontSize;
    final adv = glyphH * glyphAdvanceRatio;
    if (orientation == TextOrientation.vertical) {
      final pitchX = (fontSize * lineSpacingRatio) / aspect;
      final maxCols = math.max(
        1,
        ((safeBox.width - glyphW) / math.max(1e-6, pitchX)).floor() + 1,
      );
      final cap = math.max(
        1,
        ((safeBox.height - glyphH) / math.max(1e-6, adv)).floor() + 1,
      );
      if (maxCols * cap < flat.length) {
        return null;
      }
      final colsNeeded = (flat.length / cap).ceil().clamp(1, maxCols);
      final balancedCap = (flat.length / colsNeeded).ceil();
      final cols = <List<_LayoutCell>>[];
      var i = 0;
      while (i < flat.length) {
        final end = math.min(flat.length, i + balancedCap);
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
      return glyphs;
    } else {
      final charStepX = glyphW * glyphAdvanceRatio;
      final rowStepY = glyphH * 1.24;
      final maxRows = math.max(
        1,
        ((safeBox.height - glyphH) / math.max(1e-6, rowStepY)).floor() + 1,
      );
      final hasSpaces = segments.any((s) => s.any((c) => c.isSpace));
      if (hasSpaces) {
        final rowWidths = List<double>.filled(maxRows, safeBox.width);
        final lines = _wrapHorizontalSpacedSegments(
          segments: segments,
          rowWidths: rowWidths,
          glyphW: glyphW,
          charStepX: charStepX,
          allowMidWordBreak: true,
        );
        if (lines == null || lines.isEmpty) {
          return null;
        }
        final glyphs = <GlyphPlacement>[];
        final totalH = (lines.length - 1) * rowStepY;
        for (var r = 0; r < lines.length; r++) {
          final cy = safeBox.center.dy - totalH * 0.5 + r * rowStepY;
          _emitHorizontalLineGlyphs(
            out: glyphs,
            line: lines[r],
            left: safeBox.left,
            right: safeBox.right,
            cy: cy,
            glyphW: glyphW,
            charStepX: charStepX,
            fontSize: fontSize,
            fontWeight: fontWeight,
          );
        }
        return glyphs.length == flat.length ? glyphs : null;
      }

      final cap = math.max(
        1,
        ((safeBox.width - glyphW) / math.max(1e-6, charStepX)).floor() + 1,
      );
      if (maxRows * cap < flat.length) {
        return null;
      }
      final rowsNeeded = (flat.length / cap).ceil().clamp(1, maxRows);
      final balancedCap = (flat.length / rowsNeeded).ceil();
      final rows = <List<_LayoutCell>>[];
      var i = 0;
      while (i < flat.length) {
        final end = math.min(flat.length, i + balancedCap);
        rows.add(flat.sublist(i, end));
        i = end;
      }
      final glyphs = <GlyphPlacement>[];
      final totalH = (rows.length - 1) * rowStepY;
      for (var r = 0; r < rows.length; r++) {
        final row = rows[r];
        final cy = safeBox.center.dy - totalH * 0.5 + r * rowStepY;
        _emitHorizontalLineGlyphs(
          out: glyphs,
          line: row,
          left: safeBox.left,
          right: safeBox.right,
          cy: cy,
          glyphW: glyphW,
          charStepX: charStepX,
          fontSize: fontSize,
          fontWeight: fontWeight,
        );
      }
      return glyphs;
    }
  }

  static const _LayoutCell _horizontalSpaceCell = _LayoutCell(
    display: ' ',
    raw: ' ',
    isTcy: false,
    rotate90: false,
    isSpace: true,
    widthFactor: 0.45,
  );

  /// Computes the bounding width of a horizontal [line] from the left edge of
  /// its first glyph (`c_0 - glyphW / 2`) to the right edge of its last glyph
  /// (`c_{n-1} + glyphW / 2`).
  static double _horizontalLineWidth(
    List<_LayoutCell> line,
    double glyphW,
    double charStepX,
  ) {
    if (line.isEmpty) {
      return 0.0;
    }
    if (line.length == 1) {
      return glyphW;
    }
    var totalAdv = 0.0;
    for (final c in line) {
      totalAdv += c.widthFactor * charStepX;
    }
    final centerSpan =
        totalAdv -
        0.5 * (line.first.widthFactor + line.last.widthFactor) * charStepX;
    return centerSpan + glyphW;
  }

  static void _emitHorizontalLineGlyphs({
    required List<GlyphPlacement> out,
    required List<_LayoutCell> line,
    required double left,
    required double right,
    required double cy,
    required double glyphW,
    required double charStepX,
    required double fontSize,
    required int fontWeight,
  }) {
    if (line.isEmpty) {
      return;
    }
    final lineW = _horizontalLineWidth(line, glyphW, charStepX);
    final firstCenterX =
        left + math.max(0.0, (right - left - lineW) * 0.5) + glyphW * 0.5;
    final firstHalfAdv = line.first.widthFactor * charStepX * 0.5;
    var cursor = 0.0;
    for (final cell in line) {
      final cellAdv = cell.widthFactor * charStepX;
      final cx = firstCenterX + (cursor + cellAdv * 0.5 - firstHalfAdv);
      cursor += cellAdv;
      if (cell.isSpace) {
        continue;
      }
      out.add(
        GlyphPlacement(
          cell.display,
          Offset(cx, cy),
          fontSize,
          fontWeight: fontWeight,
        ),
      );
    }
  }

  /// Word-aware horizontal wrapper for space-delimited scripts (Korean Hangul,
  /// English, etc.). Keeps space-separated words intact when they fit within
  /// [rowWidths], drops wrap-boundary spaces cleanly, and preserves hanging
  /// kinsoku punctuation if a single long word must break mid-word.
  static List<List<_LayoutCell>>? _wrapHorizontalSpacedSegments({
    required List<List<_LayoutCell>> segments,
    required List<double> rowWidths,
    required double glyphW,
    required double charStepX,
    required bool allowMidWordBreak,
  }) {
    final lines = <List<_LayoutCell>>[];
    var row = 0;

    for (final seg in segments) {
      // Split segment into contiguous non-space words.
      final words = <List<_LayoutCell>>[];
      var currentWord = <_LayoutCell>[];
      for (final cell in seg) {
        if (cell.isSpace) {
          if (currentWord.isNotEmpty) {
            words.add(currentWord);
            currentWord = <_LayoutCell>[];
          }
        } else {
          currentWord.add(cell);
        }
      }
      if (currentWord.isNotEmpty) {
        words.add(currentWord);
      }
      if (words.isEmpty) {
        continue;
      }

      var currentLine = <_LayoutCell>[];
      var wIdx = 0;
      while (wIdx < words.length) {
        if (row >= rowWidths.length) {
          return null;
        }
        final maxW = rowWidths[row];
        final word = words[wIdx];
        final candidate = currentLine.isEmpty
            ? word
            : <_LayoutCell>[...currentLine, _horizontalSpaceCell, ...word];
        if (_horizontalLineWidth(candidate, glyphW, charStepX) <= maxW + 1e-6) {
          currentLine = candidate;
          wIdx++;
          continue;
        }

        if (currentLine.isNotEmpty) {
          lines.add(currentLine);
          currentLine = <_LayoutCell>[];
          row++;
          continue;
        }

        // Current line is empty yet this single word does not fit on row.
        if (!allowMidWordBreak) {
          return null;
        }

        var pos = 0;
        while (pos < word.length) {
          if (row >= rowWidths.length) {
            return null;
          }
          final availW = rowWidths[row];
          var end = pos + 1;
          while (end < word.length) {
            final slice = word.sublist(pos, end + 1);
            if (_horizontalLineWidth(slice, glyphW, charStepX) <=
                availW + 1e-6) {
              end++;
            } else {
              break;
            }
          }
          // Avoid starting the next line with forbidden punctuation when we
          // can safely pull one character down or hang punctuation.
          if (end < word.length && word[end].isNoStart) {
            final withHanging = word.sublist(pos, end + 1);
            if (_horizontalLineWidth(withHanging, glyphW, charStepX) <=
                availW + 1e-6) {
              end++;
            } else if (end - pos > 1) {
              end--;
            }
          }
          final piece = word.sublist(pos, end);
          if (_horizontalLineWidth(piece, glyphW, charStepX) > availW + 1e-6) {
            return null;
          }
          pos = end;
          if (pos < word.length) {
            lines.add(piece);
            row++;
          } else {
            currentLine = piece;
          }
        }
        wIdx++;
      }

      if (currentLine.isNotEmpty) {
        lines.add(currentLine);
        row++;
      }
    }

    return lines;
  }

  ({List<GlyphPlacement> glyphs, bool fitsAll}) _layoutHorizontalContour({
    required List<List<_LayoutCell>> segments,
    required int expectedVisibleCells,
    required Rect safeBox,
    required BubbleContourField field,
    required double fontSize,
    required double aspect,
    required int fontWeight,
    required bool allowMidWordBreak,
  }) {
    final glyphW = fontSize / aspect;
    final glyphH = fontSize;
    final charStepX = glyphW * glyphAdvanceRatio;
    final rowStepY = glyphH * 1.24;

    if (charStepX <= 0 || rowStepY <= 0) {
      return (glyphs: const [], fitsAll: false);
    }

    final hasSpaces = segments.any((s) => s.any((c) => c.isSpace));
    final maxRows = math.max(
      1,
      ((safeBox.height - glyphH) / rowStepY).floor() + 1,
    );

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

      List<List<_LayoutCell>>? lines;
      if (hasSpaces) {
        final rowWidths = <double>[for (final s in spans) s.$2 - s.$1];
        lines = _wrapHorizontalSpacedSegments(
          segments: segments,
          rowWidths: rowWidths,
          glyphW: glyphW,
          charStepX: charStepX,
          allowMidWordBreak: allowMidWordBreak,
        );
        if (lines == null) {
          continue;
        }
        // Balance spaced horizontal lines without adding rows.
        if (lines.length >= 2) {
          final targetRows = lines.length;
          double spreadOf(List<List<_LayoutCell>> candidate) {
            var minW = double.infinity;
            var maxW = 0.0;
            for (final l in candidate) {
              final w = _horizontalLineWidth(l, glyphW, charStepX);
              if (w < minW) {
                minW = w;
              }
              if (w > maxW) {
                maxW = w;
              }
            }
            return maxW - minW;
          }

          var best = lines;
          var bestSpread = spreadOf(best);
          final maxW0 = best.fold<double>(
            0.0,
            (acc, l) => math.max(acc, _horizontalLineWidth(l, glyphW, charStepX)),
          );
          for (final ratio in const <double>[
            0.94,
            0.88,
            0.82,
            0.76,
            0.70,
            0.64,
            0.58,
          ]) {
            final capW = maxW0 * ratio;
            final cappedWidths = <double>[
              for (var r = 0; r < targetRows; r++) math.min(rowWidths[r], capW),
            ];
            final balanced = _wrapHorizontalSpacedSegments(
              segments: segments,
              rowWidths: cappedWidths,
              glyphW: glyphW,
              charStepX: charStepX,
              allowMidWordBreak: allowMidWordBreak,
            );
            if (balanced == null || balanced.length > targetRows) {
              break;
            }
            final sp = spreadOf(balanced);
            if (sp < bestSpread - 1e-6) {
              best = balanced;
              bestSpread = sp;
            }
          }
          lines = best;
        }
      } else {
        final caps = <int>[
          for (final s in spans)
            math.max(
              0,
              ((s.$2 - s.$1 - glyphW + charStepX) / charStepX).floor(),
            ),
        ];
        lines = _layoutColsWithHangingKinsoku(segments, caps);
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
        _emitHorizontalLineGlyphs(
          out: glyphs,
          line: line,
          left: left,
          right: right,
          cy: cy,
          glyphW: glyphW,
          charStepX: charStepX,
          fontSize: fontSize,
          fontWeight: fontWeight,
        );
      }

      if (glyphs.length == expectedVisibleCells &&
          _allGlyphsInBounds(
            glyphs,
            safeBox: safeBox,
            field: field,
            aspect: aspect,
          )) {
        return (glyphs: glyphs, fitsAll: true);
      }
    }

    return (glyphs: const [], fitsAll: false);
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
}

class _LayoutCell {
  const _LayoutCell({
    required this.display,
    required this.raw,
    required this.isTcy,
    required this.rotate90,
    this.isNoStart = false,
    this.isSpace = false,
    this.widthFactor = 1.0,
  });

  final String display;
  final String raw;
  final bool isTcy;
  final bool rotate90;
  final bool isNoStart;
  final bool isSpace;
  final double widthFactor;
}
