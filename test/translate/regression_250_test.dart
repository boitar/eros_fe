import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/image_view/translate/translate_layer_painter.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/translate/engine/detector_ogkalu.dart';
import 'package:eros_fe/translate/engine/sfx_filter.dart';
import 'package:eros_fe/translate/layout/chamfer_field.dart';
import 'package:eros_fe/translate/layout/contour_typesetter.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
import 'package:eros_fe/translate/layout/layout_models.dart';
import 'package:eros_fe/translate/scheduler/lane_pool.dart';
import 'package:eros_fe/translate/scheduler/translate_scheduler.dart';
import 'package:eros_fe/translate/store/layer_repository.dart';
import 'package:eros_fe/translate/store/patch_store.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'fakes/fake_image_translate_host.dart';

/// Draws a simple bubble filled with [bg] and crisp multi-glyph ink blocks
/// painted in [ink], returning the image and normalized [textBox].
({img.Image image, Rect textBox, Rect bubbleBox}) _drawColoredBubble({
  required img.ColorRgba8 bg,
  required img.ColorRgba8 ink,
  img.ColorRgba8? pageBg,
  img.ColorRgba8? borderColor,
  int width = 320,
  int height = 420,
  int columns = 2,
  int rows = 4,
  int glyphSize = 18,
}) {
  final canvas = img.Image(width: width, height: height, numChannels: 4);
  img.fill(canvas, color: pageBg ?? img.ColorRgba8(245, 245, 245, 255));

  final cx = width / 2;
  final cy = height / 2;
  final rx = width * 0.34;
  final ry = height * 0.36;
  final border = borderColor ?? ink;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final dx = (x - cx) / rx;
      final dy = (y - cy) / ry;
      if (dx * dx + dy * dy <= 1.0) {
        final idx = (x - cx) / (rx - 2.4);
        final idy = (y - cy) / (ry - 2.4);
        canvas.setPixel(x, y, idx * idx + idy * idy > 1.0 ? border : bg);
      }
    }
  }

  final colPitch = glyphSize + 12;
  final rowPitch = glyphSize + 10;
  final totalW = (columns - 1) * colPitch + glyphSize;
  final totalH = (rows - 1) * rowPitch + glyphSize;
  final startX = (cx - totalW / 2).round();
  final startY = (cy - totalH / 2).round();

  for (var c = 0; c < columns; c++) {
    for (var r = 0; r < rows; r++) {
      final gx = startX + c * colPitch;
      final gy = startY + r * rowPitch;
      _drawCrossGlyph(canvas, gx, gy, glyphSize, ink);
    }
  }

  final textBox = Rect.fromLTRB(
    (startX - 4) / width,
    (startY - 4) / height,
    (startX + totalW + 4) / width,
    (startY + totalH + 4) / height,
  );
  final bubbleBox = Rect.fromLTRB(
    (cx - rx) / width,
    (cy - ry) / height,
    (cx + rx) / width,
    (cy + ry) / height,
  );
  return (image: canvas, textBox: textBox, bubbleBox: bubbleBox);
}

void _drawCrossGlyph(
  img.Image canvas,
  int x0,
  int y0,
  int size,
  img.ColorRgba8 color, {
  int stroke = 3,
}) {
  final mid = size ~/ 2;
  for (var dy = 0; dy < size; dy++) {
    for (var dx = 0; dx < size; dx++) {
      final onTop = dy < stroke;
      final onBot = dy >= size - stroke;
      final onVert = (dx - mid).abs() <= stroke ~/ 2;
      final onMid = (dy - mid).abs() <= stroke ~/ 2;
      if (onTop || onBot || onVert || onMid) {
        final px = x0 + dx;
        final py = y0 + dy;
        if (px >= 0 && px < canvas.width && py >= 0 && py < canvas.height) {
          canvas.setPixel(px, py, color);
        }
      }
    }
  }
}

/// Draws white-outlined teal free text on top of a teal-tinted textured panel
/// (matching real monochrome teal manga dialogue like `麗日さん！`).
({img.Image image, Rect textBox}) _drawOutlinedTealFreeText({
  int width = 320,
  int height = 360,
}) {
  final canvas = img.Image(width: width, height: height, numChannels: 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final stripe = ((x + y) ~/ 6) % 2 == 0;
      canvas.setPixel(
        x,
        y,
        stripe
            ? img.ColorRgba8(136, 194, 199, 255)
            : img.ColorRgba8(108, 171, 178, 255),
      );
    }
  }

  final outline = img.ColorRgba8(252, 254, 254, 255);
  final tealInk = img.ColorRgba8(38, 118, 126, 255);
  const glyphSize = 24;
  const rows = 4;
  const colX = 148;
  const startY = 80;
  const rowStep = 44;

  // Paint thick white halo first (4px expansion around each glyph stroke).
  for (var r = 0; r < rows; r++) {
    final gy = startY + r * rowStep;
    for (var dy = -4; dy < glyphSize + 4; dy++) {
      for (var dx = -4; dx < glyphSize + 4; dx++) {
        var nearStroke = false;
        for (var oy = -4; oy <= 4 && !nearStroke; oy++) {
          for (var ox = -4; ox <= 4; ox++) {
            if (ox * ox + oy * oy > 16) {
              continue;
            }
            final gx = dx + ox;
            final gyLocal = dy + oy;
            if (gx >= 0 &&
                gx < glyphSize &&
                gyLocal >= 0 &&
                gyLocal < glyphSize) {
              const mid = glyphSize ~/ 2;
              if (gyLocal < 4 ||
                  gyLocal >= glyphSize - 4 ||
                  (gx - mid).abs() <= 2 ||
                  (gyLocal - mid).abs() <= 2) {
                nearStroke = true;
                break;
              }
            }
          }
        }
        if (nearStroke) {
          canvas.setPixel(colX + dx, gy + dy, outline);
        }
      }
    }
  }

  // Paint crisp teal glyph ink inside the halo.
  for (var r = 0; r < rows; r++) {
    final gy = startY + r * rowStep;
    _drawCrossGlyph(canvas, colX, gy, glyphSize, tealInk, stroke: 4);
  }

  const textBox = Rect.fromLTRB(
    (colX - 8) / 320,
    (startY - 8) / 360,
    (colX + glyphSize + 8) / 320,
    (startY + (rows - 1) * rowStep + glyphSize + 8) / 360,
  );
  return (image: canvas, textBox: textBox);
}

Uint8List _toRgbaBytes(img.Image image) {
  final out = Uint8List(image.width * image.height * 4);
  var o = 0;
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final p = image.getPixel(x, y);
      out[o++] = p.r.toInt().clamp(0, 255);
      out[o++] = p.g.toInt().clamp(0, 255);
      out[o++] = p.b.toInt().clamp(0, 255);
      out[o++] = p.a.toInt().clamp(0, 255);
    }
  }
  return out;
}

double _relativeLuminance(int argb) {
  double lin(int ch) {
    final c = ch / 255.0;
    return c <= 0.03928
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = lin((argb >> 16) & 0xFF);
  final g = lin((argb >> 8) & 0xFF);
  final b = lin(argb & 0xFF);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(int a, int b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

class _StaticDetector implements BubbleDetector {
  _StaticDetector(this.boxes);

  final List<DetectedBox> boxes;
  int detectCount = 0;

  @override
  String get id => 'static-detector-250';

  @override
  int get inputSize => 640;

  @override
  bool get loaded => true;

  @override
  Future<void> load() async {}

  @override
  Future<void> unload() async {}

  @override
  Future<DetectionResult> detect(DetectorInput input) async {
    detectCount++;
    return DetectionResult(boxes, Duration.zero);
  }
}

class _StaticOcr implements MangaOcrEngine {
  _StaticOcr(this.textsById);

  final Map<String, String> textsById;

  @override
  String get id => 'static-ocr-250';

  @override
  bool get loaded => true;

  @override
  Future<void> load() async {}

  @override
  Future<void> unload() async {}

  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) async* {
    for (final crop in crops) {
      yield OcrLine(crop.bubbleId, textsById[crop.bubbleId] ?? 'テスト', 0.95);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('1. True source ink color sampling + HSL hue-preserving contrast', () {
    test('preserves teal, rose, brown, and dark-bubble white ink colors', () {
      const analyzer = BubbleRoiAnalyzer();

      // Teal ink (#2E828A) on white bubble
      final teal = _drawColoredBubble(
        bg: img.ColorRgba8(252, 254, 254, 255),
        ink: img.ColorRgba8(46, 130, 138, 255),
      );
      final tealRes = analyzer.analyzeAndPatch(
        sourceImage: teal.image,
        textBox: teal.textBox,
        bubbleBox: teal.bubbleBox,
        generatePatch: false,
      );
      final tr = (tealRes.field.inkArgb >> 16) & 0xFF;
      final tg = (tealRes.field.inkArgb >> 8) & 0xFF;
      final tb = tealRes.field.inkArgb & 0xFF;
      expect(
        tg,
        greaterThan(tr + 25),
        reason: 'Teal green channel must exceed red',
      );
      expect(
        tb,
        greaterThan(tr + 25),
        reason: 'Teal blue channel must exceed red',
      );
      expect(tealRes.field.inkArgb, isNot(equals(0xFF1A1A1A)));

      // Rose ink (#B84A6A) on white bubble
      final rose = _drawColoredBubble(
        bg: img.ColorRgba8(254, 252, 253, 255),
        ink: img.ColorRgba8(184, 74, 106, 255),
      );
      final roseRes = analyzer.analyzeAndPatch(
        sourceImage: rose.image,
        textBox: rose.textBox,
        bubbleBox: rose.bubbleBox,
        generatePatch: false,
      );
      final rr = (roseRes.field.inkArgb >> 16) & 0xFF;
      final rg = (roseRes.field.inkArgb >> 8) & 0xFF;
      final rb = roseRes.field.inkArgb & 0xFF;
      expect(
        rr,
        greaterThan(rg + 45),
        reason: 'Rose red channel must dominate green',
      );
      expect(
        rr,
        greaterThan(rb + 25),
        reason: 'Rose red channel must exceed blue',
      );

      // Warm brown ink (#7A4B3A) on cream bubble
      final brown = _drawColoredBubble(
        bg: img.ColorRgba8(252, 248, 242, 255),
        ink: img.ColorRgba8(122, 75, 58, 255),
      );
      final brownRes = analyzer.analyzeAndPatch(
        sourceImage: brown.image,
        textBox: brown.textBox,
        bubbleBox: brown.bubbleBox,
        generatePatch: false,
      );
      final br = (brownRes.field.inkArgb >> 16) & 0xFF;
      final bg = (brownRes.field.inkArgb >> 8) & 0xFF;
      final bb = brownRes.field.inkArgb & 0xFF;
      expect(br, greaterThan(bg + 18));
      expect(br, greaterThan(bb + 30));

      // Dark bubble with white ink
      final dark = _drawColoredBubble(
        bg: img.ColorRgba8(18, 20, 24, 255),
        ink: img.ColorRgba8(248, 248, 250, 255),
      );
      final darkRes = analyzer.analyzeAndPatch(
        sourceImage: dark.image,
        textBox: dark.textBox,
        bubbleBox: dark.bubbleBox,
        generatePatch: false,
      );
      expect(_relativeLuminance(darkRes.field.inkArgb), greaterThan(0.75));
    });

    test(
      'adjustInkForReadability preserves hue while reaching >= 3.0 contrast',
      () {
        const bg = 0xFFFFFFFF;
        const paleTeal = 0xFF88D2D8;
        expect(_contrastRatio(paleTeal, bg), lessThan(2.0));

        final adjusted = BubbleRoiAnalyzer.adjustInkForReadability(
          fgR: 0x88,
          fgG: 0xD2,
          fgB: 0xD8,
          refR: 255,
          refG: 255,
          refB: 255,
        );
        expect(_contrastRatio(adjusted, bg), greaterThanOrEqualTo(3.0));
        final ar = (adjusted >> 16) & 0xFF;
        final ag = (adjusted >> 8) & 0xFF;
        final ab = adjusted & 0xFF;
        expect(
          ag,
          greaterThan(ar + 15),
          reason: 'Teal hue must survive contrast darkening',
        );
        expect(
          ab,
          greaterThan(ar + 15),
          reason: 'Teal hue must survive contrast darkening',
        );
      },
    );
  });

  group('2. Font sizing accuracy & unifyPage median', () {
    test('short translated phrase does not inflate via geom * 0.62 when sourceEmNorm is known', () {
      const analyzer = BubbleRoiAnalyzer();
      const typesetter = ContourTypesetter();
      final field = analyzer.buildSyntheticContour(
        textBox: const Rect.fromLTRB(0.20, 0.20, 0.55, 0.65),
        bubbleBox: const Rect.fromLTRB(0.15, 0.15, 0.60, 0.70),
        imageWidth: 1000,
        imageHeight: 1000,
        sourceEmNorm: 0.022,
        sourceColumnCount: 2,
      );
      final shortRes = typesetter.typeset(
        text: '是的',
        textBox: const Rect.fromLTRB(0.20, 0.20, 0.55, 0.65),
        bubbleBox: const Rect.fromLTRB(0.15, 0.15, 0.60, 0.70),
        field: field,
        orientation: TextOrientation.vertical,
        imageWidth: 1000,
        imageHeight: 1000,
      );
      expect(shortRes.glyphs, isNotEmpty);
      final emNorm = shortRes.glyphs.first.fontSize;
      expect(emNorm, lessThanOrEqualTo(0.028));
      expect(emNorm, greaterThanOrEqualTo(0.017));
    });

    test(
      'computeUnifiedPageFontSize prioritizes median of measured sourceEmNorm',
      () {
        const analyzer = BubbleRoiAnalyzer();
        const typesetter = ContourTypesetter();
        final contours = <BubbleContourField>[
          for (final em in [0.020, 0.024, 0.026, 0.028])
            analyzer.buildSyntheticContour(
              textBox: const Rect.fromLTRB(0.1, 0.1, 0.45, 0.5),
              bubbleBox: const Rect.fromLTRB(0.08, 0.08, 0.48, 0.52),
              imageWidth: 1000,
              imageHeight: 1000,
              sourceEmNorm: em,
            ),
        ];
        final unified = typesetter.computeUnifiedPageFontSize(
          bubbles: const [
            (
              text: '好的',
              textBox: Rect.fromLTRB(0.1, 0.1, 0.45, 0.5),
              bubbleBox: Rect.fromLTRB(0.08, 0.08, 0.48, 0.52),
            ),
            (
              text: '知道了',
              textBox: Rect.fromLTRB(0.1, 0.1, 0.45, 0.5),
              bubbleBox: Rect.fromLTRB(0.08, 0.08, 0.48, 0.52),
            ),
            (
              text: '没问题',
              textBox: Rect.fromLTRB(0.1, 0.1, 0.45, 0.5),
              bubbleBox: Rect.fromLTRB(0.08, 0.08, 0.48, 0.52),
            ),
            (
              text: '走吧',
              textBox: Rect.fromLTRB(0.1, 0.1, 0.45, 0.5),
              bubbleBox: Rect.fromLTRB(0.08, 0.08, 0.48, 0.52),
            ),
          ],
          imageWidth: 1000,
          imageHeight: 1000,
          fields: contours,
        );
        expect(unified, closeTo(0.025, 0.002));
      },
    );
  });

  group('3. Narrow 1-/2-column measurement & page outlier soft-anchoring', () {
    test('single-column vertical bubble is not crushed by 0.34*bw cap', () {
      const analyzer = BubbleRoiAnalyzer();
      final singleCol = _drawColoredBubble(
        bg: img.ColorRgba8(255, 255, 255, 255),
        ink: img.ColorRgba8(24, 24, 24, 255),
        width: 300,
        height: 450,
        columns: 1,
        rows: 5,
        glyphSize: 22,
      );
      final res = analyzer.analyzeAndPatch(
        sourceImage: singleCol.image,
        textBox: singleCol.textBox,
        bubbleBox: singleCol.bubbleBox,
        sourceText: '麗日さん！',
        orientationHint: TextOrientation.vertical,
        generatePatch: false,
      );
      expect(res.field.sourceEmNorm, isNotNull);
      final measuredPx = res.field.sourceEmNorm! * singleCol.image.height;
      expect(measuredPx, greaterThanOrEqualTo(15.0));
      expect(measuredPx, lessThanOrEqualTo(32.0));
    });

    test(
      'page-level soft-anchoring clamps extreme dialogue sourceEmNorm outliers',
      () async {
        const runner = LayoutIsolateRunner(useIsolate: false);
        final outputs = await runner.runPageLayout(
          const PageLayoutInput(
            imageWidth: 1000,
            imageHeight: 1400,
            fontSizePolicy: FontSizePolicy.perBubble,
            horizontalPolicy: HorizontalTextPolicy.followSource,
            generatePatches: false,
            bubbles: [
              BubbleLayoutInput(
                bubbleId: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                textBox: Rect.fromLTRB(0.7, 0.1, 0.85, 0.3),
                bubbleBox: Rect.fromLTRB(0.68, 0.08, 0.88, 0.32),
                orientation: TextOrientation.vertical,
                sourceText: 'おはよう',
                translatedText: '早上好',
                cachedSourceEmNorm: 0.022,
              ),
              BubbleLayoutInput(
                bubbleId: 'b1',
                order: 1,
                kind: BubbleKind.dialogue,
                textBox: Rect.fromLTRB(0.5, 0.1, 0.65, 0.3),
                bubbleBox: Rect.fromLTRB(0.48, 0.08, 0.68, 0.32),
                orientation: TextOrientation.vertical,
                sourceText: '元気ですか',
                translatedText: '你好吗',
                cachedSourceEmNorm: 0.024,
              ),
              BubbleLayoutInput(
                bubbleId: 'b2',
                order: 2,
                kind: BubbleKind.dialogue,
                textBox: Rect.fromLTRB(0.3, 0.1, 0.45, 0.3),
                bubbleBox: Rect.fromLTRB(0.28, 0.08, 0.48, 0.32),
                orientation: TextOrientation.vertical,
                sourceText: '大丈夫だよ',
                translatedText: '没关系哦',
                cachedSourceEmNorm: 0.023,
              ),
              BubbleLayoutInput(
                bubbleId: 'b3_outlier',
                order: 3,
                kind: BubbleKind.dialogue,
                textBox: Rect.fromLTRB(0.1, 0.4, 0.25, 0.6),
                bubbleBox: Rect.fromLTRB(0.08, 0.38, 0.27, 0.62),
                orientation: TextOrientation.vertical,
                sourceText: '本当？',
                translatedText: '真的吗？',
                cachedSourceEmNorm: 0.085,
              ),
            ],
          ),
        );
        final outlier = outputs.firstWhere((o) => o.bubbleId == 'b3_outlier');
        expect(outlier.sourceEmNorm, isNotNull);
        expect(outlier.sourceEmNorm!, lessThan(0.050));
      },
    );
  });

  group('4. Cold vs warm cache 100% parity', () {
    test('warm re-render reproduces identical ink, outline, sourceEmNorm, and glyphs', () async {
      final tempDir = await Directory.systemTemp.createTemp('parity_250_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawOutlinedTealFreeText();
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));

      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore(tempDir.path);
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {}),
        repository: repo,
        patchStore: patchStore,
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      const resultKey = 'google:v1:-:zh-Hans';
      final initialLayer = TranslationLayer(
        imageKey: 'parity-page-1',
        gid: '250',
        ser: 1,
        imageWidth: sample.image.width,
        imageHeight: sample.image.height,
        detectorId: 'det',
        ocrId: 'ocr',
        sourceLang: 'ja',
        pipelineVersion: TranslationLayer.currentPipelineVersion,
        freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
        bubbles: [
          TranslationBubble(
            id: 'b0',
            order: 0,
            kind: BubbleKind.narration,
            textBox: sample.textBox,
            bubbleBox: null,
            orientation: TextOrientation.vertical,
            sourceText: '麗日さん！',
            isFreeText: true,
          ),
        ],
        results: {
          resultKey: TranslationSourceResult(
            resultKey: resultKey,
            sourceId: 'google',
            current: 0,
            versions: [
              TranslationVersion(
                texts: const {'b0': '丽日同学！'},
                createdAt: DateTime.utc(2026, 12, 4),
                ocrRevisions: const {'b0': 0},
              ),
            ],
          ),
        },
        updatedAt: DateTime.utc(2026, 12, 4),
      );
      await repo.saveLayer(initialLayer);

      // Cold render with source bytes -> generates _v3.png and persists metrics.
      final cold = await scheduler.renderLayer(
        layer: initialLayer,
        resultKey: resultKey,
        settings: const ImageTranslateSettings(),
        priority: 0,
        tag: 'cold',
        imageBytes: pngBytes,
      );
      expect(cold.renders, hasLength(1));
      final coldBubble = cold.layer.bubbles.single;
      expect(coldBubble.patchFile, endsWith(PatchStore.currentPatchSuffix));
      expect(coldBubble.inkArgb, isNotNull);
      expect(coldBubble.outlineArgb, isNotNull);
      expect(coldBubble.sourceEmNorm, isNotNull);

      // Warm render WITHOUT image bytes or decodedRgba.
      final persisted = (await repo.getLayer('parity-page-1'))!;
      final warm = await scheduler.renderLayer(
        layer: persisted,
        resultKey: resultKey,
        settings: const ImageTranslateSettings(),
        priority: 0,
        tag: 'warm',
      );
      expect(warm.renders, hasLength(1));
      final cR = cold.renders.single;
      final wR = warm.renders.single;

      expect(wR.inkArgb, equals(cR.inkArgb));
      expect(wR.outlineArgb, equals(cR.outlineArgb));
      expect(wR.outlineWidthNorm, equals(cR.outlineWidthNorm));
      expect(wR.backdropArgb, equals(cR.backdropArgb));
      expect(wR.glyphs.length, equals(cR.glyphs.length));
      expect(
        wR.glyphs.first.fontSize,
        closeTo(cR.glyphs.first.fontSize, 0.002),
      );
      expect(wR.glyphs.first.fontWeight, equals(cR.glyphs.first.fontWeight));
    });
  });

  group('5. Shared ink-projection orientation detector', () {
    test(
      'distinguishes near-square 3-column vertical vs 2-line horizontal text',
      () {
        // Near-square 3-column vertical block (w=120, h=124 -> aspect ~1.03)
        final vertImg = img.Image(width: 200, height: 200, numChannels: 4);
        img.fill(vertImg, color: img.ColorRgba8(255, 255, 255, 255));
        for (final colX in [52, 92, 132]) {
          for (var y = 44; y < 156; y++) {
            for (var dx = 0; dx < 16; dx++) {
              vertImg.setPixel(colX + dx, y, img.ColorRgba8(30, 80, 90, 255));
            }
          }
        }
        final vertOrient = BubbleRoiAnalyzer.detectTextOrientationFromRgba(
          rgba: _toRgbaBytes(vertImg),
          imgWidth: 200,
          imgHeight: 200,
          textBox: const Rect.fromLTRB(
            40 / 200,
            38 / 200,
            160 / 200,
            162 / 200,
          ),
        );
        expect(vertOrient, equals(TextOrientation.vertical));

        // Near-square 2-line horizontal block (w=124, h=120)
        final horizImg = img.Image(width: 200, height: 200, numChannels: 4);
        img.fill(horizImg, color: img.ColorRgba8(255, 255, 255, 255));
        for (final rowY in [60, 120]) {
          for (var x = 44; x < 156; x++) {
            for (var dy = 0; dy < 16; dy++) {
              horizImg.setPixel(x, rowY + dy, img.ColorRgba8(30, 80, 90, 255));
            }
          }
        }
        final horizOrient = BubbleRoiAnalyzer.detectTextOrientationFromRgba(
          rgba: _toRgbaBytes(horizImg),
          imgWidth: 200,
          imgHeight: 200,
          textBox: const Rect.fromLTRB(
            38 / 200,
            40 / 200,
            162 / 200,
            160 / 200,
          ),
        );
        expect(horizOrient, equals(TextOrientation.horizontal));
      },
    );
  });

  group('6. OCR crop edge padding clipped to sibling midpoint', () {
    test('pads ~4.5% (clamped 3..14px) and clips at sibling midpoint', () {
      final rgba = Uint8List(1000 * 1000 * 4);
      final solo = TranslateScheduler.cropGrayscaleForOcr(
        bubbleId: 'b0',
        rgba: rgba,
        imgWidth: 1000,
        imgHeight: 1000,
        rect: const Rect.fromLTRB(0.40, 0.40, 0.60, 0.60),
        orientation: TextOrientation.vertical,
      );
      expect(solo.width, equals(218));
      expect(solo.height, equals(218));

      final clipped = TranslateScheduler.cropGrayscaleForOcr(
        bubbleId: 'b0',
        rgba: rgba,
        imgWidth: 1000,
        imgHeight: 1000,
        rect: const Rect.fromLTRB(0.40, 0.40, 0.60, 0.60),
        orientation: TextOrientation.vertical,
        siblingRects: const [Rect.fromLTRB(0.604, 0.40, 0.70, 0.60)],
      );
      expect(clipped.width, equals(211));
      expect(clipped.height, equals(218));
    });
  });

  group('7. Free text (text_free) 3-mode policy & post-OCR SFX filter', () {
    test(
      'selectBubbles handles off / dialogueOnly / all and 0-bubble pages',
      () {
        const boxes = <DetectedBox>[
          DetectedBox(
            Rect.fromLTRB(0.10, 0.10, 0.25, 0.35),
            DetectedClass.textFree,
            0.42,
          ),
          DetectedBox(
            Rect.fromLTRB(0.60, 0.20, 0.80, 0.45),
            DetectedClass.textFree,
            0.35,
          ),
          DetectedBox(
            Rect.fromLTRB(0.40, 0.70, 0.50, 0.85),
            DetectedClass.textFree,
            0.25,
          ),
        ];

        expect(
          DetectorOgkalu.selectBubbles(
            boxes,
            freeTextPolicy: FreeTextPolicy.off,
          ),
          isEmpty,
        );
        final dialogue = DetectorOgkalu.selectBubbles(
          boxes,
          freeTextPolicy: FreeTextPolicy.dialogueOnly,
        );
        expect(dialogue, hasLength(2));
        expect(dialogue.every((b) => b.isFreeText), isTrue);
        expect(dialogue.first.textBox.left, closeTo(0.60, 0.001));

        final all = DetectorOgkalu.selectBubbles(
          boxes,
          freeTextPolicy: FreeTextPolicy.all,
        );
        expect(all, hasLength(2));
      },
    );

    test(
      'isLikelySfxText keeps hand-written dialogue and filters pure SFX',
      () {
        const keepDialogues = <String>[
          '麗日さん！',
          '…とファンの人かな',
          'そうか 良いな',
          'きをつけてね〜',
          'いや…！？',
          'ありがとう',
          '大丈夫？',
          'えっと…本当に？',
        ];
        for (final d in keepDialogues) {
          expect(
            isLikelySfxText(d),
            isFalse,
            reason: 'Dialogue "$d" must NOT be filtered as SFX',
          );
        }

        const dropSfx = <String>[
          'バタバタ',
          'クッ',
          'てくてく',
          'ソワ',
          'グィ',
          'つつっ',
          'ゴゴゴ',
          'ドキドキ',
          'バン！',
        ];
        for (final s in dropSfx) {
          expect(
            isLikelySfxText(s),
            isTrue,
            reason: 'SFX "$s" must be classified as SFX',
          );
        }
      },
    );
  });

  group(
    '8. White outline detection, ink+outline erasure & stroke painting',
    () {
      test(
        'detects white outline on teal free text and erases both ink and halo',
        () {
          const analyzer = BubbleRoiAnalyzer();
          final sample = _drawOutlinedTealFreeText();
          final res = analyzer.analyzeAndPatch(
            sourceImage: sample.image,
            textBox: sample.textBox,
            bubbleBox: null,
            isFreeText: true,
            sourceText: '麗日さん！',
            orientationHint: TextOrientation.vertical,
            generatePatch: true,
          );

          final r = (res.field.inkArgb >> 16) & 0xFF;
          final g = (res.field.inkArgb >> 8) & 0xFF;
          final b = res.field.inkArgb & 0xFF;
          expect(
            g,
            greaterThan(r + 20),
            reason: 'Free text ink should stay teal',
          );
          expect(
            b,
            greaterThan(r + 20),
            reason: 'Free text ink should stay teal',
          );

          expect(res.field.outlineArgb, isNotNull);
          expect(
            _relativeLuminance(res.field.outlineArgb!),
            greaterThan(0.75),
            reason: 'Detected outline should be bright white',
          );
          expect(res.field.outlineWidthNorm, isNotNull);
          expect(res.field.outlineWidthNorm!, greaterThan(0.0));

          expect(res.patchPngBytes, isNotNull);
          final patchImg = img.decodePng(res.patchPngBytes!)!;
          var opaquePatchPixels = 0;
          var brightWhitePatchPixels = 0;
          for (var y = 0; y < patchImg.height; y++) {
            for (var x = 0; x < patchImg.width; x++) {
              final p = patchImg.getPixel(x, y);
              if (p.a > 128) {
                opaquePatchPixels++;
                if (p.r > 235 && p.g > 235 && p.b > 235) {
                  brightWhitePatchPixels++;
                }
              }
            }
          }
          expect(opaquePatchPixels, greaterThan(200));
          expect(
            brightWhitePatchPixels / opaquePatchPixels,
            lessThan(0.08),
            reason: 'Patch fill should match outer teal background, not the erased white halo',
          );
        },
      );

      testWidgets(
        'TranslateLayerPainter renders outer white stroke behind colored fill',
        (tester) async {
          final rgba = await tester.runAsync(() async {
            final rec = ui.PictureRecorder();
            final canvas = Canvas(rec);
            canvas.drawRect(
              const Rect.fromLTWH(0, 0, 120, 120),
              Paint()..color = const Color(0xFF7CB8BE),
            );
            TranslateLayerPainter.paintSettledBubblesDirect(
              canvas: canvas,
              destinationRect: const Rect.fromLTWH(0, 0, 120, 120),
              bubbles: const [
                BubbleRender(
                  bubbleId: 'b0',
                  order: 0,
                  textBox: Rect.fromLTRB(0.2, 0.2, 0.8, 0.8),
                  text: '■',
                  sourceText: '麗',
                  glyphs: [GlyphPlacement('■', Offset(0.5, 0.5), 0.36)],
                  inkArgb: 0xFF1F666D,
                  outlineArgb: 0xFFFFFFFF,
                  outlineWidthNorm: 0.06,
                  isFreeText: true,
                  resultKey: 'google:v1:-:zh-Hans',
                  version: 0,
                  versionCount: 1,
                ),
              ],
              patchesByBubbleId: const {},
            );
            final pic = rec.endRecording();
            try {
              final image = await pic.toImage(120, 120);
              try {
                final bd = await image.toByteData(
                  format: ui.ImageByteFormat.rawRgba,
                );
                return bd!.buffer.asUint8List();
              } finally {
                image.dispose();
              }
            } finally {
              pic.dispose();
            }
          });

          var whiteStrokePixels = 0;
          var darkTealFillPixels = 0;
          for (var i = 0; i < rgba!.length; i += 4) {
            final r = rgba[i];
            final g = rgba[i + 1];
            final b = rgba[i + 2];
            if (r > 235 && g > 235 && b > 235) {
              whiteStrokePixels++;
            } else if (r < 60 && g > 70 && b > 75) {
              darkTealFillPixels++;
            }
          }
          expect(whiteStrokePixels, greaterThan(40));
          expect(darkTealFillPixels, greaterThan(40));
        },
      );
    },
  );

  group('9. v2 -> v3 cache upgrade & Settings FreeTextPolicy row', () {
    test('ensureDetectedLayer upgrades legacy v2 layer and preserves manual editedText pin', () async {
      final repo = InMemoryLayerRepository();
      final tempDir = await Directory.systemTemp.createTemp('upgrade_250_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(255, 255, 255, 255),
        ink: img.ColorRgba8(30, 30, 30, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));

      final legacyLayer = TranslationLayer(
        imageKey: 'upgrade-img-1',
        gid: '250',
        ser: 1,
        imageWidth: sample.image.width,
        imageHeight: sample.image.height,
        detectorId: 'det',
        ocrId: 'ocr',
        sourceLang: 'ja',
        pipelineVersion: 2,
        bubbles: [
          TranslationBubble(
            id: 'old_b0',
            order: 0,
            kind: BubbleKind.dialogue,
            textBox: sample.textBox,
            bubbleBox: sample.bubbleBox,
            orientation: TextOrientation.vertical,
            sourceText: 'テスト',
            patchFile: 'old_b0_v2.png',
          ),
        ],
        pins: const {
          'old_b0': BubblePin(bubbleId: 'old_b0', editedText: '我的手工精校译文'),
        },
        updatedAt: DateTime.utc(2026, 12, 1),
      );
      await repo.saveLayer(legacyLayer);

      final detector = _StaticDetector([
        DetectedBox(sample.bubbleBox, DetectedClass.bubble, 0.95),
        DetectedBox(sample.textBox, DetectedClass.textBubble, 0.92),
      ]);
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        detector: detector,
        ocr: _StaticOcr(const {'b0': 'テスト'}),
        repository: repo,
        patchStore: PatchStore(tempDir.path),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final upgraded = await scheduler.ensureDetectedLayer(
        gid: '250',
        imageRef: TranslateImageRef(
          ser: 1,
          imageKey: 'upgrade-img-1',
          loadBytes: () async => pngBytes,
        ),
        sourceLang: 'ja',
        priority: 0,
        tag: 'upgrade',
        freeTextPolicy: FreeTextPolicy.dialogueOnly,
      );

      expect(detector.detectCount, equals(1));
      expect(
        upgraded.layer.pipelineVersion,
        equals(TranslationLayer.currentPipelineVersion),
      );
      expect(upgraded.layer.pins['b0']?.editedText, equals('我的手工精校译文'));
    });

    testWidgets(
      'ImageTranslateSettingPage displays FreeTextPolicy row and updates setting',
      (tester) async {
        final host = FakeImageTranslateHost(
          initialSettings: const ImageTranslateSettings(),
        );

        await tester.pumpWidget(
          CupertinoApp(
            locale: const Locale('zh', 'CN'),
            localizationsDelegates: const [
              L10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: L10n.delegate.supportedLocales,
            home: ImageTranslateSettingPage(hostOverride: host),
          ),
        );
        await tester.pumpAndSettle();

        final freeTextFinder = find.byKey(
          const ValueKey<String>('img-tr-free-text-row'),
        );
        await tester.scrollUntilVisible(
          freeTextFinder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        // Nudge away from the top translucent navigation bar before tapping.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 160));
        await tester.pumpAndSettle();

        expect(freeTextFinder, findsOneWidget);
        expect(find.text('框外文字'), findsOneWidget);
        expect(find.textContaining('仅对话与旁白'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('img-tr-sfx-row')),
          findsOneWidget,
        );

        await tester.tap(freeTextFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.text('全部（含拟声词）').last);
        await tester.pumpAndSettle();

        expect(host.settings.value.freeText, equals(FreeTextPolicy.all));
      },
    );
  });
}
