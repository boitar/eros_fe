import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart' as dio;
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_bridge.dart';
import 'package:eros_fe/pages/image_view/translate/translate_layer_painter.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/translate/engine/detector_ogkalu.dart';
import 'package:eros_fe/translate/engine/model_assets.dart';
import 'package:eros_fe/translate/engine/sfx_filter.dart';
import 'package:eros_fe/translate/layout/chamfer_field.dart';
import 'package:eros_fe/translate/layout/contour_typesetter.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
import 'package:eros_fe/translate/layout/layout_models.dart';
import 'package:eros_fe/translate/providers/deepl_provider.dart';
import 'package:eros_fe/translate/providers/google_provider.dart';
import 'package:eros_fe/translate/providers/openai_compatible_provider.dart';
import 'package:eros_fe/translate/providers/provider_registry.dart';
import 'package:eros_fe/translate/scheduler/lane_pool.dart';
import 'package:eros_fe/translate/scheduler/translate_scheduler.dart';
import 'package:eros_fe/translate/service/image_translate_service.dart';
import 'package:eros_fe/translate/service/reader_translate_controller_impl.dart';
import 'package:eros_fe/translate/store/layer_repository.dart';
import 'package:eros_fe/translate/store/patch_store.dart';
import 'package:eros_fe/translate/store/secret_store.dart';
import 'package:eros_fe/translate/store/settings_store.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'fakes/fake_image_translate_host.dart';
import 'fakes/fake_reader_translate_controller.dart';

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
        // Phase 1 dialogueOnly pre-filter uses 0.36 floor: keeps 0.42, prunes 0.35 & 0.25.
        expect(dialogue, hasLength(1));
        expect(dialogue.every((b) => b.isFreeText), isTrue);
        expect(dialogue.first.textBox.left, closeTo(0.10, 0.001));

        final all = DetectorOgkalu.selectBubbles(
          boxes,
          freeTextPolicy: FreeTextPolicy.all,
        );
        // FreeTextPolicy.all retains the 0.30 floor: keeps 0.42 & 0.35 (sorted right-to-left).
        expect(all, hasLength(2));
        expect(all.first.textBox.left, closeTo(0.60, 0.001));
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

  group('10. Codex R1 review fixes (all 11 items)', () {
    test('Blocking #1: zero-drop typesetting preserves 100% of long p024 sentence & dense fallback', () {
      const analyzer = BubbleRoiAnalyzer();
      const typesetter = ContourTypesetter();
      const longText = '然而，如果发生交通事故，情况就有点不同了……';
      final field = analyzer.buildSyntheticContour(
        textBox: const Rect.fromLTRB(0.80, 0.08, 0.94, 0.24),
        bubbleBox: const Rect.fromLTRB(0.78, 0.06, 0.96, 0.26),
        imageWidth: 960,
        imageHeight: 1358,
        sourceEmNorm: 0.036,
        sourceColumnCount: 3,
      );
      final res = typesetter.typeset(
        text: longText,
        textBox: const Rect.fromLTRB(0.80, 0.08, 0.94, 0.24),
        bubbleBox: const Rect.fromLTRB(0.78, 0.06, 0.96, 0.26),
        field: field,
        orientation: TextOrientation.vertical,
        imageWidth: 960,
        imageHeight: 1358,
      );
      // Every single character of the normalized text must be present!
      expect(res.glyphs.length, equals(longText.runes.length));
      expect(res.glyphs.first.char, equals('然'));
      expect(res.glyphs.map((g) => g.char).join(), contains('然而'));
      expect(res.glyphs.map((g) => g.char).join(), contains('发生交通事故'));

      // Extreme dense fallback: 60 chars inside tiny 0.10x0.12 bubble still drops 0 chars.
      const denseText =
          '这是一段极长的译文用来验证极端小气泡绝对不会静默丢弃任何一个字符哪怕字号需要进一步缩小到完整网格兜底也能全部完整保留';
      final tinyField = analyzer.buildSyntheticContour(
        textBox: const Rect.fromLTRB(0.45, 0.45, 0.55, 0.57),
        bubbleBox: const Rect.fromLTRB(0.44, 0.44, 0.56, 0.58),
        imageWidth: 800,
        imageHeight: 1200,
        sourceEmNorm: 0.040,
      );
      final tinyRes = typesetter.typeset(
        text: denseText,
        textBox: const Rect.fromLTRB(0.45, 0.45, 0.55, 0.57),
        bubbleBox: const Rect.fromLTRB(0.44, 0.44, 0.56, 0.58),
        field: tinyField,
        orientation: TextOrientation.vertical,
        imageWidth: 800,
        imageHeight: 1200,
      );
      expect(tinyRes.glyphs.length, equals(denseText.runes.length));
    });

    test('Blocking #2: transactional pin migration never resurrects deleted pins, preserves concurrent edits, and rejects ties', () async {
      final repo = InMemoryLayerRepository();
      const boxA = Rect.fromLTRB(0.10, 0.10, 0.30, 0.30);
      const boxB = Rect.fromLTRB(0.60, 0.10, 0.80, 0.30);

      // Initial persisted layer has a pin on old_a.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'tx-pin-img',
          gid: '250',
          ser: 1,
          imageWidth: 800,
          imageHeight: 1200,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: 2,
          detectionGeneration: 1,
          bubbles: const [
            TranslationBubble(
              id: 'old_a',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: boxA,
              orientation: TextOrientation.vertical,
              sourceText: 'A',
            ),
            TranslationBubble(
              id: 'old_b',
              order: 1,
              kind: BubbleKind.dialogue,
              textBox: boxB,
              orientation: TextOrientation.vertical,
              sourceText: 'B',
            ),
          ],
          pins: const {
            'old_a': BubblePin(bubbleId: 'old_a', editedText: '已删除的旧手改'),
          },
          updatedAt: DateTime.utc(2026, 12, 4),
        ),
      );

      // Simulate concurrent user mutations DURING detection: delete old_a pin, add old_b edit.
      await repo.unpinBubble('tx-pin-img', 'old_a');
      await repo.pinBubble(
        'tx-pin-img',
        const BubblePin(bubbleId: 'old_b', editedText: '检测期间新保存的手改'),
      );

      // Now detection finishes and commits atomically via commitDetectedLayer.
      final committed = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'tx-pin-img',
          gid: '250',
          ser: 1,
          imageWidth: 800,
          imageHeight: 1200,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.605, 0.102, 0.798, 0.298),
              orientation: TextOrientation.vertical,
              sourceText: 'B',
            ),
            TranslationBubble(
              id: 'b1',
              order: 1,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.102, 0.101, 0.299, 0.299),
              orientation: TextOrientation.vertical,
              sourceText: 'A',
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 4),
        ),
      );

      expect(committed.detectionGeneration, greaterThan(1));
      expect(
        committed.pins.containsKey('b1'),
        isFalse,
        reason: 'Pin deleted during detection must NEVER be resurrected',
      );
      expect(
        committed.pins['b0']?.editedText,
        equals('检测期间新保存的手改'),
        reason: 'Pin edited during detection must migrate to mutual-best new bubble',
      );

      // Ambiguous tie test: two identical overlapping new bubbles must NOT misassign.
      final tiePrevious = TranslationLayer(
        imageKey: 'tie-img',
        gid: '250',
        ser: 1,
        imageWidth: 800,
        imageHeight: 1200,
        detectorId: 'det',
        ocrId: 'ocr',
        sourceLang: 'ja',
        bubbles: const [
          TranslationBubble(
            id: 'old_0',
            order: 0,
            kind: BubbleKind.dialogue,
            textBox: boxA,
            orientation: TextOrientation.vertical,
            sourceText: 'A',
          ),
        ],
        pins: const {'old_0': BubblePin(bubbleId: 'old_0', editedText: '手改')},
        updatedAt: DateTime.utc(2026, 12, 4),
      );
      final tieResult = migrateManualPinsMutualBest(tiePrevious, const [
        TranslationBubble(
          id: 'new_0',
          order: 0,
          kind: BubbleKind.dialogue,
          textBox: boxA,
          orientation: TextOrientation.vertical,
          sourceText: 'A1',
        ),
        TranslationBubble(
          id: 'new_1',
          order: 1,
          kind: BubbleKind.dialogue,
          textBox: boxA,
          orientation: TextOrientation.vertical,
          sourceText: 'A2',
        ),
      ]);
      expect(tieResult, isEmpty);
    });

    test('Blocking #3: stale detectionGeneration translations and render saves are atomically rejected', () async {
      final repo = InMemoryLayerRepository();
      final gen1 = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'gen-race-img',
          gid: '250',
          ser: 1,
          imageWidth: 800,
          imageHeight: 1200,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.1, 0.1, 0.3, 0.3),
              orientation: TextOrientation.vertical,
              sourceText: '旧B0',
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 4),
        ),
      );
      expect(gen1.detectionGeneration, greaterThan(0));

      // Re-detect advances generation strictly monotonically with completely different b0.
      final gen2 = await repo.commitDetectedLayer(
        gen1.copyWith(
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.narration,
              textBox: Rect.fromLTRB(0.6, 0.6, 0.8, 0.8),
              orientation: TextOrientation.vertical,
              sourceText: '新B0框外字',
              isFreeText: true,
            ),
          ],
        ),
      );
      expect(gen2.detectionGeneration, greaterThan(gen1.detectionGeneration));

      // Stale gen-1 network translation arrives late -> must be discarded!
      final staleUpsert = await repo.upsertSourceVersion(
        'gen-race-img',
        resultKey: 'google:v1:-:zh-Hans',
        sourceId: 'google',
        version: TranslationVersion(
          texts: const {'b0': '错配的旧译文'},
          createdAt: DateTime.utc(2026, 12, 4),
          ocrRevisions: const {'b0': 0},
        ),
        expectedDetectionGeneration: gen1.detectionGeneration,
      );
      expect(staleUpsert, isNull);

      // Stale gen-1 render save arrives late -> must be discarded!
      final committedStaleSave = await repo.saveLayer(
        gen1.copyWith(
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.1, 0.1, 0.3, 0.3),
              orientation: TextOrientation.vertical,
              sourceText: '旧B0',
              hasAnalyzedMetrics: true,
              inkArgb: 0xFFFF0000,
              patchFile: '250/stale_g1_v3.png',
            ),
          ],
        ),
        expectedDetectionGeneration: gen1.detectionGeneration,
      );
      expect(committedStaleSave, isFalse);

      final latest = (await repo.getLayer('gen-race-img'))!;
      expect(latest.detectionGeneration, equals(gen2.detectionGeneration));
      expect(latest.results, isEmpty);
      expect(latest.bubbles.single.sourceText, equals('新B0框外字'));
      expect(latest.bubbles.single.patchFile, isNull);
    });

    test('Important #4: thin black bubble corner arcs stay alpha == 0 (0 border erosion)', () {
      const analyzer = BubbleRoiAnalyzer();
      const w = 240;
      const h = 300;
      final canvas = img.Image(width: w, height: h, numChannels: 4);
      img.fill(canvas, color: img.ColorRgba8(255, 255, 255, 255));

      // Draw a tight 2px black elliptical bubble whose top-left and
      // bottom-left arcs graze right inside the padded textBox corners!
      const cx = 120.0;
      const cy = 150.0;
      const rx = 74.0;
      const ry = 104.0;
      final borderCoords = <(int, int)>[];
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final dOuter =
              math.pow((x - cx) / rx, 2) + math.pow((y - cy) / ry, 2);
          final dInner =
              math.pow((x - cx) / (rx - 2.4), 2) +
              math.pow((y - cy) / (ry - 2.4), 2);
          if (dOuter <= 1.0 && dInner > 1.0) {
            canvas.setPixel(x, y, img.ColorRgba8(24, 24, 24, 255));
            borderCoords.add((x, y));
          }
        }
      }
      // Paint interior vertical glyphs cleanly inside the ellipse.
      for (final colX in [96, 130]) {
        for (var r = 0; r < 4; r++) {
          _drawCrossGlyph(
            canvas,
            colX,
            86 + r * 34,
            18,
            img.ColorRgba8(20, 20, 20, 255),
          );
        }
      }

      // textBox tightly encloses glyphs so padded ROI overlaps the corner arcs!
      const textBox = Rect.fromLTRB(58 / w, 62 / h, 182 / w, 238 / h);
      const bubbleBox = Rect.fromLTRB(
        (cx - rx) / w,
        (cy - ry) / h,
        (cx + rx) / w,
        (cy + ry) / h,
      );
      final res = analyzer.analyzeAndPatch(
        sourceImage: canvas,
        textBox: textBox,
        bubbleBox: bubbleBox,
        generatePatch: true,
      );
      expect(res.patchPngBytes, isNotNull);
      expect(res.patchRect, isNotNull);
      final patchImg = img.decodePng(res.patchPngBytes!)!;
      final pRect = res.patchRect!;
      final px0 = (pRect.left * w).round();
      final py0 = (pRect.top * h).round();
      final px1 = (pRect.right * w).round();
      final py1 = (pRect.bottom * h).round();

      var checkedArcPixels = 0;
      var erodedArcPixels = 0;
      for (final (bx, by) in borderCoords) {
        if (bx >= px0 && bx < px1 && by >= py0 && by < py1) {
          checkedArcPixels++;
          final u = ((bx - px0) * patchImg.width ~/ math.max(1, px1 - px0))
              .clamp(0, patchImg.width - 1);
          final v = ((by - py0) * patchImg.height ~/ math.max(1, py1 - py0))
              .clamp(0, patchImg.height - 1);
          if (patchImg.getPixel(u, v).a > 10) {
            erodedArcPixels++;
          }
        }
      }
      expect(
        checkedArcPixels,
        greaterThan(20),
        reason: 'Fixture must actually overlap bubble border arcs',
      );
      expect(
        erodedArcPixels,
        equals(0),
        reason: 'Protected bubble border arc pixels must keep alpha == 0',
      );
    });

    test('Important #5: multi-column source bubbles stay balanced multi-column instead of collapsing to 1 column', () {
      const analyzer = BubbleRoiAnalyzer();
      const typesetter = ContourTypesetter();
      final field = analyzer.buildSyntheticContour(
        textBox: const Rect.fromLTRB(0.26, 0.19, 0.74, 0.81),
        bubbleBox: const Rect.fromLTRB(0.15, 0.09, 0.85, 0.91),
        imageWidth: 360,
        imageHeight: 380,
        sourceEmNorm: 0.072,
        sourceColumnCount: 2,
      );
      final res = typesetter.typeset(
        text: '真的吗？好开心！',
        textBox: const Rect.fromLTRB(0.26, 0.19, 0.74, 0.81),
        bubbleBox: const Rect.fromLTRB(0.15, 0.09, 0.85, 0.91),
        field: field,
        orientation: TextOrientation.vertical,
        imageWidth: 360,
        imageHeight: 380,
      );
      expect(res.glyphs.length, equals(8));
      final distinctCols = res.glyphs
          .map((g) => (g.center.dx * 100).round())
          .toSet();
      expect(
        distinctCols.length,
        greaterThanOrEqualTo(2),
        reason: '2-column source with 8 translated chars must lay out in >= 2 columns',
      );
    });

    test('Important #6: hasAnalyzedMetrics clears stale outline on real re-analysis & warm cache reuses exact cold glyphs', () async {
      final repo = InMemoryLayerRepository();
      const box = Rect.fromLTRB(0.2, 0.2, 0.6, 0.6);

      // Seed bubble with a stale outlineArgb from earlier analysis.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'metrics-clear-img',
          gid: '250',
          ser: 1,
          imageWidth: 400,
          imageHeight: 400,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          detectionGeneration: 1,
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: box,
              orientation: TextOrientation.vertical,
              sourceText: 'テスト',
              hasAnalyzedMetrics: true,
              inkArgb: 0xFF205060,
              outlineArgb: 0xFFFFFFFF,
              outlineWidthNorm: 0.004,
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 4),
        ),
      );

      // Unanalyzed warm save (`hasAnalyzedMetrics: false`) must KEEP existing outlineArgb.
      final base = (await repo.getLayer('metrics-clear-img'))!;
      await repo.saveLayer(
        base.copyWith(
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: box,
              orientation: TextOrientation.vertical,
              sourceText: 'テスト',
              hasAnalyzedMetrics: false,
              outlineArgb: null,
            ),
          ],
        ),
        expectedDetectionGeneration: 1,
      );
      expect(
        (await repo.getLayer('metrics-clear-img'))!.bubbles.single.outlineArgb,
        equals(0xFFFFFFFF),
      );

      // Real re-analysis (`hasAnalyzedMetrics: true`, `outlineArgb: null`) must CLEAR it!
      await repo.saveLayer(
        base.copyWith(
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: box,
              orientation: TextOrientation.vertical,
              sourceText: 'テスト',
              hasAnalyzedMetrics: true,
              inkArgb: 0xFF1A1A1A,
              outlineArgb: null,
              outlineWidthNorm: null,
            ),
          ],
        ),
        expectedDetectionGeneration: 1,
      );
      final afterClear = (await repo.getLayer('metrics-clear-img'))!;
      expect(afterClear.bubbles.single.outlineArgb, isNull);
      expect(afterClear.bubbles.single.inkArgb, equals(0xFF1A1A1A));
    });

    test('Important #7: patch filename includes detectionGeneration and self-heals when deleted from disk', () async {
      final tempDir = await Directory.systemTemp.createTemp('heal_250_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(255, 255, 255, 255),
        ink: img.ColorRgba8(30, 90, 95, 255),
      );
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

      const rKey = 'google:v1:-:zh-Hans';
      final layer = TranslationLayer(
        imageKey: 'heal-img-1',
        gid: '250',
        ser: 1,
        imageWidth: sample.image.width,
        imageHeight: sample.image.height,
        detectorId: 'det',
        ocrId: 'ocr',
        sourceLang: 'ja',
        pipelineVersion: TranslationLayer.currentPipelineVersion,
        detectionGeneration: 3,
        bubbles: [
          TranslationBubble(
            id: 'b0',
            order: 0,
            kind: BubbleKind.dialogue,
            textBox: sample.textBox,
            bubbleBox: sample.bubbleBox,
            orientation: TextOrientation.vertical,
            sourceText: 'テスト',
          ),
        ],
        results: {
          rKey: TranslationSourceResult(
            resultKey: rKey,
            sourceId: 'google',
            current: 0,
            versions: [
              TranslationVersion(
                texts: const {'b0': '测试自愈'},
                createdAt: DateTime.utc(2026, 12, 4),
                ocrRevisions: const {'b0': 0},
              ),
            ],
          ),
        },
        updatedAt: DateTime.utc(2026, 12, 4),
      );
      await repo.saveLayer(layer);

      final cold = await scheduler.renderLayer(
        layer: layer,
        resultKey: rKey,
        settings: const ImageTranslateSettings(),
        priority: 0,
        tag: 'cold',
        imageBytes: pngBytes,
      );
      final patchFile = cold.renders.single.patchFile!;
      expect(patchFile, endsWith('_g3_v3.png'));
      expect(await patchStore.patchExistsOnDisk(patchFile), isTrue);

      // Simulate iOS purging the patch file from disk.
      await File(patchStore.resolvePath(patchFile)).delete();
      expect(await patchStore.patchExistsOnDisk(patchFile), isFalse);

      var loadCalls = 0;
      final healed = await scheduler.renderLayer(
        layer: cold.layer,
        resultKey: rKey,
        settings: const ImageTranslateSettings(),
        priority: 0,
        tag: 'heal',
        loadBytesIfNeeded: () async {
          loadCalls++;
          return pngBytes;
        },
      );
      expect(loadCalls, equals(1));
      expect(
        await patchStore.patchExistsOnDisk(healed.renders.single.patchFile),
        isTrue,
      );
    });

    test('Important #8 & #10: bridge clears retained bubbles when free-text-only page becomes empty & picture key hashes full glyphs', () {
      final host = FakeImageTranslateHost();
      final controller = FakeReaderTranslateController(
        initial: const ReaderTranslateSnapshot(
          available: true,
          enabled: true,
          activeSourceId: 'google',
          currentSers: [1],
          currentProgress: 1.0,
          sources: fakeBuiltinSources,
          modelState: ModelDownloadState(ModelPhase.ready),
        ),
      );
      final bridge = ReaderTranslateBridge(host: host, controller: controller);
      addTearDown(() {
        bridge.dispose();
        host.dispose();
      });

      const freeBubble = BubbleRender(
        bubbleId: 'b0',
        order: 0,
        textBox: Rect.fromLTRB(0.1, 0.1, 0.3, 0.4),
        text: '丽日同学！',
        sourceText: '麗日さん！',
        glyphs: [
          GlyphPlacement('丽', Offset(0.2, 0.15), 0.04),
          GlyphPlacement('日', Offset(0.2, 0.25), 0.04),
        ],
        inkArgb: 0xFF2E828A,
        outlineArgb: 0xFFFFFFFF,
        outlineWidthNorm: 0.004,
        isFreeText: true,
        resultKey: 'google:v1:-:zh-Hans',
        version: 0,
        versionCount: 1,
      );

      bridge.ensurePageWatched(1);
      controller.setPage(
        1,
        const PageTranslateState(
          ser: 1,
          phase: PageTranslatePhase.ready,
          progress: 1.0,
          fromCache: true,
          bubbles: [freeBubble],
          revision: 1,
        ),
      );
      expect(bridge.bubblesToPaint(1), hasLength(1));

      // Switch freeText -> off: page settles to ready with empty bubbles.
      controller.setPage(
        1,
        const PageTranslateState(
          ser: 1,
          phase: PageTranslatePhase.ready,
          progress: 1.0,
          fromCache: true,
          bubbles: [],
          revision: 2,
        ),
      );
      expect(
        bridge.bubblesToPaint(1),
        isEmpty,
        reason: 'Settled empty page must clear stale retained free-text bubbles immediately',
      );

      // Important #10: modifying a later glyph coordinate must miss picture cache.
      var recordCalls = 0;
      ui.Picture makePic() {
        recordCalls++;
        final rec = ui.PictureRecorder();
        Canvas(rec);
        return rec.endRecording();
      }

      bridge.getOrRecordGlyphPicture(
        ser: 1,
        bubble: freeBubble,
        destSize: const Size(500.25, 800.50),
        fontFamily: 'system',
        record: makePic,
      );
      bridge.getOrRecordGlyphPicture(
        ser: 1,
        bubble: freeBubble,
        destSize: const Size(500.25, 800.50),
        fontFamily: 'system',
        record: makePic,
      );
      expect(recordCalls, equals(1));

      // Change second glyph coordinate only -> must re-record!
      const shiftedSecondGlyph = BubbleRender(
        bubbleId: 'b0',
        order: 0,
        textBox: Rect.fromLTRB(0.1, 0.1, 0.3, 0.4),
        text: '丽日同学！',
        sourceText: '麗日さん！',
        glyphs: [
          GlyphPlacement('丽', Offset(0.2, 0.15), 0.04),
          GlyphPlacement('日', Offset(0.2, 0.28), 0.04),
        ],
        inkArgb: 0xFF2E828A,
        outlineArgb: 0xFFFFFFFF,
        outlineWidthNorm: 0.004,
        isFreeText: true,
        resultKey: 'google:v1:-:zh-Hans',
        version: 0,
        versionCount: 1,
      );
      bridge.getOrRecordGlyphPicture(
        ser: 1,
        bubble: shiftedSecondGlyph,
        destSize: const Size(500.25, 800.50),
        fontFamily: 'system',
        record: makePic,
      );
      expect(recordCalls, equals(2));

      // Fractional destSize change must also re-record.
      bridge.getOrRecordGlyphPicture(
        ser: 1,
        bubble: shiftedSecondGlyph,
        destSize: const Size(500.75, 800.50),
        fontFamily: 'system',
        record: makePic,
      );
      expect(recordCalls, equals(3));
    });

    test('Important #9 & Minor #11: OCR crop honors 448px budget and rerecognizeSingleBubble refreshes isLikelySfx', () async {
      // Important #9: giant 2000x2000 image with huge 1200x1200 ROI stays <= 448x448.
      final hugeRgba = Uint8List(2000 * 2000 * 4);
      final boundedCrop = TranslateScheduler.cropGrayscaleForOcr(
        bubbleId: 'b_big',
        rgba: hugeRgba,
        imgWidth: 2000,
        imgHeight: 2000,
        rect: const Rect.fromLTRB(0.10, 0.10, 0.70, 0.70),
        orientation: TextOrientation.vertical,
      );
      expect(
        boundedCrop.width,
        lessThanOrEqualTo(TranslateScheduler.maxOcrCropDim),
      );
      expect(
        boundedCrop.height,
        lessThanOrEqualTo(TranslateScheduler.maxOcrCropDim),
      );
      expect(
        boundedCrop.width * boundedCrop.height,
        lessThanOrEqualTo(TranslateScheduler.maxOcrCropPixels),
      );

      // Minor #11: re-OCR turns a misclassified SFX free-text box into real dialogue.
      final repo = InMemoryLayerRepository();
      final tempDir = await Directory.systemTemp.createTemp('reocr_sfx_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawOutlinedTealFreeText();
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final layer = TranslationLayer(
        imageKey: 'reocr-sfx-img',
        gid: '250',
        ser: 1,
        imageWidth: sample.image.width,
        imageHeight: sample.image.height,
        detectorId: 'det',
        ocrId: 'ocr',
        sourceLang: 'ja',
        bubbles: [
          TranslationBubble(
            id: 'b0',
            order: 0,
            kind: BubbleKind.narration,
            textBox: sample.textBox,
            orientation: TextOrientation.vertical,
            sourceText: 'バタバタ',
            isFreeText: true,
            isLikelySfx: true,
          ),
        ],
        updatedAt: DateTime.utc(2026, 12, 4),
      );
      await repo.saveLayer(layer);

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {'b0': '麗日さん！'}),
        repository: repo,
        patchStore: PatchStore(tempDir.path),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      final refreshed = await scheduler.rerecognizeSingleBubble(
        layer: layer,
        bubbleId: 'b0',
        imageRef: TranslateImageRef(
          ser: 1,
          imageKey: 'reocr-sfx-img',
          loadBytes: () async => pngBytes,
        ),
        tag: 'reocr-sfx',
      );
      expect(refreshed, isNotNull);
      expect(refreshed!.bubbles.single.sourceText, equals('麗日さん！'));
      expect(
        refreshed.bubbles.single.isLikelySfx,
        isFalse,
        reason: 'Re-OCR into dialogue text must clear isLikelySfx so bubble becomes visible',
      );
    });
  });

  group('11. Codex R2 review fixes (all 6 groups)', () {
    test('R2 #1a: post-clear stale saveLayer/OCR/pin/version rejected and rebuilt generation never reused', () async {
      final repo = InMemoryLayerRepository();
      final gen1 = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'r2-clear-img',
          gid: '250',
          ser: 1,
          imageWidth: 800,
          imageHeight: 1200,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.1, 0.1, 0.3, 0.3),
              orientation: TextOrientation.vertical,
              sourceText: '原文1',
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );

      // Clear cache completely.
      await repo.deleteGallery('250');
      expect(await repo.getLayer('r2-clear-img'), isNull);

      // Stale guarded writes targeting cleared gen1 must all be rejected and
      // MUST NOT re-insert the deleted layer.
      expect(
        await repo.saveLayer(
          gen1,
          expectedDetectionGeneration: gen1.detectionGeneration,
        ),
        isFalse,
      );
      expect(await repo.getLayer('r2-clear-img'), isNull);
      expect(
        await repo.updateBubbleOcr(
          'r2-clear-img',
          bubbleId: 'b0',
          sourceText: '过期OCR',
          expectedDetectionGeneration: gen1.detectionGeneration,
        ),
        isNull,
      );
      expect(
        await repo.pinBubble(
          'r2-clear-img',
          const BubblePin(bubbleId: 'b0', editedText: '过期手改'),
          expectedDetectionGeneration: gen1.detectionGeneration,
        ),
        isNull,
      );
      expect(
        await repo.unpinBubble(
          'r2-clear-img',
          'b0',
          expectedDetectionGeneration: gen1.detectionGeneration,
        ),
        isNull,
      );
      expect(
        await repo.selectSourceVersion(
          'r2-clear-img',
          resultKey: 'google:v1:-:zh-Hans',
          version: 0,
          expectedDetectionGeneration: gen1.detectionGeneration,
        ),
        isNull,
      );

      // Immediate rebuild after cache clear must allocate a strictly newer
      // generation that never collides with in-flight gen1 tasks.
      final rebuilt = await repo.commitDetectedLayer(
        gen1.copyWith(
          detectionGeneration: 0,
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.5, 0.5, 0.7, 0.7),
              orientation: TextOrientation.vertical,
              sourceText: '重建后原文',
            ),
          ],
        ),
      );
      expect(
        rebuilt.detectionGeneration,
        greaterThan(gen1.detectionGeneration),
      );
      // Any late gen1 write arriving AFTER immediate rebuild is still rejected.
      expect(
        await repo.updateBubbleOcr(
          'r2-clear-img',
          bubbleId: 'b0',
          sourceText: '过期OCR撞上重建',
          expectedDetectionGeneration: gen1.detectionGeneration,
        ),
        isNull,
      );
      expect(
        (await repo.getLayer('r2-clear-img'))!.bubbles.single.sourceText,
        equals('重建后原文'),
      );
    });

    test('R2 #1b: stale single-bubble source switch aborts via TranslateCancelled and never pins new bubble', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_pin_race_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore(tempDir.path);
      final gen1 = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'r2-switch-img',
          gid: '250',
          ser: 1,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.1, 0.1, 0.3, 0.3),
              orientation: TextOrientation.vertical,
              sourceText: '旧句',
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );

      final gate = Completer<void>();
      final registry = ProviderRegistry(
        nativeBridge: _StubNativeTranslateBridge(),
        secretStore: InMemorySecretStore(),
        googleProvider: GoogleProvider(
          translateFn: (text, {required from, required to}) async {
            await gate.future;
            return '旧句谷歌译文';
          },
        ),
        isWindowsOverride: false,
      );
      final lanes = TranslateLanePool();
      addTearDown(lanes.dispose);
      final scheduler = TranslateScheduler(
        lanes: lanes,
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {}),
        repository: repo,
        patchStore: patchStore,
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      final settings = ValueNotifier<ImageTranslateSettings>(
        const ImageTranslateSettings(
          sourceOrder: ['system', 'google'],
          targetLang: 'zh-Hans',
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier<ModelDownloadState>(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '250',
          galleryLanguage: 'japanese',
          images: _SinglePageImageSource('r2-switch-img', Uint8List(0)),
        ),
        settingsListenable: settings,
        updateSettings: (updater) async {
          settings.value = updater(settings.value);
        },
        modelStateListenable: modelState,
        registry: registry,
        scheduler: scheduler,
        repository: repo,
        patchStore: patchStore,
        deviceCondition: _StubDeviceConditionProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
      );
      addTearDown(controller.dispose);

      // Start single-bubble source switch to `google` while on gen1.
      final switchFuture = controller.retranslateBubble(
        1,
        'b0',
        sourceId: 'google',
      );
      // Wait briefly so network provider is in flight.
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Concurrent re-detection commits gen2 with a brand-new b0.
      final gen2 = await repo.commitDetectedLayer(
        gen1.copyWith(
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.6, 0.6, 0.9, 0.9),
              orientation: TextOrientation.vertical,
              sourceText: '全新气泡',
            ),
          ],
        ),
      );

      // Release the stale google translation.
      gate.complete();
      await switchFuture;

      final persisted = (await repo.getLayer('r2-switch-img'))!;
      expect(persisted.detectionGeneration, equals(gen2.detectionGeneration));
      expect(
        persisted.pins,
        isEmpty,
        reason:
            'Stale single-bubble source switch must NEVER pin new gen2 bubble',
      );
      expect(
        persisted.results,
        isEmpty,
        reason: 'Stale google result must be rejected via TranslateCancelled',
      );
      expect(
        controller.page(1).value.bubbles,
        isEmpty,
        reason: 'Stale single-bubble switch must NOT publish old UI',
      );
      expect(
        controller.snapshot.value.notice,
        isNull,
        reason: 'TranslateCancelled abort must not surface an error notice',
      );
    });

    test('R2 #2: stale render never deletes newer g2 patch & corrupt PNG is auto-deleted and self-healed', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_patch_race_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore(tempDir.path);
      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(255, 255, 255, 255),
        ink: img.ColorRgba8(24, 24, 24, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));

      final gen1 = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'r2-patch-img',
          gid: '250',
          ser: 1,
          imageWidth: sample.image.width,
          imageHeight: sample.image.height,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: 'テスト',
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );
      final gen1Translated = (await repo.upsertSourceVersion(
        'r2-patch-img',
        resultKey: 'google:v1:-:zh-Hans',
        sourceId: 'google',
        version: TranslationVersion(
          texts: const {'b0': '旧代次译文'},
          createdAt: DateTime.utc(2026, 12, 5),
          ocrRevisions: const {'b0': 0},
        ),
        expectedDetectionGeneration: gen1.detectionGeneration,
      ))!;

      // Newer gen2 commits and writes its g2 patch BEFORE stale gen1 render runs.
      final gen2 = await repo.commitDetectedLayer(gen1Translated);
      final g2Patch = await patchStore.savePatch(
        gid: '250',
        imageKey: 'r2-patch-img',
        bubbleId: 'b0',
        pngBytes: pngBytes,
        detectionGeneration: gen2.detectionGeneration,
      );
      expect(await patchStore.patchExistsOnDisk(g2Patch), isTrue);

      // Even a direct stale cleanup call with keepGeneration == gen1 MUST NOT
      // delete newer g2 patches!
      await patchStore.deleteStalePatchesForImage(
        gid: '250',
        imageKey: 'r2-patch-img',
        keepGeneration: gen1.detectionGeneration,
      );
      expect(await patchStore.patchExistsOnDisk(g2Patch), isTrue);

      // Stale gen1 render runs late -> saveLayer rejected -> committed == false
      // and g2 patch stays intact on disk!
      final lanes = TranslateLanePool();
      addTearDown(lanes.dispose);
      final scheduler = TranslateScheduler(
        lanes: lanes,
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {}),
        repository: repo,
        patchStore: patchStore,
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      final staleRender = await scheduler.renderLayer(
        layer: gen1Translated,
        resultKey: 'google:v1:-:zh-Hans',
        settings: const ImageTranslateSettings(),
        priority: 0,
        tag: 'stale-render',
        imageBytes: pngBytes,
      );
      expect(staleRender.committed, isFalse);
      expect(staleRender.renders, isEmpty);
      expect(
        await patchStore.patchExistsOnDisk(g2Patch),
        isTrue,
        reason: 'Rejected stale render must NEVER delete newer g2 patch',
      );

      // Corrupt non-empty PNG on disk -> PatchImageLruCache deletes it and returns null.
      final corruptFile = await patchStore.savePatch(
        gid: '250',
        imageKey: 'r2-corrupt-img',
        bubbleId: 'b0',
        pngBytes: Uint8List.fromList([0x00, 0xFF, 0x13, 0x37, 0xDE, 0xAD]),
        detectionGeneration: gen2.detectionGeneration,
      );
      expect(await patchStore.patchExistsOnDisk(corruptFile), isTrue);
      final cache = PatchImageLruCache(
        store: patchStore,
        decoder: (_) async => throw StateError('Corrupt PNG bytes'),
      );
      addTearDown(cache.dispose);
      final decoded = await cache.getOrLoad(1, corruptFile);
      expect(decoded, isNull);
      expect(
        await patchStore.patchExistsOnDisk(corruptFile),
        isFalse,
        reason:
            'Corrupt PNG must be deleted from disk so next render self-heals',
      );
    });

    test('R2 #3: ambiguous/split manual editedText is preserved in unmatchedEdits & revoked pin never resurrects', () async {
      final repo = InMemoryLayerRepository();
      const boxOld = Rect.fromLTRB(0.10, 0.10, 0.30, 0.30);
      const boxRevoked = Rect.fromLTRB(0.55, 0.55, 0.75, 0.75);
      final gen1 = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'r2-unmatched-img',
          gid: '250',
          ser: 1,
          imageWidth: 800,
          imageHeight: 1200,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          bubbles: const [
            TranslationBubble(
              id: 'old_tie',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: boxOld,
              orientation: TextOrientation.vertical,
              sourceText: 'A',
            ),
            TranslationBubble(
              id: 'old_revoked',
              order: 1,
              kind: BubbleKind.dialogue,
              textBox: boxRevoked,
              orientation: TextOrientation.vertical,
              sourceText: 'B',
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );
      await repo.pinBubble(
        'r2-unmatched-img',
        const BubblePin(bubbleId: 'old_tie', editedText: '珍贵的歧义手改'),
        expectedDetectionGeneration: gen1.detectionGeneration,
      );
      await repo.pinBubble(
        'r2-unmatched-img',
        const BubblePin(bubbleId: 'old_revoked', editedText: '已撤销的手改'),
        expectedDetectionGeneration: gen1.detectionGeneration,
      );
      // User revokes old_revoked before re-detection commits.
      await repo.unpinBubble(
        'r2-unmatched-img',
        'old_revoked',
        expectedDetectionGeneration: gen1.detectionGeneration,
      );

      // Re-detection produces two identical tied boxes for old_tie (ambiguous)
      // and drops old_revoked's box.
      final gen2 = await repo.commitDetectedLayer(
        gen1.copyWith(
          bubbles: const [
            TranslationBubble(
              id: 'new_0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: boxOld,
              orientation: TextOrientation.vertical,
              sourceText: 'A1',
            ),
            TranslationBubble(
              id: 'new_1',
              order: 1,
              kind: BubbleKind.dialogue,
              textBox: boxOld,
              orientation: TextOrientation.vertical,
              sourceText: 'A2',
            ),
          ],
        ),
      );

      expect(gen2.pins, isEmpty, reason: 'Tied IoU must not misassign pin');
      expect(gen2.unmatchedEdits, hasLength(1));
      expect(gen2.unmatchedEdits.single.oldBubbleId, equals('old_tie'));
      expect(gen2.unmatchedEdits.single.editedText, equals('珍贵的歧义手改'));
      expect(gen2.unmatchedEdits.single.textBox, equals(boxOld));

      // JSON round-trip preserves unmatchedEdits, while legacy JSON defaults to [].
      final roundTrip = TranslationLayer.fromJson(gen2.toJson());
      expect(roundTrip.unmatchedEdits, equals(gen2.unmatchedEdits));
      final legacyJson = Map<String, Object?>.from(gen2.toJson())
        ..remove('unmatchedEdits');
      expect(TranslationLayer.fromJson(legacyJson).unmatchedEdits, isEmpty);
    });

    test('R2 #4: editing bubble B keeps bubble A exact cached cold-contour glyphs & re-typesets B with real pixels', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_per_bubble_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore(tempDir.path);
      // Construct a 2-bubble page (left bubble A, right bubble B).
      final page = img.Image(width: 640, height: 420, numChannels: 4);
      img.fill(page, color: img.ColorRgba8(230, 230, 230, 255));
      final white = img.ColorRgba8(255, 255, 255, 255);
      final ink = img.ColorRgba8(22, 22, 22, 255);
      // Bubble A on left, Bubble B on right.
      for (final cx in [160.0, 480.0]) {
        for (var y = 0; y < 420; y++) {
          for (var x = 0; x < 640; x++) {
            final dx = (x - cx) / 110.0;
            final dy = (y - 210.0) / 150.0;
            final d2 = dx * dx + dy * dy;
            if (d2 <= 0.94) {
              page.setPixel(x, y, white);
            } else if (d2 <= 1.0) {
              page.setPixel(x, y, ink);
            }
          }
        }
        for (var r = 0; r < 4; r++) {
          _drawCrossGlyph(page, (cx - 10).round(), 120 + r * 44, 18, ink);
        }
      }
      final pngBytes = Uint8List.fromList(img.encodePng(page));
      const boxA = Rect.fromLTRB(0.16, 0.24, 0.34, 0.76);
      const bubbleA = Rect.fromLTRB(0.08, 0.14, 0.42, 0.86);
      const boxB = Rect.fromLTRB(0.66, 0.24, 0.84, 0.76);
      const bubbleB = Rect.fromLTRB(0.58, 0.14, 0.92, 0.86);

      final gen1 = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'r2-edit-b-img',
          gid: '250',
          ser: 1,
          imageWidth: 640,
          imageHeight: 420,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: boxA,
              bubbleBox: bubbleA,
              orientation: TextOrientation.vertical,
              sourceText: '原文A',
            ),
            TranslationBubble(
              id: 'b1',
              order: 1,
              kind: BubbleKind.dialogue,
              textBox: boxB,
              bubbleBox: bubbleB,
              orientation: TextOrientation.vertical,
              sourceText: '原文B',
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );
      final translated = (await repo.upsertSourceVersion(
        'r2-edit-b-img',
        resultKey: 'google:v1:-:zh-Hans',
        sourceId: 'google',
        version: TranslationVersion(
          texts: const {'b0': '气泡甲的完整译文', 'b1': '气泡乙旧译文'},
          createdAt: DateTime.utc(2026, 12, 5),
          ocrRevisions: const {'b0': 0, 'b1': 0},
        ),
        expectedDetectionGeneration: gen1.detectionGeneration,
      ))!;

      final lanes = TranslateLanePool();
      addTearDown(lanes.dispose);
      final scheduler = TranslateScheduler(
        lanes: lanes,
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {}),
        repository: repo,
        patchStore: patchStore,
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      const settings = ImageTranslateSettings(
        fontSize: FontSizePolicy.perBubble,
      );

      // Cold render caches exact contour layouts for both A and B.
      final cold = await scheduler.renderLayer(
        layer: translated,
        resultKey: 'google:v1:-:zh-Hans',
        settings: settings,
        priority: 0,
        tag: 'cold',
        imageBytes: pngBytes,
      );
      expect(cold.committed, isTrue);
      final coldA = cold.renders.firstWhere((r) => r.bubbleId == 'b0');
      final coldPatchB = cold.layer.bubbles
          .firstWhere((b) => b.id == 'b1')
          .patchFile;

      // Edit ONLY bubble B via pinBubble.
      final afterEdit = (await repo.pinBubble(
        'r2-edit-b-img',
        const BubblePin(bubbleId: 'b1', editedText: '用户精修后的长译文内容'),
        expectedDetectionGeneration: gen1.detectionGeneration,
      ))!;

      var loadBytesCalls = 0;
      final warmAfterEdit = await scheduler.renderLayer(
        layer: afterEdit,
        resultKey: 'google:v1:-:zh-Hans',
        settings: settings,
        priority: 0,
        tag: 'warm-edit-b',
        loadBytesIfNeeded: () async {
          loadBytesCalls++;
          return pngBytes;
        },
      );
      expect(warmAfterEdit.committed, isTrue);
      expect(
        loadBytesCalls,
        equals(1),
        reason: 'Cache-missed bubble B should receive real source pixels for contour layout',
      );

      final warmA = warmAfterEdit.renders.firstWhere((r) => r.bubbleId == 'b0');
      final warmB = warmAfterEdit.renders.firstWhere((r) => r.bubbleId == 'b1');
      expect(warmA.glyphs.length, equals(coldA.glyphs.length));
      for (var i = 0; i < coldA.glyphs.length; i++) {
        expect(warmA.glyphs[i].char, equals(coldA.glyphs[i].char));
        expect(warmA.glyphs[i].center, equals(coldA.glyphs[i].center));
        expect(warmA.glyphs[i].fontSize, equals(coldA.glyphs[i].fontSize));
      }
      expect(warmB.text, equals('用户精修后的长译文内容'));
      expect(warmB.patchFile, equals(coldPatchB));
    });

    test('R2 #5: rerecognizeSingleBubble preserves sourceText, isLikelySfx & ocrRevision when OCR returns empty', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_empty_ocr_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final repo = InMemoryLayerRepository();
      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(255, 255, 255, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final gen1 = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'r2-empty-ocr-img',
          gid: '250',
          ser: 1,
          imageWidth: sample.image.width,
          imageHeight: sample.image.height,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.narration,
              textBox: sample.textBox,
              orientation: TextOrientation.vertical,
              sourceText: 'バタバタ',
              ocrRevision: 3,
              isFreeText: true,
              isLikelySfx: true,
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );

      final lanes = TranslateLanePool();
      addTearDown(lanes.dispose);
      final scheduler = TranslateScheduler(
        lanes: lanes,
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {'b0': '   '}),
        repository: repo,
        patchStore: PatchStore(tempDir.path),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final res = await scheduler.rerecognizeSingleBubble(
        layer: gen1,
        bubbleId: 'b0',
        imageRef: TranslateImageRef(
          ser: 1,
          imageKey: 'r2-empty-ocr-img',
          loadBytes: () async => pngBytes,
        ),
        tag: 'reocr-empty',
      );
      expect(res, isNotNull);
      final persisted = (await repo.getLayer('r2-empty-ocr-img'))!;
      final b0 = persisted.bubbles.single;
      expect(b0.sourceText, equals('バタバタ'));
      expect(b0.isLikelySfx, isTrue);
      expect(b0.ocrRevision, equals(3));
    });

    testWidgets(
      'R2 #6: unrounded PictureCacheKey, chunked OCR crops, and non-overlapping dense fallback grid',
      (tester) async {
        // 6a. Exact unrounded Size in _PictureCacheKey (100.001 != 100.004).
        final host = FakeImageTranslateHost();
        final controller = FakeReaderTranslateController();
        final bridge = ReaderTranslateBridge(
          host: host,
          controller: controller,
        );
        addTearDown(bridge.dispose);
        const bubble = BubbleRender(
          bubbleId: 'b0',
          order: 0,
          textBox: Rect.fromLTRB(0.1, 0.1, 0.3, 0.3),
          text: '测试',
          sourceText: 'テスト',
          glyphs: [
            GlyphPlacement('测', Offset(0.2, 0.15), 0.02),
            GlyphPlacement('试', Offset(0.2, 0.25), 0.02),
          ],
          inkArgb: 0xFF1A1A1A,
          resultKey: 'google:v1:-:zh-Hans',
          version: 0,
          versionCount: 1,
        );
        var records = 0;
        ui.Picture makePic() {
          records++;
          final rec = ui.PictureRecorder();
          Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 10, 10), Paint());
          return rec.endRecording();
        }

        bridge.getOrRecordGlyphPicture(
          ser: 1,
          bubble: bubble,
          destSize: const Size(100.001, 200.0),
          fontFamily: 'hei',
          record: makePic,
        );
        bridge.getOrRecordGlyphPicture(
          ser: 1,
          bubble: bubble,
          destSize: const Size(100.004, 200.0),
          fontFamily: 'hei',
          record: makePic,
        );
        expect(
          records,
          equals(2),
          reason: 'Unrounded destSize must not collide on 2-decimal rounding',
        );
      },
    );

    test('R2 #6b: chunked OCR crops bound peak memory & ultra-dense fallback grid avoids glyph overlap', () async {
      // Chunked OCR crops (<= 4 crops per recognize call on 9-bubble page).
      final tempDir = await Directory.systemTemp.createTemp('r2_chunk_ocr_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final blank = img.Image(width: 400, height: 400, numChannels: 4);
      img.fill(blank, color: img.ColorRgba8(255, 255, 255, 255));
      final blankPng = Uint8List.fromList(img.encodePng(blank));
      final batchSizes = <int>[];
      final boxes = <DetectedBox>[
        for (var i = 0; i < 9; i++)
          DetectedBox(
            Rect.fromLTWH(
              0.05 + (i % 3) * 0.30,
              0.05 + (i ~/ 3) * 0.30,
              0.20,
              0.20,
            ),
            DetectedClass.textBubble,
            0.95,
          ),
      ];
      final lanes = TranslateLanePool();
      addTearDown(lanes.dispose);
      final scheduler = TranslateScheduler(
        lanes: lanes,
        detector: _StaticDetector(boxes),
        ocr: _BatchRecordingOcr(batchSizes),
        repository: InMemoryLayerRepository(),
        patchStore: PatchStore(tempDir.path),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      await scheduler.ensureDetectedLayer(
        gid: '250',
        imageRef: TranslateImageRef(
          ser: 1,
          imageKey: 'r2-chunk-img',
          loadBytes: () async => blankPng,
        ),
        sourceLang: 'ja',
        priority: 0,
        tag: 'chunk-ocr',
      );
      expect(batchSizes, equals([4, 4, 1]));

      // Ultra-dense fallback grid (400 chars in a 0.04x0.05 box -> cell pitch
      // ~0.0022 < 0.0035) must follow cell pitch instead of clamping upward to
      // 0.0035 so adjacent glyphs never overlap.
      const analyzer = BubbleRoiAnalyzer();
      const typesetter = ContourTypesetter();
      const tinyBox = Rect.fromLTRB(0.10, 0.10, 0.14, 0.15);
      final tinyField = analyzer.buildSyntheticContour(
        textBox: tinyBox,
        bubbleBox: tinyBox,
        imageWidth: 1000,
        imageHeight: 1000,
      );
      final denseText = '密' * 400;
      final denseRes = typesetter.typeset(
        text: denseText,
        textBox: tinyBox,
        bubbleBox: tinyBox,
        field: tinyField,
        orientation: TextOrientation.vertical,
        imageWidth: 1000,
        imageHeight: 1000,
      );
      expect(denseRes.glyphs.length, equals(400));
      expect(denseRes.overflowFallback, isTrue);
      expect(
        denseRes.usedFontSize,
        lessThan(0.0035),
        reason: 'Ultra-dense fallback grid must follow cell pitch instead of clamping upward to 0.0035',
      );
      // Adjacent glyphs in the same column must stay strictly non-overlapping.
      final dy = (denseRes.glyphs[1].center.dy - denseRes.glyphs[0].center.dy)
          .abs();
      expect(
        dy,
        greaterThanOrEqualTo(denseRes.usedFontSize),
        reason: 'Adjacent cells in fallback grid must stay non-overlapping',
      );
    });
  });

  group('12. Codex R3 review fixes (patch race & unifyPage cache)', () {
    test('R3 #1a: corrupt decode race never deletes concurrently replaced valid PNG, still heals unchanged corrupt file, and skips delete when stale/disposed', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_patch_safe_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final patchStore = PatchStore(tempDir.path);
      final corruptBytes = Uint8List.fromList([0xDE, 0xAD, 0xBE, 0xEF, 0x01]);
      final validImg = img.Image(width: 8, height: 8, numChannels: 4);
      img.fill(validImg, color: img.ColorRgba8(10, 20, 30, 255));
      final validPng = Uint8List.fromList(img.encodePng(validImg));

      Future<ui.Image> makeUiImage() {
        final c = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          Uint8List(4),
          1,
          1,
          ui.PixelFormat.rgba8888,
          c.complete,
        );
        return c.future;
      }

      // Case 1: Disk file is atomically replaced with valid PNG WITHOUT
      // calling invalidate() while corrupt decode is in flight -> old failed
      // decode MUST NOT delete the newly written valid PNG.
      final path1 = await patchStore.savePatch(
        gid: '250',
        imageKey: 'r3-race1',
        bubbleId: 'b0',
        pngBytes: corruptBytes,
        detectionGeneration: 10,
      );
      final gate1 = Completer<void>();
      final cache1 = PatchImageLruCache(
        store: patchStore,
        decoder: (bytes) async {
          if (bytes.length == corruptBytes.length) {
            await gate1.future;
            return null;
          }
          return makeUiImage();
        },
      );
      addTearDown(cache1.dispose);
      final staleLoad1 = cache1.getOrLoad(1, path1);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await patchStore.savePatch(
        gid: '250',
        imageKey: 'r3-race1',
        bubbleId: 'b0',
        pngBytes: validPng,
        detectionGeneration: 10,
      );
      gate1.complete();
      expect(await staleLoad1, isNull);
      expect(
        await patchStore.patchExistsOnDisk(path1),
        isTrue,
        reason: 'Old corrupt decode must never delete atomically replaced valid PNG',
      );
      expect(await patchStore.readPatchBytes(path1), equals(validPng));

      // Case 2: Disk file replaced AND invalidated + newly loaded into cache
      // while old corrupt decode is still pending -> old decode must NOT
      // delete disk file and must NOT evict the freshly cached valid image.
      final path2 = await patchStore.savePatch(
        gid: '250',
        imageKey: 'r3-race2',
        bubbleId: 'b0',
        pngBytes: corruptBytes,
        detectionGeneration: 10,
      );
      final gate2 = Completer<void>();
      final cache2 = PatchImageLruCache(
        store: patchStore,
        decoder: (bytes) async {
          if (bytes.length == corruptBytes.length) {
            await gate2.future;
            throw StateError('Corrupt PNG');
          }
          return makeUiImage();
        },
      );
      addTearDown(cache2.dispose);
      final staleLoad2 = cache2.getOrLoad(1, path2);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await patchStore.savePatch(
        gid: '250',
        imageKey: 'r3-race2',
        bubbleId: 'b0',
        pngBytes: validPng,
        detectionGeneration: 10,
      );
      cache2.invalidate(path2);
      final freshImg = await cache2.getOrLoad(1, path2);
      expect(freshImg, isNotNull);
      gate2.complete();
      expect(await staleLoad2, isNull);
      expect(await patchStore.patchExistsOnDisk(path2), isTrue);
      expect(
        cache2.length,
        equals(1),
        reason: 'Stale failed decode must not invalidate freshly cached entry',
      );

      // Case 3: Unchanged corrupt file on disk + non-stale load -> deleted.
      final path3 = await patchStore.savePatch(
        gid: '250',
        imageKey: 'r3-heal3',
        bubbleId: 'b0',
        pngBytes: corruptBytes,
        detectionGeneration: 10,
      );
      final cache3 = PatchImageLruCache(
        store: patchStore,
        decoder: (_) async => null,
      );
      addTearDown(cache3.dispose);
      expect(await cache3.getOrLoad(1, path3), isNull);
      expect(
        await patchStore.patchExistsOnDisk(path3),
        isFalse,
        reason: 'Unchanged corrupt file must be deleted so next render heals',
      );

      // Case 4: Disposed / stale load failing decode MUST NOT delete disk file.
      final path4 = await patchStore.savePatch(
        gid: '250',
        imageKey: 'r3-disposed4',
        bubbleId: 'b0',
        pngBytes: corruptBytes,
        detectionGeneration: 10,
      );
      final gate4 = Completer<void>();
      final cache4 = PatchImageLruCache(
        store: patchStore,
        decoder: (_) async {
          await gate4.future;
          return null;
        },
      );
      final disposedLoad = cache4.getOrLoad(1, path4);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      cache4.dispose();
      gate4.complete();
      expect(await disposedLoad, isNull);
      expect(
        await patchStore.patchExistsOnDisk(path4),
        isTrue,
        reason: 'Disposed/stale load failure must not delete disk patch',
      );
    });

    test('R3 #1b: concurrent savePatch calls to the same path all succeed with zero leftover .tmp files', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_tmp_race_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final patchStore = PatchStore(tempDir.path);
      final payloads = [
        for (var i = 0; i < 8; i++)
          Uint8List.fromList(List<int>.filled(64 + i * 7, 10 + i)),
      ];

      final paths = await Future.wait([
        for (final bytes in payloads)
          patchStore.savePatch(
            gid: '250',
            imageKey: 'same-img',
            bubbleId: 'b0',
            pngBytes: bytes,
            detectionGeneration: 77,
          ),
      ]);
      expect(paths.toSet().length, equals(1));

      final finalBytes = await patchStore.readPatchBytes(paths.first);
      expect(finalBytes, isNotNull);
      final matchesOne = payloads.any(
        (p) =>
            p.length == finalBytes!.length &&
            List.generate(
              p.length,
              (i) => p[i] == finalBytes[i],
            ).every((v) => v),
      );
      expect(matchesOne, isTrue);

      final gidDir = Directory('${tempDir.path}/250');
      final files = gidDir
          .listSync()
          .whereType<File>()
          .map((f) => f.path)
          .toList();
      expect(
        files.where((f) => f.endsWith('.tmp')),
        isEmpty,
        reason: 'No leftover .tmp files after concurrent savePatch calls',
      );
    });

    test('R3 #2a: unifyPage cold render stores post-analysis signature so first warm reopen hits cache directly', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_unify_hit_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore(tempDir.path);

      final page = img.Image(width: 640, height: 420, numChannels: 4);
      img.fill(page, color: img.ColorRgba8(230, 230, 230, 255));
      final white = img.ColorRgba8(255, 255, 255, 255);
      final ink = img.ColorRgba8(24, 24, 24, 255);
      for (final cx in [160.0, 480.0]) {
        for (var y = 0; y < 420; y++) {
          for (var x = 0; x < 640; x++) {
            final dx = (x - cx) / 110.0;
            final dy = (y - 210.0) / 150.0;
            final d2 = dx * dx + dy * dy;
            if (d2 <= 0.94) {
              page.setPixel(x, y, white);
            } else if (d2 <= 1.0) {
              page.setPixel(x, y, ink);
            }
          }
        }
        for (var r = 0; r < 4; r++) {
          _drawCrossGlyph(page, (cx - 10).round(), 120 + r * 44, 18, ink);
        }
      }
      final pngBytes = Uint8List.fromList(img.encodePng(page));
      const boxA = Rect.fromLTRB(0.16, 0.24, 0.34, 0.76);
      const bubbleA = Rect.fromLTRB(0.08, 0.14, 0.42, 0.86);
      const boxB = Rect.fromLTRB(0.66, 0.24, 0.84, 0.76);
      const bubbleB = Rect.fromLTRB(0.58, 0.14, 0.92, 0.86);

      final gen1 = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'r3-unify-warm-img',
          gid: '250',
          ser: 1,
          imageWidth: 640,
          imageHeight: 420,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: boxA,
              bubbleBox: bubbleA,
              orientation: TextOrientation.vertical,
              sourceText: '原文甲',
            ),
            TranslationBubble(
              id: 'b1',
              order: 1,
              kind: BubbleKind.dialogue,
              textBox: boxB,
              bubbleBox: bubbleB,
              orientation: TextOrientation.vertical,
              sourceText: '原文乙',
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );
      final translated = (await repo.upsertSourceVersion(
        'r3-unify-warm-img',
        resultKey: 'google:v1:-:zh-Hans',
        sourceId: 'google',
        version: TranslationVersion(
          texts: const {'b0': '统一字号甲译文', 'b1': '统一字号乙译文'},
          createdAt: DateTime.utc(2026, 12, 5),
          ocrRevisions: const {'b0': 0, 'b1': 0},
        ),
        expectedDetectionGeneration: gen1.detectionGeneration,
      ))!;

      final countingRunner = _CountingLayoutRunner();
      final lanes = TranslateLanePool();
      addTearDown(lanes.dispose);
      final scheduler = TranslateScheduler(
        lanes: lanes,
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {}),
        repository: repo,
        patchStore: patchStore,
        layoutRunner: countingRunner,
      );
      const unifySettings = ImageTranslateSettings(
        fontSize: FontSizePolicy.unifyPage,
      );

      final cold = await scheduler.renderLayer(
        layer: translated,
        resultKey: 'google:v1:-:zh-Hans',
        settings: unifySettings,
        priority: 0,
        tag: 'unify-cold',
        imageBytes: pngBytes,
      );
      expect(cold.committed, isTrue);
      expect(countingRunner.calls, equals(1));

      // First warm reopen right after cold render must hit cache with 0
      // layout calls and 0 image loads!
      final persisted = (await repo.getLayer('r3-unify-warm-img'))!;
      expect(persisted.bubbles.every((b) => b.sourceEmNorm != null), isTrue);
      expect(
        persisted.bubbles.every(
          (b) => b.cachedLayout?.unifiedFontSizeNorm != null,
        ),
        isTrue,
      );
      var loadBytesCalls = 0;
      final warm = await scheduler.renderLayer(
        layer: persisted,
        resultKey: 'google:v1:-:zh-Hans',
        settings: unifySettings,
        priority: 0,
        tag: 'unify-warm',
        loadBytesIfNeeded: () async {
          loadBytesCalls++;
          return pngBytes;
        },
      );
      expect(warm.committed, isTrue);
      expect(
        countingRunner.calls,
        equals(1),
        reason: 'First warm reopen under unifyPage must hit post-analysis cache directly',
      );
      expect(loadBytesCalls, equals(0));
      expect(warm.renders.length, equals(cold.renders.length));
      for (var i = 0; i < cold.renders.length; i++) {
        expect(
          warm.renders[i].glyphs.length,
          equals(cold.renders[i].glyphs.length),
        );
        for (var j = 0; j < cold.renders[i].glyphs.length; j++) {
          expect(
            warm.renders[i].glyphs[j].center,
            equals(cold.renders[i].glyphs[j].center),
          );
          expect(
            warm.renders[i].glyphs[j].fontSize,
            equals(cold.renders[i].glyphs[j].fontSize),
          );
        }
      }
    });

    test('R3 #2b: unifyPage re-typesets cached neighbor A when unifiedFontSize shifts, preserves A & syncs signature when unchanged', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_unify_sync_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore(tempDir.path);
      const boxA = Rect.fromLTRB(0.10, 0.20, 0.35, 0.80);
      const boxB = Rect.fromLTRB(0.60, 0.20, 0.85, 0.80);

      final patchA = await patchStore.savePatch(
        gid: '250',
        imageKey: 'r3-sync-img',
        bubbleId: 'b0',
        pngBytes: Uint8List.fromList([1, 2, 3, 4]),
        detectionGeneration: 1,
      );
      final patchB = await patchStore.savePatch(
        gid: '250',
        imageKey: 'r3-sync-img',
        bubbleId: 'b1',
        pngBytes: Uint8List.fromList([1, 2, 3, 4]),
        detectionGeneration: 1,
      );

      // Build a synthetic pre-analysis signature matching A's cachedLayout so
      // A is initially reused while B misses (cachedLayout == null).
      const initialTextA = '邻居气泡甲';
      const initialTextB = '补分析气泡乙';
      final preSig =
          'unify:1000x1000;'
          'b0@em=0.020000:tb=0.100000,0.200000,0.350000,0.800000:bb=null;'
          'b1@txt=${initialTextB.length}:${Uri.encodeComponent(initialTextB)}:tb=0.600000,0.200000,0.850000,0.800000:bb=null;';
      const origGlyphsA = [
        GlyphPlacement('邻', Offset(0.22, 0.30), 0.0192),
        GlyphPlacement('居', Offset(0.22, 0.35), 0.0192),
        GlyphPlacement('气', Offset(0.22, 0.40), 0.0192),
        GlyphPlacement('泡', Offset(0.22, 0.45), 0.0192),
        GlyphPlacement('甲', Offset(0.22, 0.50), 0.0192),
      ];

      // Sub-case 1: B's analysis yields a larger sourceEm -> unifiedFontSize
      // shifts from 0.0192 to 0.0360 -> cached neighbor A MUST be re-typeset
      // to the new unified font size!
      final baseLayer = TranslationLayer(
        imageKey: 'r3-sync-img',
        gid: '250',
        ser: 1,
        imageWidth: 1000,
        imageHeight: 1000,
        detectorId: 'det',
        ocrId: 'ocr',
        sourceLang: 'ja',
        pipelineVersion: TranslationLayer.currentPipelineVersion,
        detectionGeneration: 1,
        bubbles: [
          TranslationBubble(
            id: 'b0',
            order: 0,
            kind: BubbleKind.dialogue,
            textBox: boxA,
            orientation: TextOrientation.vertical,
            sourceText: 'A',
            hasAnalyzedMetrics: true,
            inkArgb: 0xFF1A1A1A,
            sourceEmNorm: 0.020,
            patchFile: patchA,
            patchRect: boxA,
            cachedLayout: CachedBubbleLayout(
              resultKey: 'google:v1:-:zh-Hans',
              version: 0,
              text: initialTextA,
              fontSizePolicy: FontSizePolicy.unifyPage.name,
              horizontalPolicy: HorizontalTextPolicy.followSource.name,
              glyphs: origGlyphsA,
              pageLayoutSignature: preSig,
              unifiedFontSizeNorm: 0.0192,
            ),
          ),
          TranslationBubble(
            id: 'b1',
            order: 1,
            kind: BubbleKind.dialogue,
            textBox: boxB,
            orientation: TextOrientation.vertical,
            sourceText: 'B',
            patchFile: patchB,
            patchRect: boxB,
          ),
        ],
        results: {
          'google:v1:-:zh-Hans': TranslationSourceResult(
            resultKey: 'google:v1:-:zh-Hans',
            sourceId: 'google',
            versions: [
              TranslationVersion(
                texts: const {'b0': initialTextA, 'b1': initialTextB},
                createdAt: DateTime.utc(2026, 12, 5),
                ocrRevisions: const {'b0': 0, 'b1': 0},
              ),
            ],
            current: 0,
          ),
        },
        updatedAt: DateTime.utc(2026, 12, 5),
      );
      await repo.saveLayer(baseLayer);

      final shiftingRunner = _FakeUnifiedRunner(
        unifiedEm: 0.036,
        analyzedEmForB: 0.038,
      );
      final lanes = TranslateLanePool();
      addTearDown(lanes.dispose);
      final schedulerShift = TranslateScheduler(
        lanes: lanes,
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {}),
        repository: repo,
        patchStore: patchStore,
        layoutRunner: shiftingRunner,
      );
      const unifySettings = ImageTranslateSettings(
        fontSize: FontSizePolicy.unifyPage,
      );
      final shifted = await schedulerShift.renderLayer(
        layer: baseLayer,
        resultKey: 'google:v1:-:zh-Hans',
        settings: unifySettings,
        priority: 0,
        tag: 'shift',
      );
      expect(shifted.committed, isTrue);
      expect(
        shiftingRunner.calls,
        equals(2),
        reason: 'Diverged unifiedFontSizeNorm must trigger a second-pass re-typeset for A',
      );
      final shiftedA = shifted.renders.firstWhere((r) => r.bubbleId == 'b0');
      expect(shiftedA.glyphs.first.fontSize, closeTo(0.036, 1e-6));
      final persistedShifted = (await repo.getLayer('r3-sync-img'))!;
      final uA = persistedShifted.bubbles
          .firstWhere((b) => b.id == 'b0')
          .cachedLayout!
          .unifiedFontSizeNorm!;
      final uB = persistedShifted.bubbles
          .firstWhere((b) => b.id == 'b1')
          .cachedLayout!
          .unifiedFontSizeNorm!;
      expect((uA - uB).abs(), lessThanOrEqualTo(1e-6));

      // Sub-case 2: B analyzes to a value that leaves unifiedFontSizeNorm
      // unchanged (0.0192) -> A keeps its exact original cached glyphs AND
      // updates its cachedLayout.pageLayoutSignature to postPageLayoutSig so
      // the next warm reopen hits with 0 layout calls!
      await repo.saveLayer(baseLayer);
      final stableRunner = _FakeUnifiedRunner(
        unifiedEm: 0.0192,
        analyzedEmForB: 0.020,
      );
      final schedulerStable = TranslateScheduler(
        lanes: lanes,
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {}),
        repository: repo,
        patchStore: patchStore,
        layoutRunner: stableRunner,
      );
      final stable = await schedulerStable.renderLayer(
        layer: baseLayer,
        resultKey: 'google:v1:-:zh-Hans',
        settings: unifySettings,
        priority: 0,
        tag: 'stable',
      );
      expect(stable.committed, isTrue);
      expect(stableRunner.calls, equals(1));
      final stableA = stable.renders.firstWhere((r) => r.bubbleId == 'b0');
      expect(stableA.glyphs, equals(origGlyphsA));
      final persistedStable = (await repo.getLayer('r3-sync-img'))!;
      final sigA = persistedStable.bubbles
          .firstWhere((b) => b.id == 'b0')
          .cachedLayout!
          .pageLayoutSignature;
      final sigB = persistedStable.bubbles
          .firstWhere((b) => b.id == 'b1')
          .cachedLayout!
          .pageLayoutSignature;
      expect(sigA, equals(sigB));
      expect(sigA, isNot(equals(preSig)));

      // Next warm open must hit directly with 0 additional layout calls.
      final warmAfterSync = await schedulerStable.renderLayer(
        layer: persistedStable,
        resultKey: 'google:v1:-:zh-Hans',
        settings: unifySettings,
        priority: 0,
        tag: 'stable-warm',
      );
      expect(warmAfterSync.committed, isTrue);
      expect(stableRunner.calls, equals(1));
    });

    test('R3 #2c: unifyPage with sourceEmNorm == null invalidates cache on equal-length text with different cellCount', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_unify_txt_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore(tempDir.path);
      const boxA = Rect.fromLTRB(0.10, 0.15, 0.35, 0.80);
      const boxB = Rect.fromLTRB(0.60, 0.15, 0.85, 0.80);
      final patchA = await patchStore.savePatch(
        gid: '250',
        imageKey: 'r3-eqlen-img',
        bubbleId: 'b0',
        pngBytes: Uint8List.fromList([1, 2, 3, 4]),
        detectionGeneration: 1,
      );
      final patchB = await patchStore.savePatch(
        gid: '250',
        imageKey: 'r3-eqlen-img',
        bubbleId: 'b1',
        pngBytes: Uint8List.fromList([1, 2, 3, 4]),
        detectionGeneration: 1,
      );
      final layer = TranslationLayer(
        imageKey: 'r3-eqlen-img',
        gid: '250',
        ser: 1,
        imageWidth: 800,
        imageHeight: 1200,
        detectorId: 'det',
        ocrId: 'ocr',
        sourceLang: 'ja',
        pipelineVersion: TranslationLayer.currentPipelineVersion,
        detectionGeneration: 1,
        bubbles: [
          TranslationBubble(
            id: 'b0',
            order: 0,
            kind: BubbleKind.dialogue,
            textBox: boxA,
            orientation: TextOrientation.vertical,
            sourceText: 'A',
            patchFile: patchA,
            patchRect: boxA,
          ),
          TranslationBubble(
            id: 'b1',
            order: 1,
            kind: BubbleKind.dialogue,
            textBox: boxB,
            orientation: TextOrientation.vertical,
            sourceText: 'B',
            patchFile: patchB,
            patchRect: boxB,
          ),
        ],
        results: {
          'google:v1:-:zh-Hans': TranslationSourceResult(
            resultKey: 'google:v1:-:zh-Hans',
            sourceId: 'google',
            versions: [
              TranslationVersion(
                // Both 6 chars, but '123！？甲' packs into fewer cells (TCY)
                // than '一二三四五六'.
                texts: const {'b0': '甲乙丙丁', 'b1': '一二三四五六'},
                createdAt: DateTime.utc(2026, 12, 5),
                ocrRevisions: const {'b0': 0, 'b1': 0},
              ),
            ],
            current: 0,
          ),
        },
        updatedAt: DateTime.utc(2026, 12, 5),
      );
      await repo.saveLayer(layer);

      final countingRunner = _CountingLayoutRunner();
      final lanes = TranslateLanePool();
      addTearDown(lanes.dispose);
      final scheduler = TranslateScheduler(
        lanes: lanes,
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {}),
        repository: repo,
        patchStore: patchStore,
        layoutRunner: countingRunner,
      );
      const unifySettings = ImageTranslateSettings(
        fontSize: FontSizePolicy.unifyPage,
      );

      // Initial render without source pixels -> sourceEmNorm remains null.
      final r1 = await scheduler.renderLayer(
        layer: layer,
        resultKey: 'google:v1:-:zh-Hans',
        settings: unifySettings,
        priority: 0,
        tag: 'eqlen-1',
      );
      expect(r1.committed, isTrue);
      expect(countingRunner.calls, equals(1));
      final saved1 = (await repo.getLayer('r3-eqlen-img'))!;
      expect(saved1.bubbles.every((b) => b.sourceEmNorm == null), isTrue);

      // Edit b1 to an equal-length (6 chars) string with different cellCount
      // (TCY '123' + paired '！？' + '甲' = 3 cells instead of 6).
      final edited = (await repo.pinBubble(
        'r3-eqlen-img',
        const BubblePin(bubbleId: 'b1', editedText: '123！？甲'),
        expectedDetectionGeneration: 1,
      ))!;
      expect('123！？甲'.length, equals('一二三四五六'.length));

      final r2 = await scheduler.renderLayer(
        layer: edited,
        resultKey: 'google:v1:-:zh-Hans',
        settings: unifySettings,
        priority: 0,
        tag: 'eqlen-2',
      );
      expect(r2.committed, isTrue);
      expect(
        countingRunner.calls,
        equals(2),
        reason: 'Equal-length text with different cellCount must invalidate unifyPage signature',
      );
      // Because b0's pageLayoutSignature also changed, b0 must NOT be marked
      // skipLayout in the new layout pass.
      expect(
        countingRunner.lastSkippedIds,
        isEmpty,
        reason: 'b0 must not falsely hit old signature when b1 text changed',
      );
    });
  });

  group('13. Codex R3 final Important fixes (empty exits & path lock)', () {
    test('R3 Important #1: renderLayer empty exits (visibleBubbles & resolvedById) enforce detectionGeneration', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_empty_gen_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore(tempDir.path);
      final lanes = TranslateLanePool();
      addTearDown(lanes.dispose);
      final scheduler = TranslateScheduler(
        lanes: lanes,
        detector: _StaticDetector(const []),
        ocr: _StaticOcr(const {}),
        repository: repo,
        patchStore: patchStore,
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      // 1. visibleBubbles.isEmpty path (free-text bubble hidden by FreeTextPolicy.off).
      final gen1EmptyVis = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'r3-empty-vis',
          gid: '250',
          ser: 1,
          imageWidth: 800,
          imageHeight: 1200,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.narration,
              textBox: Rect.fromLTRB(0.1, 0.1, 0.3, 0.3),
              orientation: TextOrientation.vertical,
              sourceText: '框外字',
              isFreeText: true,
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );
      const offSettings = ImageTranslateSettings(freeText: FreeTextPolicy.off);
      final currentVis = await scheduler.renderLayer(
        layer: gen1EmptyVis,
        resultKey: 'google:v1:-:zh-Hans',
        settings: offSettings,
        priority: 0,
        tag: 'vis-current',
      );
      expect(currentVis.committed, isTrue);
      expect(currentVis.renders, isEmpty);

      // Supersede with gen2 -> rendering stale gen1 empty-visible snapshot must return committed == false.
      await repo.commitDetectedLayer(
        gen1EmptyVis.copyWith(
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.2, 0.2, 0.4, 0.4),
              orientation: TextOrientation.vertical,
              sourceText: '新对白',
            ),
          ],
        ),
      );
      final staleVisAfterGen2 = await scheduler.renderLayer(
        layer: gen1EmptyVis,
        resultKey: 'google:v1:-:zh-Hans',
        settings: offSettings,
        priority: 0,
        tag: 'vis-gen2',
      );
      expect(staleVisAfterGen2.committed, isFalse);

      // Clear gallery -> rendering stale snapshot must also return committed == false.
      await repo.deleteGallery('250');
      final staleVisAfterClear = await scheduler.renderLayer(
        layer: gen1EmptyVis,
        resultKey: 'google:v1:-:zh-Hans',
        settings: offSettings,
        priority: 0,
        tag: 'vis-clear',
      );
      expect(staleVisAfterClear.committed, isFalse);

      // 2. resolvedById.isEmpty path (visible dialogue bubble, no translation for resultKey).
      final gen1EmptyRes = await repo.commitDetectedLayer(
        TranslationLayer(
          imageKey: 'r3-empty-res',
          gid: '250',
          ser: 2,
          imageWidth: 800,
          imageHeight: 1200,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.1, 0.1, 0.3, 0.3),
              orientation: TextOrientation.vertical,
              sourceText: '未翻译气泡',
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );
      final currentRes = await scheduler.renderLayer(
        layer: gen1EmptyRes,
        resultKey: 'google:v1:-:zh-Hans',
        settings: const ImageTranslateSettings(),
        priority: 0,
        tag: 'res-current',
      );
      expect(currentRes.committed, isTrue);
      expect(currentRes.renders, isEmpty);

      // Supersede with gen2 -> rendering stale gen1 must return committed == false.
      await repo.commitDetectedLayer(gen1EmptyRes);
      final staleResAfterGen2 = await scheduler.renderLayer(
        layer: gen1EmptyRes,
        resultKey: 'google:v1:-:zh-Hans',
        settings: const ImageTranslateSettings(),
        priority: 0,
        tag: 'res-gen2',
      );
      expect(staleResAfterGen2.committed, isFalse);

      // Clear gallery -> rendering stale gen1 must return committed == false.
      await repo.deleteGallery('250');
      final staleResAfterClear = await scheduler.renderLayer(
        layer: gen1EmptyRes,
        resultKey: 'google:v1:-:zh-Hans',
        settings: const ImageTranslateSettings(),
        priority: 0,
        tag: 'res-clear',
      );
      expect(staleResAfterClear.committed, isFalse);
    });

    test('R3 Important #2a: PatchStore per-path lock serializes interleaved deletePatchFileIfMatches & savePatch without deleting valid bytes', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_path_lock_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final patchStore = PatchStore(tempDir.path);
      final corruptBytes = Uint8List.fromList([0x00, 0x11, 0x22, 0x33, 0x44]);
      final validBytes = Uint8List.fromList([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x99,
        0xAA,
      ]);

      // Stress 20 rounds of interleaved compare-delete vs atomic savePatch on
      // the exact same path, alternating launch order. In every single round
      // the newly written validBytes MUST survive intact on disk.
      for (var round = 0; round < 20; round++) {
        final path = await patchStore.savePatch(
          gid: '250',
          imageKey: 'lock-img-$round',
          bubbleId: 'b0',
          pngBytes: corruptBytes,
          detectionGeneration: 100 + round,
        );
        if (round.isEven) {
          final delFut = patchStore.deletePatchFileIfMatches(
            path,
            corruptBytes,
          );
          final saveFut = patchStore.savePatch(
            gid: '250',
            imageKey: 'lock-img-$round',
            bubbleId: 'b0',
            pngBytes: validBytes,
            detectionGeneration: 100 + round,
          );
          await Future.wait([delFut, saveFut]);
        } else {
          final saveFut = patchStore.savePatch(
            gid: '250',
            imageKey: 'lock-img-$round',
            bubbleId: 'b0',
            pngBytes: validBytes,
            detectionGeneration: 100 + round,
          );
          final delFut = patchStore.deletePatchFileIfMatches(
            path,
            corruptBytes,
          );
          final results = await Future.wait([saveFut, delFut]);
          expect(
            results[1],
            isFalse,
            reason: 'deletePatchFileIfMatches queued after savePatch(validBytes) must see mismatch and skip delete',
          );
        }
        expect(await patchStore.patchExistsOnDisk(path), isTrue);
        expect(await patchStore.readPatchBytes(path), equals(validBytes));
      }
    });

    test('R3 Important #2b: failed corrupt decode after disk replacement does NOT evict cached valid image or abort concurrent new load', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_load_tok_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final patchStore = PatchStore(tempDir.path);
      final corruptBytes = Uint8List.fromList([0xBA, 0xAD, 0xF0, 0x0D]);
      final validImg = img.Image(width: 4, height: 4, numChannels: 4);
      img.fill(validImg, color: img.ColorRgba8(40, 80, 120, 255));
      final validPng = Uint8List.fromList(img.encodePng(validImg));

      Future<ui.Image> makeUiImage() {
        final c = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          Uint8List(4),
          1,
          1,
          ui.PixelFormat.rgba8888,
          c.complete,
        );
        return c.future;
      }

      // Case A: Old corrupt decode fails AFTER disk is atomically replaced
      // (WITHOUT calling invalidate) and a concurrent new load ALREADY
      // completed and cached the valid image -> must NOT evict/dispose it.
      final pathA = await patchStore.savePatch(
        gid: '250',
        imageKey: 'tok-cached',
        bubbleId: 'b0',
        pngBytes: corruptBytes,
        detectionGeneration: 5,
      );
      final corruptGateA = Completer<void>();
      final cacheA = PatchImageLruCache(
        store: patchStore,
        decoder: (bytes) async {
          if (bytes.length == corruptBytes.length) {
            await corruptGateA.future;
            return null;
          }
          return makeUiImage();
        },
      );
      addTearDown(cacheA.dispose);

      final oldLoadA = cacheA.getOrLoad(1, pathA);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await patchStore.savePatch(
        gid: '250',
        imageKey: 'tok-cached',
        bubbleId: 'b0',
        pngBytes: validPng,
        detectionGeneration: 5,
      );
      // No invalidate() call! New load reads validPng and caches it.
      final freshA = await cacheA.getOrLoad(1, pathA);
      expect(freshA, isNotNull);
      expect(cacheA.length, equals(1));

      // Release old corrupt decode -> deletePatchFileIfMatches returns false
      // -> must NOT call invalidate() or evict freshA!
      corruptGateA.complete();
      expect(await oldLoadA, isNull);
      expect(cacheA.length, equals(1));
      final stillCached = await cacheA.getOrLoad(1, pathA);
      expect(identical(stillCached, freshA), isTrue);

      // Case B: Old corrupt decode fails while a concurrent valid load is
      // STILL IN FLIGHT -> old failure must NOT invalidate/abort the newer
      // in-flight load!
      final pathB = await patchStore.savePatch(
        gid: '250',
        imageKey: 'tok-inflight',
        bubbleId: 'b0',
        pngBytes: corruptBytes,
        detectionGeneration: 5,
      );
      final corruptGateB = Completer<void>();
      final validGateB = Completer<void>();
      final cacheB = PatchImageLruCache(
        store: patchStore,
        decoder: (bytes) async {
          if (bytes.length == corruptBytes.length) {
            await corruptGateB.future;
            return null;
          }
          await validGateB.future;
          return makeUiImage();
        },
      );
      addTearDown(cacheB.dispose);

      final oldLoadB = cacheB.getOrLoad(1, pathB);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await patchStore.savePatch(
        gid: '250',
        imageKey: 'tok-inflight',
        bubbleId: 'b0',
        pngBytes: validPng,
        detectionGeneration: 5,
      );
      final newLoadB = cacheB.getOrLoad(1, pathB);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // Old corrupt decode finishes first while newLoadB is still decoding.
      corruptGateB.complete();
      expect(await oldLoadB, isNull);

      // Now newLoadB completes and MUST succeed and populate cacheB!
      validGateB.complete();
      final freshB = await newLoadB;
      expect(
        freshB,
        isNotNull,
        reason: 'Old corrupt decode failure must not invalidate an active newer load',
      );
      expect(cacheB.length, equals(1));
    });

    test('R3 Important #2c: concurrent getOrLoad same-key decode never disposes active cached imageB and disposes superseded imageA', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_conc_load_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final patchStore = PatchStore(tempDir.path);
      final validImg = img.Image(width: 4, height: 4, numChannels: 4);
      img.fill(validImg, color: img.ColorRgba8(50, 90, 130, 255));
      final validPng = Uint8List.fromList(img.encodePng(validImg));

      Future<ui.Image> makeUiImage(int seed) {
        final c = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          Uint8List.fromList([seed, seed, seed, 255]),
          1,
          1,
          ui.PixelFormat.rgba8888,
          c.complete,
        );
        return c.future;
      }

      // Case 1: A starts first (slow decode), B starts second (fast decode)
      // and caches imageB before A finishes -> late A disposes imageA, keeps
      // imageB live in cache, and returns reused imageB!
      final path1 = await patchStore.savePatch(
        gid: '250',
        imageKey: 'conc-late-a',
        bubbleId: 'b0',
        pngBytes: validPng,
        detectionGeneration: 10,
      );
      final gateA1 = Completer<void>();
      final enteredA1 = Completer<void>();
      ui.Image? imageA1;
      ui.Image? imageB1;
      var decodeSeq1 = 0;
      final cache1 = PatchImageLruCache(
        store: patchStore,
        decoder: (_) async {
          final seq = ++decodeSeq1;
          if (seq == 1) {
            enteredA1.complete();
            await gateA1.future;
            imageA1 = await makeUiImage(10);
            return imageA1;
          }
          imageB1 = await makeUiImage(20);
          return imageB1;
        },
      );
      addTearDown(cache1.dispose);

      final loadA1 = cache1.getOrLoad(1, path1);
      await enteredA1.future;

      final returnedB1 = await cache1.getOrLoad(1, path1);
      expect(returnedB1, isNotNull);
      expect(identical(returnedB1, imageB1), isTrue);
      expect(cache1.length, equals(1));

      // Release slow decode A -> must dispose imageA1, keep imageB1 live, and
      // return reused imageB1.
      gateA1.complete();
      final returnedA1 = await loadA1;
      expect(identical(returnedA1, imageB1), isTrue);
      expect(cache1.length, equals(1));
      expect(
        await imageB1!.toByteData(),
        isNotNull,
        reason: 'Active cached imageB1 must remain live and usable',
      );
      expect(
        () => imageA1!.clone(),
        throwsA(anything),
        reason: 'Superseded duplicate imageA1 must be disposed without leak',
      );
      expect(identical(await cache1.getOrLoad(1, path1), imageB1), isTrue);

      // Case 2: A starts first, B starts second and is STILL decoding when A
      // finishes -> A disposes imageA2 and returns null, then B caches and
      // returns live imageB2!
      final path2 = await patchStore.savePatch(
        gid: '250',
        imageKey: 'conc-early-a',
        bubbleId: 'b0',
        pngBytes: validPng,
        detectionGeneration: 10,
      );
      final gateA2 = Completer<void>();
      final gateB2 = Completer<void>();
      final enteredA2 = Completer<void>();
      final enteredB2 = Completer<void>();
      ui.Image? imageA2;
      ui.Image? imageB2;
      var decodeSeq2 = 0;
      final cache2 = PatchImageLruCache(
        store: patchStore,
        decoder: (_) async {
          final seq = ++decodeSeq2;
          if (seq == 1) {
            enteredA2.complete();
            await gateA2.future;
            imageA2 = await makeUiImage(30);
            return imageA2;
          }
          enteredB2.complete();
          await gateB2.future;
          imageB2 = await makeUiImage(40);
          return imageB2;
        },
      );
      addTearDown(cache2.dispose);

      final loadA2 = cache2.getOrLoad(1, path2);
      await enteredA2.future;
      final loadB2 = cache2.getOrLoad(1, path2);
      await enteredB2.future;

      // A finishes while B is still decoding -> A disposes imageA2 and returns null.
      gateA2.complete();
      expect(await loadA2, isNull);
      expect(cache2.length, equals(0));
      expect(
        () => imageA2!.clone(),
        throwsA(anything),
        reason: 'Superseded imageA2 must be disposed when B is active',
      );

      // B finishes -> caches and returns live imageB2.
      gateB2.complete();
      final returnedB2 = await loadB2;
      expect(identical(returnedB2, imageB2), isTrue);
      expect(cache2.length, equals(1));
      expect(
        await imageB2!.toByteData(),
        isNotNull,
        reason: 'imageB2 must remain live and cached',
      );
    });
  });

  group('14. Phase 1 thermal & CPU optimizations', () {
    test('text_free pre-filter keeps 100% real dialogue boxes, prunes low-score noise/extreme geometry, and enforces caps', () {
      // Real detector-v4-s_int8 scores from mha_left & mha_right (1399x2008):
      const realSampleBoxes = <DetectedBox>[
        // mha_left real dialogues: 0.827, 0.702, 0.573, 0.559, 0.509
        DetectedBox(
          Rect.fromLTRB(0.10, 0.10, 0.22, 0.28),
          DetectedClass.textFree,
          0.827,
        ),
        DetectedBox(
          Rect.fromLTRB(0.30, 0.12, 0.42, 0.24),
          DetectedClass.textFree,
          0.702,
        ),
        // mha_right lowest real dialogue (`行くよ!`): 0.371 -> MUST be kept!
        DetectedBox(
          Rect.fromLTRB(0.55, 0.40, 0.63, 0.50),
          DetectedClass.textFree,
          0.371,
        ),
        // mha_left speckle (`...`) & SFX (`ソッ`): 0.356 & 0.325 -> pruned in dialogueOnly
        DetectedBox(
          Rect.fromLTRB(0.70, 0.60, 0.76, 0.66),
          DetectedClass.textFree,
          0.356,
        ),
        DetectedBox(
          Rect.fromLTRB(0.80, 0.70, 0.86, 0.78),
          DetectedClass.textFree,
          0.325,
        ),
        // Tiny speckle (area < 0.00030) -> pruned even with high score
        DetectedBox(
          Rect.fromLTRB(0.02, 0.02, 0.03, 0.03),
          DetectedClass.textFree,
          0.90,
        ),
        // Extreme pixel aspect (> 14:1 on 1400x2000 image: 14px x 400px = 1:28.5) -> pruned
        DetectedBox(
          Rect.fromLTRB(0.50, 0.10, 0.51, 0.30),
          DetectedClass.textFree,
          0.85,
        ),
      ];

      final dialogueKept = DetectorOgkalu.selectBubbles(
        realSampleBoxes,
        freeTextPolicy: FreeTextPolicy.dialogueOnly,
        imageWidth: 1399,
        imageHeight: 2008,
      );
      expect(dialogueKept, hasLength(3));
      expect(
        dialogueKept.map((b) => b.textBox.left).toSet(),
        equals({0.10, 0.30, 0.55}),
      );

      final allKept = DetectorOgkalu.selectBubbles(
        realSampleBoxes,
        freeTextPolicy: FreeTextPolicy.all,
        imageWidth: 1399,
        imageHeight: 2008,
      );
      // `all` keeps 0.356 and 0.325 as well, while still pruning tiny speckle & extreme sliver.
      expect(allKept, hasLength(5));

      // Top-N cap: generate 45 valid non-overlapping textFree boxes with scores 0.40..0.84.
      final manyBoxes = <DetectedBox>[];
      for (var i = 0; i < 45; i++) {
        final col = i % 9;
        final row = i ~/ 9;
        final left = 0.02 + col * 0.105;
        final top = 0.02 + row * 0.19;
        manyBoxes.add(
          DetectedBox(
            Rect.fromLTRB(left, top, left + 0.08, top + 0.14),
            DetectedClass.textFree,
            0.40 + i * 0.01,
          ),
        );
      }
      final cappedDialogue = DetectorOgkalu.selectBubbles(
        manyBoxes,
        freeTextPolicy: FreeTextPolicy.dialogueOnly,
        imageWidth: 1200,
        imageHeight: 1600,
      );
      expect(
        cappedDialogue,
        hasLength(DetectorOgkalu.freeTextDialogueMaxCount),
      );
      final cappedAll = DetectorOgkalu.selectBubbles(
        manyBoxes,
        freeTextPolicy: FreeTextPolicy.all,
        imageWidth: 1200,
        imageHeight: 1600,
      );
      expect(cappedAll, hasLength(DetectorOgkalu.freeTextAllMaxCount));
    });

    test('Visible-page-first v2->v3 upgrade skips prefetch on usable legacy cache, prefetches fresh pages, and upgrades on visible', () async {
      final tempDir = await Directory.systemTemp.createTemp('phase1_v2_upg');
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(250, 250, 250, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final detector = _CountingBoxDetector([
        DetectedBox(sample.textBox, DetectedClass.textBubble, 0.92),
        DetectedBox(sample.bubbleBox, DetectedClass.bubble, 0.90),
      ]);
      final ocr = _StepReportingOcr(stepsPerCrop: 7);
      final recordedMetrics = <PageTranslateMetrics>[];
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: detector,
        ocr: ocr,
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        onMetrics: recordedMetrics.add,
      );

      // Page 1: already up-to-date v3 cached.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:p1',
          gid: '251',
          ser: 1,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: detector.id,
          ocrId: ocr.id,
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '第一页',
            ),
          ],
          results: {
            'system:v1:-:zh-Hans': TranslationSourceResult(
              resultKey: 'system:v1:-:zh-Hans',
              sourceId: 'system',
              versions: [
                TranslationVersion(
                  texts: const {'b0': '第一页译文'},
                  createdAt: DateTime.utc(2026, 12, 5),
                  ocrRevisions: const {'b0': 0},
                ),
              ],
              current: 0,
            ),
          },
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );

      // Page 2: usable legacy v2 cache with a user manual edit pin.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:p2',
          gid: '251',
          ser: 2,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: detector.id,
          ocrId: ocr.id,
          sourceLang: 'ja',
          pipelineVersion: 2,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '第二页旧',
            ),
          ],
          results: {
            'system:v1:-:zh-Hans': TranslationSourceResult(
              resultKey: 'system:v1:-:zh-Hans',
              sourceId: 'system',
              versions: [
                TranslationVersion(
                  texts: const {'b0': '旧版译文'},
                  createdAt: DateTime.utc(2026, 12, 4),
                  ocrRevisions: const {'b0': 0},
                ),
              ],
              current: 0,
            ),
          },
          pins: const {'b0': BubblePin(bubbleId: 'b0', editedText: '用户精修台词')},
          updatedAt: DateTime.utc(2026, 12, 4),
        ),
      );

      // Page 3: fresh uncached page (should still be prefetched when page 2 is visible).
      final registry = ProviderRegistry(
        nativeBridge: _StubNativeTranslateBridge(),
        secretStore: InMemorySecretStore(),
        isWindowsOverride: false,
      );
      final settingsNotifier = ValueNotifier(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      );
      addTearDown(settingsNotifier.dispose);
      final modelNotifier = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelNotifier.dispose);
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '251',
          galleryLanguage: 'japanese',
          images: _MultiPageImageSource({
            1: ('eh:p1', pngBytes),
            2: ('eh:p2', pngBytes),
            3: ('eh:p3', pngBytes),
          }),
        ),
        settingsListenable: settingsNotifier,
        updateSettings: (fn) async {
          settingsNotifier.value = fn(settingsNotifier.value);
        },
        repository: repo,
        patchStore: patchStore,
        registry: registry,
        scheduler: scheduler,
        deviceCondition: _StubDeviceConditionProbe(),
        modelStateListenable: modelNotifier,
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      // Enable on page 1 -> page 2 is prefetched (prefetch=p1), MUST skip v2->v3 upgrade!
      await controller.setEnabled(true);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(
        detector.detectCount,
        equals(0),
        reason: 'Prefetch must NOT trigger v2->v3 detection upgrade on usable legacy cache',
      );
      expect((await repo.getLayer('eh:p2'))!.pipelineVersion, equals(2));

      // Now flip to page 2 (visible): page 2 upgrades v2->v3 preserving manual pin,
      // AND page 3 (fresh uncached) is prefetched normally.
      controller.onVisibleGroupChanged(const [2], jump: false);
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while ((controller.page(2).value.phase != PageTranslatePhase.ready ||
              (await repo.getLayer('eh:p3')) == null) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      final upgradedP2 = (await repo.getLayer('eh:p2'))!;
      expect(
        upgradedP2.pipelineVersion,
        equals(TranslationLayer.currentPipelineVersion),
      );
      expect(upgradedP2.pins['b0']?.editedText, equals('用户精修台词'));
      expect(controller.page(2).value.bubbles.first.text, equals('用户精修台词'));

      final prefetchedP3 = await repo.getLayer('eh:p3');
      expect(
        prefetchedP3,
        isNotNull,
        reason: 'Fresh uncached neighbor page must still prefetch normally',
      );
      expect(
        prefetchedP3!.pipelineVersion,
        equals(TranslationLayer.currentPipelineVersion),
      );

      // Metrics verify upgrade source version & prefetch flags.
      final p2DetectMetric = recordedMetrics.firstWhere(
        (m) => m.stage == 'detect_ocr' && m.ser == 2,
      );
      expect(p2DetectMetric.isPrefetch, isFalse);
      expect(p2DetectMetric.upgradedFromVersion, equals(2));
      expect(p2DetectMetric.ocrDecoderSteps, equals(7));

      final p3DetectMetric = recordedMetrics.firstWhere(
        (m) => m.stage == 'detect_ocr' && m.ser == 3,
      );
      expect(p3DetectMetric.isPrefetch, isTrue);
      expect(p3DetectMetric.upgradedFromVersion, isNull);
    });

    test('renderLayer avoids main-isolate double decode, sniffs AVIF/HEIC/JXL headers in O(1), falls back on abortOnDecodeFailure, and rechecked hit skips loadBytes', () async {
      // 1. O(1) native-only format magic-header detection.
      expect(
        TranslateScheduler.isLikelyNativeOnlyImageFormat(
          Uint8List.fromList([
            0x00,
            0x00,
            0x00,
            0x1C,
            0x66,
            0x74,
            0x79,
            0x70,
            0x61,
            0x76,
            0x69,
            0x66, // ftyp avif
          ]),
        ),
        isTrue,
      );
      expect(
        TranslateScheduler.isLikelyNativeOnlyImageFormat(
          Uint8List.fromList([
            0x00,
            0x00,
            0x00,
            0x18,
            0x66,
            0x74,
            0x79,
            0x70,
            0x68,
            0x65,
            0x69,
            0x63, // ftyp heic
          ]),
        ),
        isTrue,
      );
      expect(
        TranslateScheduler.isLikelyNativeOnlyImageFormat(
          Uint8List.fromList([0xFF, 0x0A, 0x00, 0x00]), // JXL bare codestream
        ),
        isTrue,
      );
      expect(
        TranslateScheduler.isLikelyNativeOnlyImageFormat(
          Uint8List.fromList([
            0x89,
            0x50,
            0x4E,
            0x47,
            0x0D,
            0x0A,
            0x1A,
            0x0A, // PNG
          ]),
        ),
        isFalse,
      );
      expect(
        TranslateScheduler.isLikelyNativeOnlyImageFormat(
          Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]), // JPEG
        ),
        isFalse,
      );

      // 2. Warm-cache miss with PNG forwards encodedImageBytes directly to LayoutIsolateRunner
      //    with decodedRgba == null and abortOnDecodeFailure == true (no main-isolate decode).
      final tempDir = await Directory.systemTemp.createTemp('phase1_decode');
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(248, 248, 248, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final inspectingRunner = _InspectingLayoutRunner();
      final metrics = <PageTranslateMetrics>[];
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector(const []),
        ocr: _StepReportingOcr(stepsPerCrop: 5),
        layoutRunner: inspectingRunner,
        onMetrics: metrics.add,
      );

      final layer = TranslationLayer(
        imageKey: 'eh:nodbl',
        gid: '251',
        ser: 1,
        imageWidth: 320,
        imageHeight: 420,
        detectorId: 'det',
        ocrId: 'ocr',
        sourceLang: 'ja',
        pipelineVersion: TranslationLayer.currentPipelineVersion,
        detectionGeneration: 1,
        freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
        bubbles: [
          TranslationBubble(
            id: 'b0',
            order: 0,
            kind: BubbleKind.dialogue,
            textBox: sample.textBox,
            bubbleBox: sample.bubbleBox,
            orientation: TextOrientation.vertical,
            sourceText: '测试',
          ),
        ],
        results: {
          'system:v1:-:zh-Hans': TranslationSourceResult(
            resultKey: 'system:v1:-:zh-Hans',
            sourceId: 'system',
            versions: [
              TranslationVersion(
                texts: const {'b0': '测试译文'},
                createdAt: DateTime.utc(2026, 12, 5),
                ocrRevisions: const {'b0': 0},
              ),
            ],
            current: 0,
          ),
        },
        updatedAt: DateTime.utc(2026, 12, 5),
      );
      await repo.saveLayer(layer);

      final res = await scheduler.renderLayer(
        layer: layer,
        resultKey: 'system:v1:-:zh-Hans',
        settings: const ImageTranslateSettings(),
        priority: TranslateScheduler.priorityVisible,
        tag: 'visible:1',
        loadBytesIfNeeded: () async => pngBytes,
      );
      expect(res.committed, isTrue);
      expect(res.renders, hasLength(1));
      expect(inspectingRunner.inputs, hasLength(1));
      expect(inspectingRunner.inputs.first.encodedImageBytes, isNotNull);
      expect(inspectingRunner.inputs.first.decodedRgba, isNull);
      expect(inspectingRunner.inputs.first.abortOnDecodeFailure, isTrue);
      expect(metrics.last.usedNativeDecodeFallback, isFalse);
      expect(metrics.last.patchWriteCount, equals(1));
      expect(metrics.last.toLogLine(), contains('[TranslatePerf]'));

      // 3. abortOnDecodeFailure returning empty triggers native fallback + second layout call.
      final fallbackRunner = _InspectingLayoutRunner(
        simulateDecodeFailureOnFirstCall: true,
      );
      final fallbackMetrics = <PageTranslateMetrics>[];
      final fallbackScheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector(const []),
        ocr: _StepReportingOcr(stepsPerCrop: 5),
        layoutRunner: fallbackRunner,
        onMetrics: fallbackMetrics.add,
      );
      final fallbackRes = await fallbackScheduler.renderLayer(
        layer: layer,
        resultKey: 'system:v1:-:zh-Hans',
        settings: const ImageTranslateSettings(),
        priority: TranslateScheduler.priorityVisible,
        tag: 'visible:1',
        loadBytesIfNeeded: () async => pngBytes,
      );
      expect(fallbackRes.committed, isTrue);
      expect(fallbackRunner.inputs, hasLength(2));
      expect(fallbackRunner.inputs[0].abortOnDecodeFailure, isTrue);
      expect(fallbackRunner.inputs[1].abortOnDecodeFailure, isFalse);
      expect(fallbackRunner.inputs[1].encodedImageBytes, isNull);
      expect(fallbackRunner.inputs[1].decodedRgba, isNotNull);
      expect(fallbackMetrics.last.usedNativeDecodeFallback, isTrue);

      // 4. ensureDetectedLayer rechecked cache hit inside model lane skips loadBytes().
      final blocker = Completer<void>();
      final lanes = TranslateLanePool();
      final blockingHandle = lanes.model.enqueue<void>(
        priority: 0,
        tag: 'block',
        action: () => blocker.future,
      );
      var loadBytesCalls = 0;
      final recheckScheduler = TranslateScheduler(
        lanes: lanes,
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector(const []),
        ocr: _StepReportingOcr(stepsPerCrop: 5),
      );
      final pending = recheckScheduler.ensureDetectedLayer(
        gid: '251',
        imageRef: TranslateImageRef(
          ser: 9,
          imageKey: 'eh:recheck-hit',
          loadBytes: () async {
            loadBytesCalls++;
            return pngBytes;
          },
        ),
        sourceLang: 'ja',
        priority: 10,
        tag: 'prefetch:9',
      );
      // Simulate another worker committing the up-to-date v3 layer while queued.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await repo.saveLayer(layer.copyWith(imageKey: 'eh:recheck-hit', ser: 9));
      blocker.complete();
      await blockingHandle.future;
      final recheckOut = await pending;
      expect(recheckOut.layer.imageKey, equals('eh:recheck-hit'));
      expect(
        loadBytesCalls,
        equals(0),
        reason: 'rechecked cache hit must skip imageRef.loadBytes()',
      );
    });

    test('ImageTranslateService.prewarmGallery skips prewarm when thermal is serious', () async {
      final tempDir = await Directory.systemTemp.createTemp('phase1_thermal');
      addTearDown(() => tempDir.delete(recursive: true));

      final detector = _CountingBoxDetector(const []);
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final secrets = InMemorySecretStore();
      final settingsStore = InMemorySettingsStore(
        const ImageTranslateSettings(),
      );
      final seriousProbe = _FixedDeviceConditionProbe(
        const DeviceCondition(DeviceThermal.serious, false, true, false),
      );
      final service = ImageTranslateService(
        settingsStore: settingsStore,
        secretStore: secrets,
        repository: repo,
        patchStore: patchStore,
        modelAssets: ModelAssetsManager(
          modelsDir: '${tempDir.path}/models',
          specs: const [],
        ),
        nativeBridge: _StubNativeTranslateBridge(),
        deviceCondition: seriousProbe,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeTranslateBridge(),
          secretStore: secrets,
          isWindowsOverride: false,
        ),
        scheduler: TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: detector,
          ocr: _StepReportingOcr(stepsPerCrop: 3),
        ),
        initialSettings: const ImageTranslateSettings(),
        requireModelsReadyOnDevice: false,
      );
      addTearDown(service.dispose);

      var loadedBytes = false;
      await service.prewarmGallery(
        GalleryPrewarmRequest(
          gid: '999',
          galleryLanguage: 'japanese',
          firstImage: TranslateImageRef(
            ser: 1,
            imageKey: 'eh:prewarm-serious',
            loadBytes: () async {
              loadedBytes = true;
              return Uint8List(0);
            },
          ),
        ),
      );
      expect(loadedBytes, isFalse);
      expect(detector.detectCount, equals(0));
    });

    test('detector_ogkalu text_free geometry guards match exact constants (minSide=0.008, area=[0.00030, 0.28])', () {
      expect(DetectorOgkalu.freeTextMinSide, equals(0.008));
      expect(DetectorOgkalu.freeTextMinArea, equals(0.00030));
      expect(DetectorOgkalu.freeTextMaxArea, equals(0.28));

      const boxes = <DetectedBox>[
        // Giant background overlay: 0.80 x 0.50 = 0.40 (> 0.28) -> pruned in BOTH dialogueOnly and all
        DetectedBox(
          Rect.fromLTRB(0.10, 0.10, 0.90, 0.60),
          DetectedClass.textFree,
          0.95,
        ),
        // Large valid box just under maxArea: 0.60 x 0.45 = 0.27 (<= 0.28) -> kept
        DetectedBox(
          Rect.fromLTRB(0.05, 0.05, 0.65, 0.50),
          DetectedClass.textFree,
          0.90,
        ),
        // Side just under minSide (0.0079 < 0.008), even with area > 0.00030 -> pruned
        DetectedBox(
          Rect.fromLTRB(0.70, 0.10, 0.7079, 0.16),
          DetectedClass.textFree,
          0.92,
        ),
        // Side just above minSide (0.0082 >= 0.008) and area 0.000328 >= 0.00030 -> kept
        DetectedBox(
          Rect.fromLTRB(0.75, 0.10, 0.7582, 0.14),
          DetectedClass.textFree,
          0.91,
        ),
        // Area just under minArea (0.015 x 0.019 = 0.000285 < 0.00030) -> pruned
        DetectedBox(
          Rect.fromLTRB(0.85, 0.10, 0.865, 0.119),
          DetectedClass.textFree,
          0.93,
        ),
      ];

      for (final policy in const [
        FreeTextPolicy.dialogueOnly,
        FreeTextPolicy.all,
      ]) {
        final kept = DetectorOgkalu.selectBubbles(
          boxes,
          freeTextPolicy: policy,
          imageWidth: 1000,
          imageHeight: 1000,
        );
        expect(kept, hasLength(2), reason: 'policy=$policy');
        expect(
          kept.map((b) => b.textBox.left).toSet(),
          equals({0.05, 0.75}),
          reason: 'policy=$policy',
        );
      }
    });

    test('Visible page request supersedes suspended prefetch on legacy v2 cache, upgrades to v3, publishes UI, and protects _inFlightPages from stale prefetch cleanup', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'phase1_prefetch_race',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(250, 250, 250, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      // Gate 1: suspends the first resolve(2) (issued by prefetch on page 1).
      final prefetchResolveEntered = Completer<void>();
      final prefetchResolveRelease = Completer<void>();
      // Gate 2: suspends visible detection of page 2 while stale prefetch exits.
      final visibleDetectEntered = Completer<void>();
      final visibleDetectRelease = Completer<void>();

      final detector = _GatedCountingBoxDetector(
        [
          DetectedBox(sample.textBox, DetectedClass.textBubble, 0.92),
          DetectedBox(sample.bubbleBox, DetectedClass.bubble, 0.90),
        ],
        onDetectEnter: () {
          if (!visibleDetectEntered.isCompleted) {
            visibleDetectEntered.complete();
          }
        },
        gate: visibleDetectRelease.future,
      );
      final ocr = _StepReportingOcr(stepsPerCrop: 6);
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: detector,
        ocr: ocr,
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      // Page 1: up-to-date v3 cached.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:race-p1',
          gid: '252',
          ser: 1,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: detector.id,
          ocrId: ocr.id,
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '第一页',
            ),
          ],
          results: {
            'system:v1:-:zh-Hans': TranslationSourceResult(
              resultKey: 'system:v1:-:zh-Hans',
              sourceId: 'system',
              versions: [
                TranslationVersion(
                  texts: const {'b0': '第一页译文'},
                  createdAt: DateTime.utc(2026, 12, 5),
                  ocrRevisions: const {'b0': 0},
                ),
              ],
              current: 0,
            ),
          },
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );

      // Page 2: usable legacy v2 cache with a user manual edit pin.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:race-p2',
          gid: '252',
          ser: 2,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: detector.id,
          ocrId: ocr.id,
          sourceLang: 'ja',
          pipelineVersion: 2,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '第二页旧',
            ),
          ],
          results: {
            'system:v1:-:zh-Hans': TranslationSourceResult(
              resultKey: 'system:v1:-:zh-Hans',
              sourceId: 'system',
              versions: [
                TranslationVersion(
                  texts: const {'b0': '旧版译文'},
                  createdAt: DateTime.utc(2026, 12, 4),
                  ocrRevisions: const {'b0': 0},
                ),
              ],
              current: 0,
            ),
          },
          pins: const {'b0': BubblePin(bubbleId: 'b0', editedText: '保留用户精修')},
          updatedAt: DateTime.utc(2026, 12, 4),
        ),
      );

      var p2ResolveCount = 0;
      final images = _CustomResolveImageSource(
        fileCount: 2,
        onResolve: (ser) async {
          if (ser == 1) {
            return TranslateImageRef(
              ser: 1,
              imageKey: 'eh:race-p1',
              loadBytes: () async => pngBytes,
            );
          }
          p2ResolveCount++;
          if (p2ResolveCount == 1) {
            // Suspend prefetch resolve(2) before it reads repository.getLayer.
            prefetchResolveEntered.complete();
            await prefetchResolveRelease.future;
          }
          return TranslateImageRef(
            ser: 2,
            imageKey: 'eh:race-p2',
            loadBytes: () async => pngBytes,
          );
        },
      );

      final settingsNotifier = ValueNotifier(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      );
      addTearDown(settingsNotifier.dispose);
      final modelNotifier = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelNotifier.dispose);
      final registry = ProviderRegistry(
        nativeBridge: _StubNativeTranslateBridge(),
        secretStore: InMemorySecretStore(),
        isWindowsOverride: false,
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '252',
          galleryLanguage: 'japanese',
          images: images,
        ),
        settingsListenable: settingsNotifier,
        updateSettings: (fn) async {
          settingsNotifier.value = fn(settingsNotifier.value);
        },
        repository: repo,
        patchStore: patchStore,
        registry: registry,
        scheduler: scheduler,
        deviceCondition: _StubDeviceConditionProbe(),
        modelStateListenable: modelNotifier,
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      // Enable on page 1 -> prefetch for page 2 starts and suspends in resolve(2).
      await controller.setEnabled(true);
      await prefetchResolveEntered.future;

      // User turns to page 2 while prefetch is still suspended in resolve(2).
      controller.onVisibleGroupChanged(const [2], jump: false);
      await visibleDetectEntered.future;

      // Release suspended prefetch -> it early-returns on legacy v2 cache and
      // executes its `finally` block while the visible job is still in-flight.
      prefetchResolveRelease.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Re-trigger visible notification for page 2 while visible job is still
      // running: if stale prefetch's `finally` had mistakenly removed the
      // `_inFlightPages` entry, this would spawn a duplicate resolve/detect!
      final resolvesBeforeDup = p2ResolveCount;
      controller.onVisibleGroupChanged(const [2], jump: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(
        p2ResolveCount,
        equals(resolvesBeforeDup),
        reason: 'Stale prefetch finally must NOT evict active visible _inFlightPages entry',
      );

      // Let the visible job finish upgrading v2 -> v3 and publishing UI.
      visibleDetectRelease.complete();
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(2).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect(detector.detectCount, equals(1));
      expect(controller.page(2).value.phase, equals(PageTranslatePhase.ready));
      expect(controller.page(2).value.bubbles.first.text, equals('保留用户精修'));
      final upgraded = (await repo.getLayer('eh:race-p2'))!;
      expect(
        upgraded.pipelineVersion,
        equals(TranslationLayer.currentPipelineVersion),
      );
      expect(upgraded.pins['b0']?.editedText, equals('保留用户精修'));
    });

    test('TranslateScheduler isolates exceptions thrown by onMetrics in both ensureDetectedLayer and renderLayer', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'phase1_metrics_err',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(248, 248, 248, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      var callbackInvocations = 0;

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector([
          DetectedBox(sample.textBox, DetectedClass.textBubble, 0.92),
          DetectedBox(sample.bubbleBox, DetectedClass.bubble, 0.90),
        ]),
        ocr: _StepReportingOcr(stepsPerCrop: 4),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        onMetrics: (_) {
          callbackInvocations++;
          throw StateError('intentional telemetry failure');
        },
      );

      final detected = await scheduler.ensureDetectedLayer(
        gid: '252',
        imageRef: TranslateImageRef(
          ser: 1,
          imageKey: 'eh:metrics-err',
          loadBytes: () async => pngBytes,
        ),
        sourceLang: 'ja',
        priority: TranslateScheduler.priorityVisible,
        tag: 'visible:1',
      );
      expect(detected.layer.bubbles, hasLength(1));
      expect(callbackInvocations, equals(1));

      final layerWithTranslation = detected.layer.copyWith(
        results: {
          'system:v1:-:zh-Hans': TranslationSourceResult(
            resultKey: 'system:v1:-:zh-Hans',
            sourceId: 'system',
            versions: [
              TranslationVersion(
                texts: const {'b0': '安全译文'},
                createdAt: DateTime.utc(2026, 12, 5),
                ocrRevisions: const {'b0': 0},
              ),
            ],
            current: 0,
          ),
        },
      );
      await repo.saveLayer(
        layerWithTranslation,
        expectedDetectionGeneration: detected.layer.detectionGeneration,
      );

      final rendered = await scheduler.renderLayer(
        layer: layerWithTranslation,
        resultKey: 'system:v1:-:zh-Hans',
        settings: const ImageTranslateSettings(),
        priority: TranslateScheduler.priorityVisible,
        tag: 'visible:1',
        imageBytes: detected.imageBytes,
        decodedRgba: detected.decodedRgba,
      );
      expect(rendered.committed, isTrue);
      expect(rendered.renders, hasLength(1));
      expect(rendered.renders.first.text, equals('安全译文'));
      expect(callbackInvocations, equals(2));
    });

    test('Preempted prefetch suspended in resolve() exits cleanly without invoking provider after visible job completes', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'phase1_preempt_resolve',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(248, 248, 248, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      // Page 1: v3 cached with translation.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:pr-p1',
          gid: '253',
          ser: 1,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '第一页原文',
            ),
          ],
          results: {
            'system:v1:-:zh-Hans': TranslationSourceResult(
              resultKey: 'system:v1:-:zh-Hans',
              sourceId: 'system',
              versions: [
                TranslationVersion(
                  texts: const {'b0': '第一页译文'},
                  createdAt: DateTime.utc(2026, 12, 5),
                  ocrRevisions: const {'b0': 0},
                ),
              ],
              current: 0,
            ),
          },
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );

      // Page 2: already has v3 detection cache, but MISSING target translation.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:pr-p2',
          gid: '253',
          ser: 2,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '第二页原文',
            ),
          ],
          results: const {},
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );

      final prefetchResolveEntered = Completer<void>();
      final prefetchResolveRelease = Completer<void>();
      var p2ResolveCalls = 0;
      var providerCalls = 0;

      final bridge = _CallbackNativeTranslateBridge((texts) async {
        providerCalls++;
        return [for (final t in texts) '可见译:$t'];
      });
      final registry = ProviderRegistry(
        nativeBridge: bridge,
        secretStore: InMemorySecretStore(),
        isWindowsOverride: false,
      );
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector(const []),
        ocr: _StepReportingOcr(stepsPerCrop: 3),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settingsNotifier = ValueNotifier(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      );
      addTearDown(settingsNotifier.dispose);
      final modelNotifier = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelNotifier.dispose);

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '253',
          galleryLanguage: 'japanese',
          images: _CustomResolveImageSource(
            fileCount: 2,
            onResolve: (ser) async {
              if (ser == 1) {
                return TranslateImageRef(
                  ser: 1,
                  imageKey: 'eh:pr-p1',
                  loadBytes: () async => pngBytes,
                );
              }
              p2ResolveCalls++;
              if (p2ResolveCalls == 1) {
                prefetchResolveEntered.complete();
                await prefetchResolveRelease.future;
              }
              return TranslateImageRef(
                ser: 2,
                imageKey: 'eh:pr-p2',
                loadBytes: () async => pngBytes,
              );
            },
          ),
        ),
        settingsListenable: settingsNotifier,
        updateSettings: (fn) async {
          settingsNotifier.value = fn(settingsNotifier.value);
        },
        repository: repo,
        patchStore: patchStore,
        registry: registry,
        scheduler: scheduler,
        deviceCondition: _StubDeviceConditionProbe(),
        modelStateListenable: modelNotifier,
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      // Enable on page 1 -> prefetch for page 2 starts and hangs in resolve(2).
      await controller.setEnabled(true);
      await prefetchResolveEntered.future;

      // Flip to page 2 -> visible job preempts prefetch and finishes translating.
      controller.onVisibleGroupChanged(const [2], jump: false);
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(2).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.page(2).value.phase, equals(PageTranslatePhase.ready));
      expect(providerCalls, equals(1));

      // Release old suspended prefetch resolve(2): its cancel token is already
      // cancelled, so it must exit immediately without calling provider again.
      prefetchResolveRelease.complete();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(
        providerCalls,
        equals(1),
        reason: 'Preempted prefetch must NOT invoke provider after resume',
      );
      expect(controller.page(2).value.bubbles.first.text, equals('可见译:第二页原文'));
    });

    test('Preempted prefetch already inside provider.translate is cancelled before upsertSourceVersion so late V_old never overwrites V_new', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'phase1_preempt_provider',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(248, 248, 248, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      // Page 1: v3 cached with translation.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:pp-p1',
          gid: '254',
          ser: 1,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '第一页原文',
            ),
          ],
          results: {
            'system:v1:-:zh-Hans': TranslationSourceResult(
              resultKey: 'system:v1:-:zh-Hans',
              sourceId: 'system',
              versions: [
                TranslationVersion(
                  texts: const {'b0': '第一页译文'},
                  createdAt: DateTime.utc(2026, 12, 5),
                  ocrRevisions: const {'b0': 0},
                ),
              ],
              current: 0,
            ),
          },
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );

      // Page 2: v3 detection cache without translation.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:pp-p2',
          gid: '254',
          ser: 2,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '第二页原文',
            ),
          ],
          results: const {},
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );

      final oldProviderEntered = Completer<void>();
      final oldProviderRelease = Completer<void>();
      var callSeq = 0;

      final bridge = _CallbackNativeTranslateBridge((texts) async {
        final seq = ++callSeq;
        if (seq == 1) {
          // Prefetch translation request enters provider and hangs.
          oldProviderEntered.complete();
          await oldProviderRelease.future;
          return [for (final t in texts) 'V_old:$t'];
        }
        // Preempting visible request completes first with V_new.
        return [for (final t in texts) 'V_new:$t'];
      });
      final registry = ProviderRegistry(
        nativeBridge: bridge,
        secretStore: InMemorySecretStore(),
        isWindowsOverride: false,
      );
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector(const []),
        ocr: _StepReportingOcr(stepsPerCrop: 3),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settingsNotifier = ValueNotifier(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      );
      addTearDown(settingsNotifier.dispose);
      final modelNotifier = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelNotifier.dispose);

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '254',
          galleryLanguage: 'japanese',
          images: _MultiPageImageSource({
            1: ('eh:pp-p1', pngBytes),
            2: ('eh:pp-p2', pngBytes),
          }),
        ),
        settingsListenable: settingsNotifier,
        updateSettings: (fn) async {
          settingsNotifier.value = fn(settingsNotifier.value);
        },
        repository: repo,
        patchStore: patchStore,
        registry: registry,
        scheduler: scheduler,
        deviceCondition: _StubDeviceConditionProbe(),
        modelStateListenable: modelNotifier,
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      // Enable on page 1 -> page 2 prefetch enters provider.translate and hangs.
      await controller.setEnabled(true);
      await oldProviderEntered.future;

      // Flip to page 2 -> visible job cancels old prefetch token, starts new
      // translation, commits V_new, and renders UI.
      controller.onVisibleGroupChanged(const [2], jump: false);
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(2).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.page(2).value.phase, equals(PageTranslatePhase.ready));
      expect(
        controller.page(2).value.bubbles.first.text,
        equals('V_new:第二页原文'),
      );

      // Now let the older preempted prefetch return V_old late:
      // cancel check before upsertSourceVersion must block persistence so
      // cached `current` stays V_new (and never reverts to V_old)!
      oldProviderRelease.complete();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      final cached = (await repo.getLayer('eh:pp-p2'))!;
      final sysResult = cached.results['system:v1:-:zh-Hans']!;
      expect(sysResult.versions, hasLength(1));
      expect(sysResult.currentVersion.texts['b0'], equals('V_new:第二页原文'));
      expect(
        controller.page(2).value.bubbles.first.text,
        equals('V_new:第二页原文'),
      );
      expect(controller.page(2).value.failure, isNull);
    });

    test('A -> B -> A rapid switch cancels earlier-generation A1 so late successful V_A1 never overwrites V_A2 in cache or UI', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'phase1_aba_late_ok',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(248, 248, 248, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      // Pre-seed v3 detection cache without translations so source A & B enter
      // provider translation directly on page 1.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:aba-ok-p1',
          gid: '255',
          ser: 1,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '测试台词',
            ),
          ],
          results: const {},
          updatedAt: DateTime.utc(2026, 12, 5),
        ),
      );

      final a1Entered = Completer<void>();
      final a1Release = Completer<void>();
      final bEntered = Completer<void>();
      final bRelease = Completer<void>();
      var aSeq = 0;

      final bridge = _CallbackNativeTranslateBridge((texts) async {
        final seq = ++aSeq;
        if (seq == 1) {
          a1Entered.complete();
          await a1Release.future;
          // Late SUCCESS return (not an error) from stale A1.
          return [for (final t in texts) 'V_A1:$t'];
        }
        return [for (final t in texts) 'V_A2:$t'];
      });
      final googleProvider = GoogleProvider(
        translateFn: (text, {required from, required to}) async {
          if (!bEntered.isCompleted) {
            bEntered.complete();
          }
          await bRelease.future;
          return 'V_B:$text';
        },
      );
      final registry = ProviderRegistry(
        nativeBridge: bridge,
        secretStore: InMemorySecretStore(),
        googleProvider: googleProvider,
        isWindowsOverride: false,
      );
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector(const []),
        ocr: _StepReportingOcr(stepsPerCrop: 3),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settingsNotifier = ValueNotifier(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      );
      addTearDown(settingsNotifier.dispose);
      final modelNotifier = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelNotifier.dispose);

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '255',
          galleryLanguage: 'japanese',
          images: _SinglePageImageSource('eh:aba-ok-p1', pngBytes),
        ),
        settingsListenable: settingsNotifier,
        updateSettings: (fn) async {
          settingsNotifier.value = fn(settingsNotifier.value);
        },
        repository: repo,
        patchStore: patchStore,
        registry: registry,
        scheduler: scheduler,
        deviceCondition: _StubDeviceConditionProbe(),
        modelStateListenable: modelNotifier,
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      // 1. Start A1 on 'system' -> blocks in provider.translate.
      await controller.setEnabled(true);
      await a1Entered.future;

      // 2. Switch A -> B ('google') -> B blocks in provider.translate.
      await controller.switchSource('google');
      await bEntered.future;

      // 3. Switch B -> A ('system') -> cancels stale A1, runs A2, writes V_A2.
      await controller.switchSource('system');
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(1).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.page(1).value.phase, equals(PageTranslatePhase.ready));
      expect(controller.page(1).value.bubbles.first.text, equals('V_A2:测试台词'));

      // 4. Release stale A1 (returning V_A1 cleanly) and B (returning V_B).
      a1Release.complete();
      bRelease.complete();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      // A1 must be blocked from persisting so cached `current` & UI stay V_A2,
      // while distinct-source B is still silently cached under google's key.
      final cached = (await repo.getLayer('eh:aba-ok-p1'))!;
      final sysResult = cached.results['system:v1:-:zh-Hans']!;
      expect(sysResult.versions, hasLength(1));
      expect(sysResult.currentVersion.texts['b0'], equals('V_A2:测试台词'));
      expect(
        cached.results['google:v1:-:zh-Hans']?.currentVersion.texts['b0'],
        equals('V_B:测试台词'),
      );
      expect(controller.page(1).value.bubbles.first.text, equals('V_A2:测试台词'));
      expect(controller.page(1).value.failure, isNull);
    });
  });

  group('15. Status phase transitions & configurable request timeout', () {
    test('Emits translating before slow non-streaming provider, rendering before renderLayer, handles cached-detection source switch, and never flashes on 0-bubble pages', () async {
      final tempDir = await Directory.systemTemp.createTemp('phase15_phases');
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(248, 248, 248, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      // 1. Fresh page with 1 bubble: provider suspends BEFORE emitting any chunk,
      //    and layout runner suspends BEFORE completing renderLayer.
      final providerEntered = Completer<void>();
      final providerRelease = Completer<void>();
      final layoutEntered = Completer<void>();
      final layoutRelease = Completer<void>();

      final bridge = _CallbackNativeTranslateBridge((texts) async {
        if (!providerEntered.isCompleted) {
          providerEntered.complete();
        }
        await providerRelease.future;
        return [for (final t in texts) '慢速译:$t'];
      });
      final googleEntered = Completer<void>();
      final googleRelease = Completer<void>();
      final googleProvider = GoogleProvider(
        translateFn: (text, {required from, required to}) async {
          if (!googleEntered.isCompleted) {
            googleEntered.complete();
          }
          await googleRelease.future;
          return '谷歌译:$text';
        },
      );
      final gatedLayout = _GatedLayoutRunner(
        onEnter: () {
          if (!layoutEntered.isCompleted) {
            layoutEntered.complete();
          }
        },
        gate: () => layoutRelease.future,
      );
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector([
          DetectedBox(sample.textBox, DetectedClass.textBubble, 0.92),
          DetectedBox(sample.bubbleBox, DetectedClass.bubble, 0.90),
        ]),
        ocr: _StepReportingOcr(stepsPerCrop: 4),
        layoutRunner: gatedLayout,
      );
      final settingsNotifier = ValueNotifier(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      );
      addTearDown(settingsNotifier.dispose);
      final modelNotifier = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelNotifier.dispose);
      final registry = ProviderRegistry(
        nativeBridge: bridge,
        secretStore: InMemorySecretStore(),
        googleProvider: googleProvider,
        isWindowsOverride: false,
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '25301',
          galleryLanguage: 'japanese',
          images: _SinglePageImageSource('eh:phase-p1', pngBytes),
        ),
        settingsListenable: settingsNotifier,
        updateSettings: (fn) async {
          settingsNotifier.value = fn(settingsNotifier.value);
        },
        repository: repo,
        patchStore: patchStore,
        registry: registry,
        scheduler: scheduler,
        deviceCondition: _StubDeviceConditionProbe(),
        modelStateListenable: modelNotifier,
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      await controller.setEnabled(true);
      await providerEntered.future;

      // While slow provider has NOT emitted any chunk yet, UI MUST already be
      // in `translating` (never stuck on `recognizing`).
      expect(
        controller.page(1).value.phase,
        equals(PageTranslatePhase.translating),
      );
      expect(controller.page(1).value.progress, greaterThanOrEqualTo(0.60));

      // Release provider -> enters renderLayer -> MUST be in `rendering`.
      providerRelease.complete();
      await layoutEntered.future;
      expect(
        controller.page(1).value.phase,
        equals(PageTranslatePhase.rendering),
      );
      expect(controller.page(1).value.progress, greaterThanOrEqualTo(0.90));

      // Finish rendering -> `ready`.
      layoutRelease.complete();
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(1).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.page(1).value.phase, equals(PageTranslatePhase.ready));

      // 2. Cached detection hit + switching to a new source ('google'):
      //    must enter `translating` immediately (never stuck on `detecting`).
      await controller.switchSource('google');
      await googleEntered.future;
      expect(
        controller.page(1).value.phase,
        equals(PageTranslatePhase.translating),
      );
      googleRelease.complete();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      // 3. Zero-bubble page: must NEVER flash `translating` or `rendering`.
      final zeroScheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector(const []),
        ocr: _StepReportingOcr(stepsPerCrop: 0),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      final zeroController = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '25302',
          galleryLanguage: 'japanese',
          images: _SinglePageImageSource('eh:phase-zero', pngBytes),
        ),
        settingsListenable: settingsNotifier,
        updateSettings: (fn) async {
          settingsNotifier.value = fn(settingsNotifier.value);
        },
        repository: repo,
        patchStore: patchStore,
        registry: registry,
        scheduler: zeroScheduler,
        deviceCondition: _StubDeviceConditionProbe(),
        modelStateListenable: modelNotifier,
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(zeroController.dispose);

      final seenPhases = <PageTranslatePhase>[];
      void recordPhase() => seenPhases.add(zeroController.page(1).value.phase);
      zeroController.page(1).addListener(recordPhase);
      addTearDown(() => zeroController.page(1).removeListener(recordPhase));

      await zeroController.setEnabled(true);
      final zeroDeadline = DateTime.now().add(const Duration(seconds: 3));
      while (zeroController.page(1).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(zeroDeadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(
        zeroController.page(1).value.phase,
        equals(PageTranslatePhase.ready),
      );
      expect(seenPhases, isNot(contains(PageTranslatePhase.translating)));
      expect(seenPhases, isNot(contains(PageTranslatePhase.rendering)));
    });

    test('ImageTranslateSettings JSON backward compatibility, validation, copyWith, and equality', () {
      // Legacy JSON missing requestTimeoutSeconds & fallbackOnTimeout.
      final legacy = ImageTranslateSettings.fromJson(const <String, Object?>{
        'schemaVersion': 1,
        'targetLang': 'zh-Hans',
        'onSourceError': 'autoNextFree',
      });
      expect(legacy.requestTimeoutSeconds, equals(60));
      expect(legacy.fallbackOnTimeout, isFalse);
      expect(legacy.onSourceError, equals(SourceErrorPolicy.autoNextFree));

      // Invalid negative -> default 60; oversized -> clamped 3600; 0 -> unlimited.
      expect(
        ImageTranslateSettings.fromJson(const <String, Object?>{
          'requestTimeoutSeconds': -15,
        }).requestTimeoutSeconds,
        equals(60),
      );
      expect(
        ImageTranslateSettings.fromJson(const <String, Object?>{
          'requestTimeoutSeconds': 99999,
        }).requestTimeoutSeconds,
        equals(3600),
      );
      expect(
        ImageTranslateSettings.fromJson(const <String, Object?>{
          'requestTimeoutSeconds': 0,
          'fallbackOnTimeout': true,
        }).requestTimeoutSeconds,
        equals(0),
      );

      // Round-trip toJson/fromJson + equality & hashCode.
      final custom = const ImageTranslateSettings().copyWith(
        requestTimeoutSeconds: 180,
        fallbackOnTimeout: true,
      );
      final roundTripped = ImageTranslateSettings.fromJson(custom.toJson());
      expect(roundTripped, equals(custom));
      expect(roundTripped.hashCode, equals(custom.hashCode));
      expect(
        roundTripped,
        isNot(equals(custom.copyWith(fallbackOnTimeout: false))),
      );
      expect(
        roundTripped,
        isNot(equals(custom.copyWith(requestTimeoutSeconds: 0))),
      );
    });

    test('OpenAiCompatibleProvider, DeepLProvider, and GoogleProvider apply per-request dio timeouts (including 0 -> Duration.zero) and map timeout exceptions to RequestTimedOut', () async {
      final recordedOptions = <dio.RequestOptions>[];
      dio.DioExceptionType? forceErrorType;

      dio.Dio makeMockDio({
        required String Function(dio.RequestOptions) bodyFor,
      }) {
        final client = dio.Dio(
          dio.BaseOptions(
            connectTimeout: const Duration(seconds: 30),
            receiveTimeout: const Duration(seconds: 45),
            sendTimeout: const Duration(seconds: 45),
          ),
        );
        client.httpClientAdapter = _RecordingAdapter((options) async {
          recordedOptions.add(options);
          final errType = forceErrorType;
          if (errType != null) {
            throw dio.DioException(
              requestOptions: options,
              type: errType,
              message: 'simulated ${errType.name}',
            );
          }
          return dio.ResponseBody.fromString(
            bodyFor(options),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });
        return client;
      }

      // 1. OpenAiCompatibleProvider
      final openAi = OpenAiCompatibleProvider(
        config: TranslateSourceConfig(
          id: 'custom:oa',
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'OpenCode',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.parse('https://example.com/v1'),
          model: 'deepseek-4.1f',
        ),
        secretStore: InMemorySecretStore(),
        ephemeralApiKey: 'sk-test',
        httpClient: makeMockDio(
          bodyFor: (_) => jsonEncode({
            'choices': [
              {
                'message': {'content': '{"b0":"译文"}'},
              },
            ],
          }),
        ),
      );

      await openAi
          .translatePage(
            const TranslatePageRequest(
              gid: '1',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [SourceSegment('b0', '原文', BubbleKind.dialogue)],
              requestTimeoutSeconds: 180,
            ),
          )
          .toList();
      expect(
        recordedOptions.last.receiveTimeout,
        equals(const Duration(seconds: 180)),
      );
      expect(
        recordedOptions.last.sendTimeout,
        equals(const Duration(seconds: 180)),
      );

      // 0 -> Duration.zero (overrides BaseOptions 45s -> unlimited in dio 5.9.0)
      await openAi
          .translatePage(
            const TranslatePageRequest(
              gid: '1',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [SourceSegment('b0', '原文', BubbleKind.dialogue)],
              requestTimeoutSeconds: 0,
            ),
          )
          .toList();
      expect(recordedOptions.last.receiveTimeout, equals(Duration.zero));
      expect(recordedOptions.last.sendTimeout, equals(Duration.zero));

      // receiveTimeout -> RequestTimedOut(timeoutSeconds: 120)
      forceErrorType = dio.DioExceptionType.receiveTimeout;
      await expectLater(
        openAi
            .translatePage(
              const TranslatePageRequest(
                gid: '1',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', '原文', BubbleKind.dialogue)],
                requestTimeoutSeconds: 120,
              ),
            )
            .toList(),
        throwsA(
          isA<RequestTimedOut>().having(
            (e) => e.timeoutSeconds,
            'timeoutSeconds',
            120,
          ),
        ),
      );
      // connectionError -> still NetworkFailed (not RequestTimedOut)
      forceErrorType = dio.DioExceptionType.connectionError;
      await expectLater(
        openAi
            .translatePage(
              const TranslatePageRequest(
                gid: '1',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', '原文', BubbleKind.dialogue)],
              ),
            )
            .toList(),
        throwsA(isA<NetworkFailed>()),
      );

      // 2. DeepLProvider
      forceErrorType = null;
      final deepL = DeepLProvider(
        config: TranslateSourceConfig(
          id: 'custom:dl',
          kind: TranslateSourceKind.deepl,
          displayName: 'DeepL',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.parse('https://api-free.deepl.com/v2/translate'),
        ),
        secretStore: InMemorySecretStore(),
        ephemeralApiKey: 'dl-key',
        httpClient: makeMockDio(
          bodyFor: (_) => jsonEncode({
            'translations': [
              {'text': '译文'},
            ],
          }),
        ),
      );
      await deepL
          .translatePage(
            const TranslatePageRequest(
              gid: '1',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [SourceSegment('b0', '原文', BubbleKind.dialogue)],
              requestTimeoutSeconds: 0,
            ),
          )
          .toList();
      expect(recordedOptions.last.receiveTimeout, equals(Duration.zero));
      expect(recordedOptions.last.sendTimeout, equals(Duration.zero));

      forceErrorType = dio.DioExceptionType.sendTimeout;
      await expectLater(
        deepL
            .translatePage(
              const TranslatePageRequest(
                gid: '1',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', '原文', BubbleKind.dialogue)],
                requestTimeoutSeconds: 45,
              ),
            )
            .toList(),
        throwsA(
          isA<RequestTimedOut>().having(
            (e) => e.timeoutSeconds,
            'timeoutSeconds',
            45,
          ),
        ),
      );

      // 3. GoogleProvider
      forceErrorType = null;
      final google = GoogleProvider(
        httpClient: makeMockDio(
          bodyFor: (_) => jsonEncode([
            [
              ['译文', '原文', null, null, 10],
            ],
          ]),
        ),
      );
      await google
          .translatePage(
            const TranslatePageRequest(
              gid: '1',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [SourceSegment('b0', '原文', BubbleKind.dialogue)],
              requestTimeoutSeconds: 0,
            ),
          )
          .toList();
      expect(recordedOptions.last.receiveTimeout, equals(Duration.zero));
      expect(recordedOptions.last.sendTimeout, equals(Duration.zero));

      forceErrorType = dio.DioExceptionType.receiveTimeout;
      await expectLater(
        google
            .translatePage(
              const TranslatePageRequest(
                gid: '1',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', '原文', BubbleKind.dialogue)],
                requestTimeoutSeconds: 30,
              ),
            )
            .toList(),
        throwsA(
          isA<RequestTimedOut>().having(
            (e) => e.timeoutSeconds,
            'timeoutSeconds',
            30,
          ),
        ),
      );
    });

    test('RequestTimedOut respects fallbackOnTimeout: keeps active source when false even under autoNextFree, switches only when true', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'phase15_timeout_fb',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(248, 248, 248, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:timeout-fb-p1',
          gid: '25303',
          ser: 1,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '超时测试',
            ),
          ],
          results: const {},
          updatedAt: DateTime.utc(2026, 12, 6),
        ),
      );

      final customSource = TranslateSourceConfig(
        id: 'custom:slow-llm',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Slow LLM',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://slow.example.com/v1'),
        model: 'deepseek-4.1f',
        secretRef: 'key:custom:slow-llm',
      );
      final secrets = InMemorySecretStore();
      await secrets.write('key:custom:slow-llm', 'sk-slow');

      final timeoutDio = dio.Dio();
      timeoutDio.httpClientAdapter = _RecordingAdapter((options) async {
        throw dio.DioException(
          requestOptions: options,
          type: dio.DioExceptionType.receiveTimeout,
        );
      });

      final registry = ProviderRegistry(
        nativeBridge: _StubNativeTranslateBridge(),
        secretStore: secrets,
        googleProvider: GoogleProvider(
          translateFn: (text, {required from, required to}) async =>
              '谷歌兜底:$text',
        ),
        httpClient: timeoutDio,
        isWindowsOverride: false,
      );
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector(const []),
        ocr: _StepReportingOcr(stepsPerCrop: 2),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      // Case A: onSourceError == autoNextFree, fallbackOnTimeout == false (default)
      // -> MUST keep 'custom:slow-llm' and emit TranslateErrorNotice (NOT SuggestSwitchSource!).
      final settingsA = ValueNotifier(
        ImageTranslateSettings(
          onSourceError: SourceErrorPolicy.autoNextFree,
          requestTimeoutSeconds: 60,
          fallbackOnTimeout: false,
          longPressDiscovered: true,
          sourceOrder: const ['custom:slow-llm', 'system', 'google'],
          customSources: [customSource],
        ),
      );
      addTearDown(settingsA.dispose);
      final modelNotifier = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelNotifier.dispose);

      final controllerA = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '25303',
          galleryLanguage: 'japanese',
          images: _SinglePageImageSource('eh:timeout-fb-p1', pngBytes),
        ),
        settingsListenable: settingsA,
        updateSettings: (fn) async {
          settingsA.value = fn(settingsA.value);
        },
        repository: repo,
        patchStore: patchStore,
        registry: registry,
        scheduler: scheduler,
        deviceCondition: _StubDeviceConditionProbe(),
        modelStateListenable: modelNotifier,
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controllerA.dispose);

      await controllerA.setEnabled(
        true,
        sourceId: 'custom:slow-llm',
        confirmed: true,
      );
      final deadlineA = DateTime.now().add(const Duration(seconds: 3));
      while (controllerA.snapshot.value.notice is! TranslateErrorNotice &&
          DateTime.now().isBefore(deadlineA)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect(
        controllerA.snapshot.value.activeSourceId,
        equals('custom:slow-llm'),
        reason: 'fallbackOnTimeout=false must NEVER switch away from slow LLM even when onSourceError=autoNextFree',
      );
      expect(
        controllerA.snapshot.value.notice,
        isA<TranslateErrorNotice>()
            .having((n) => n.canOpenSettings, 'canOpenSettings', isTrue)
            .having((n) => n.reason, 'reason', contains('60s')),
      );
      expect(controllerA.page(1).value.failure, isA<RequestTimedOut>());

      // Case B: fallbackOnTimeout == true -> auto-switches to free fallback ('google').
      final settingsB = ValueNotifier(
        ImageTranslateSettings(
          onSourceError: SourceErrorPolicy.askToSwitch,
          requestTimeoutSeconds: 30,
          fallbackOnTimeout: true,
          longPressDiscovered: true,
          sourceOrder: const ['custom:slow-llm', 'system', 'google'],
          customSources: [customSource],
        ),
      );
      addTearDown(settingsB.dispose);

      final controllerB = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '25304',
          galleryLanguage: 'japanese',
          images: _SinglePageImageSource('eh:timeout-fb-p1', pngBytes),
        ),
        settingsListenable: settingsB,
        updateSettings: (fn) async {
          settingsB.value = fn(settingsB.value);
        },
        repository: repo,
        patchStore: patchStore,
        registry: registry,
        scheduler: scheduler,
        deviceCondition: _StubDeviceConditionProbe(),
        modelStateListenable: modelNotifier,
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controllerB.dispose);

      await controllerB.setEnabled(
        true,
        sourceId: 'custom:slow-llm',
        confirmed: true,
      );
      final deadlineB = DateTime.now().add(const Duration(seconds: 3));
      while ((controllerB.snapshot.value.activeSourceId != 'google' ||
              controllerB.page(1).value.phase != PageTranslatePhase.ready) &&
          DateTime.now().isBefore(deadlineB)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controllerB.snapshot.value.activeSourceId, equals('google'));
      expect(controllerB.page(1).value.phase, equals(PageTranslatePhase.ready));
      expect(controllerB.page(1).value.bubbles.first.text, equals('谷歌兜底:超时测试'));
    });

    test('RequestTimedOut never auto-switches when requestTimeoutSeconds == 0 even if fallbackOnTimeout is true', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'unlimited_timeout_no_fallback',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = _drawColoredBubble(
        bg: img.ColorRgba8(250, 250, 250, 255),
        ink: img.ColorRgba8(20, 20, 20, 255),
      );
      final pngBytes = Uint8List.fromList(img.encodePng(sample.image));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:unlimited-timeout-p1',
          gid: '25305',
          ser: 1,
          imageWidth: 320,
          imageHeight: 420,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          detectionGeneration: 1,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          bubbles: [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: sample.textBox,
              bubbleBox: sample.bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '无限超时不切换',
            ),
          ],
          results: const {},
          updatedAt: DateTime.utc(2026, 12, 6),
        ),
      );

      final customSource = TranslateSourceConfig(
        id: 'custom:unlimited-llm',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Unlimited LLM',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://example.com/v1'),
        model: 'deepseek-test',
        secretRef: 'key:custom:unlimited-llm',
      );
      final secrets = InMemorySecretStore();
      await secrets.write('key:custom:unlimited-llm', 'sk-unlimited');

      final timeoutDio = dio.Dio();
      timeoutDio.httpClientAdapter = _RecordingAdapter((options) async {
        throw dio.DioException(
          requestOptions: options,
          type: dio.DioExceptionType.receiveTimeout,
        );
      });

      final registry = ProviderRegistry(
        nativeBridge: _StubNativeTranslateBridge(),
        secretStore: secrets,
        googleProvider: GoogleProvider(
          translateFn: (text, {required from, required to}) async =>
              '谷歌兜底:$text',
        ),
        httpClient: timeoutDio,
        isWindowsOverride: false,
      );
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _CountingBoxDetector(const []),
        ocr: _StepReportingOcr(stepsPerCrop: 2),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      final modelNotifier = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelNotifier.dispose);

      final settings = ValueNotifier(
        ImageTranslateSettings(
          onSourceError: SourceErrorPolicy.autoNextFree,
          requestTimeoutSeconds: 0,
          fallbackOnTimeout: true,
          longPressDiscovered: true,
          sourceOrder: const ['custom:unlimited-llm', 'system', 'google'],
          customSources: [customSource],
        ),
      );
      addTearDown(settings.dispose);

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: '25305',
          galleryLanguage: 'japanese',
          images: _SinglePageImageSource('eh:unlimited-timeout-p1', pngBytes),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        repository: repo,
        patchStore: patchStore,
        registry: registry,
        scheduler: scheduler,
        deviceCondition: _StubDeviceConditionProbe(),
        modelStateListenable: modelNotifier,
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      await controller.setEnabled(
        true,
        sourceId: 'custom:unlimited-llm',
        confirmed: true,
      );
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(1).value.phase != PageTranslatePhase.failed &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(
        controller.snapshot.value.activeSourceId,
        equals('custom:unlimited-llm'),
        reason: 'requestTimeoutSeconds == 0 (unlimited) must NEVER auto-fallback on RequestTimedOut',
      );
      expect(controller.page(1).value.failure, isA<RequestTimedOut>());
      expect(
        controller.snapshot.value.notice,
        isA<TranslateErrorNotice>().having(
          (n) => n.sourceId,
          'sourceId',
          'custom:unlimited-llm',
        ),
      );
    });

    test('TranslateSourceConfig == and hashCode perform deep equality and order-independent hashing on nested extra', () {
      final a = TranslateSourceConfig(
        id: 'custom:deep-extra',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Deep Extra',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://example.com/v1'),
        model: 'test-model',
        extra: const {
          'headers': {'X-A': '1', 'X-B': '2'},
          'options': [
            {'k1': true, 'k2': 42},
            'tail',
          ],
        },
      );
      final b = TranslateSourceConfig(
        id: 'custom:deep-extra',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Deep Extra',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://example.com/v1'),
        model: 'test-model',
        extra: const {
          // Different key insertion order at both outer and nested levels.
          'options': [
            {'k2': 42, 'k1': true},
            'tail',
          ],
          'headers': {'X-B': '2', 'X-A': '1'},
        },
      );
      final c = TranslateSourceConfig(
        id: 'custom:deep-extra',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Deep Extra',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://example.com/v1'),
        model: 'test-model',
        extra: const {
          'headers': {'X-A': '1', 'X-B': 'DIFFERENT'},
          'options': [
            {'k1': true, 'k2': 42},
            'tail',
          ],
        },
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });
}

class _CountingLayoutRunner extends LayoutIsolateRunner {
  _CountingLayoutRunner() : super(useIsolate: false);

  int calls = 0;
  Set<String> lastSkippedIds = const {};

  @override
  Future<List<BubbleLayoutOutput>> runPageLayout(PageLayoutInput input) async {
    calls++;
    lastSkippedIds = {
      for (final b in input.bubbles)
        if (b.skipLayout) b.bubbleId,
    };
    return LayoutIsolateRunner.computePageLayoutSync(input);
  }
}

class _FakeUnifiedRunner extends LayoutIsolateRunner {
  _FakeUnifiedRunner({required this.unifiedEm, required this.analyzedEmForB})
    : super(useIsolate: false);

  final double unifiedEm;
  final double analyzedEmForB;
  int calls = 0;

  @override
  Future<List<BubbleLayoutOutput>> runPageLayout(PageLayoutInput input) async {
    calls++;
    return [
      for (final b in input.bubbles)
        if (b.skipLayout)
          BubbleLayoutOutput(
            bubbleId: b.bubbleId,
            glyphs: const [],
            inkArgb: b.cachedInkArgb ?? 0xFF1A1A1A,
            usedFontSize: 0,
            hasAnalyzedInk: false,
            unifiedFontSizeNorm: unifiedEm,
            skippedLayout: true,
          )
        else
          BubbleLayoutOutput(
            bubbleId: b.bubbleId,
            glyphs: [
              for (var i = 0; i < b.translatedText.length; i++)
                GlyphPlacement(
                  b.translatedText[i],
                  Offset(b.textBox.center.dx, b.textBox.top + 0.05 * (i + 1)),
                  unifiedEm,
                ),
            ],
            inkArgb: b.cachedInkArgb ?? 0xFF1A1A1A,
            usedFontSize: unifiedEm,
            sourceEmNorm: b.bubbleId == 'b1'
                ? analyzedEmForB
                : (b.cachedSourceEmNorm ?? 0.020),
            hasAnalyzedInk: true,
            unifiedFontSizeNorm: unifiedEm,
          ),
    ];
  }
}

class _StubNativeTranslateBridge implements NativeTranslateBridge {
  @override
  Future<bool> isSupported() async => true;

  @override
  Future<TranslateAvailability> availability(String from, String to) async =>
      const TranslateAvailability(TranslateAvailabilityStatus.ready);

  @override
  Future<bool> requestLanguagePack(String from, String to) async => true;

  @override
  Future<List<String>> translateBatch(
    String from,
    String to,
    List<String> texts, {
    bool Function()? shouldDispatch,
    void Function()? onRequestDispatched,
  }) async {
    if (shouldDispatch?.call() == false) {
      throw const TranslateCancelled();
    }
    onRequestDispatched?.call();
    return [for (final t in texts) '系统:$t'];
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _GatedLayoutRunner extends LayoutIsolateRunner {
  _GatedLayoutRunner({required this.onEnter, required this.gate})
    : super(useIsolate: false);

  final void Function() onEnter;
  final Future<void> Function() gate;

  @override
  Future<List<BubbleLayoutOutput>> runPageLayout(PageLayoutInput input) async {
    onEnter();
    await gate();
    return LayoutIsolateRunner.computePageLayoutSync(input);
  }
}

class _RecordingAdapter implements dio.HttpClientAdapter {
  _RecordingAdapter(this._handler);

  final Future<dio.ResponseBody> Function(dio.RequestOptions options) _handler;

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _handler(options);

  @override
  void close({bool force = false}) {}
}

class _StubDeviceConditionProbe implements DeviceConditionProbe {
  @override
  DeviceCondition get current =>
      const DeviceCondition(DeviceThermal.nominal, false, true, false);

  @override
  Stream<DeviceCondition> get changes => const Stream.empty();

  @override
  Future<void> excludeFromBackup(String path) async {}
}

class _SinglePageImageSource implements ReaderImageSource {
  _SinglePageImageSource(this.imageKey, this.bytes);

  final ImageKey imageKey;
  final Uint8List bytes;

  @override
  int get fileCount => 1;

  @override
  List<int> groupOf(int ser) => [ser];

  @override
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel}) async =>
      TranslateImageRef(
        ser: ser,
        imageKey: imageKey,
        loadBytes: () async => bytes,
      );
}

class _BatchRecordingOcr implements MangaOcrEngine {
  _BatchRecordingOcr(this.batchSizes);

  final List<int> batchSizes;

  @override
  String get id => 'batch-recording-ocr';

  @override
  bool get loaded => true;

  @override
  Future<void> load() async {}

  @override
  Future<void> unload() async {}

  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) async* {
    batchSizes.add(crops.length);
    for (final crop in crops) {
      yield OcrLine(crop.bubbleId, '原文${crop.bubbleId}', 0.95);
    }
  }
}

class _CountingBoxDetector implements BubbleDetector {
  _CountingBoxDetector(this.boxes);

  final List<DetectedBox> boxes;
  int detectCount = 0;

  @override
  String get id => 'counting-box-detector';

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
    return DetectionResult(boxes, const Duration(milliseconds: 5));
  }
}

class _StepReportingOcr implements MangaOcrEngine {
  _StepReportingOcr({required this.stepsPerCrop});

  final int stepsPerCrop;

  @override
  String get id => 'step-reporting-ocr';

  @override
  bool get loaded => true;

  @override
  Future<void> load() async {}

  @override
  Future<void> unload() async {}

  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) async* {
    for (final crop in crops) {
      yield OcrLine(
        crop.bubbleId,
        '原文${crop.bubbleId}',
        0.95,
        decoderSteps: stepsPerCrop,
      );
    }
  }
}

class _MultiPageImageSource implements ReaderImageSource {
  _MultiPageImageSource(this.pages);

  final Map<int, (ImageKey, Uint8List)> pages;

  @override
  int get fileCount => pages.length;

  @override
  List<int> groupOf(int ser) => [ser];

  @override
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel}) async {
    final entry = pages[ser];
    if (entry == null) {
      return null;
    }
    return TranslateImageRef(
      ser: ser,
      imageKey: entry.$1,
      loadBytes: () async => entry.$2,
    );
  }
}

class _InspectingLayoutRunner extends LayoutIsolateRunner {
  _InspectingLayoutRunner({this.simulateDecodeFailureOnFirstCall = false})
    : super(useIsolate: false);

  final bool simulateDecodeFailureOnFirstCall;
  final List<PageLayoutInput> inputs = <PageLayoutInput>[];

  @override
  Future<List<BubbleLayoutOutput>> runPageLayout(PageLayoutInput input) async {
    inputs.add(input);
    if (simulateDecodeFailureOnFirstCall &&
        inputs.length == 1 &&
        input.abortOnDecodeFailure) {
      return const <BubbleLayoutOutput>[];
    }
    return LayoutIsolateRunner.computePageLayoutSync(input);
  }
}

class _FixedDeviceConditionProbe implements DeviceConditionProbe {
  _FixedDeviceConditionProbe(this.current);

  @override
  final DeviceCondition current;

  @override
  Stream<DeviceCondition> get changes => const Stream.empty();

  @override
  Future<void> excludeFromBackup(String path) async {}
}

class _GatedCountingBoxDetector implements BubbleDetector {
  _GatedCountingBoxDetector(
    this.boxes, {
    required this.onDetectEnter,
    required this.gate,
  });

  final List<DetectedBox> boxes;
  final void Function() onDetectEnter;
  final Future<void> gate;
  int detectCount = 0;

  @override
  String get id => 'gated-counting-box-detector';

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
    onDetectEnter();
    await gate;
    return DetectionResult(boxes, const Duration(milliseconds: 5));
  }
}

class _CustomResolveImageSource implements ReaderImageSource {
  _CustomResolveImageSource({required this.fileCount, required this.onResolve});

  @override
  final int fileCount;

  final Future<TranslateImageRef?> Function(int ser) onResolve;

  @override
  List<int> groupOf(int ser) => [ser];

  @override
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel}) =>
      onResolve(ser);
}

class _CallbackNativeTranslateBridge implements NativeTranslateBridge {
  _CallbackNativeTranslateBridge(this._onBatch);

  final Future<List<String>> Function(List<String> texts) _onBatch;

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<TranslateAvailability> availability(String from, String to) async =>
      const TranslateAvailability(TranslateAvailabilityStatus.ready);

  @override
  Future<bool> requestLanguagePack(String from, String to) async => true;

  @override
  Future<List<String>> translateBatch(
    String from,
    String to,
    List<String> texts, {
    bool Function()? shouldDispatch,
    void Function()? onRequestDispatched,
  }) {
    if (shouldDispatch?.call() == false) {
      return Future<List<String>>.error(const TranslateCancelled());
    }
    onRequestDispatched?.call();
    return _onBatch(texts);
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}
