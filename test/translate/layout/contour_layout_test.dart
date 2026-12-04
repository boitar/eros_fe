import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:eros_fe/translate/layout/chamfer_field.dart';
import 'package:eros_fe/translate/layout/contour_typesetter.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
import 'package:eros_fe/translate/layout/layout_models.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _makeBubblePng({
  int width = 400,
  int height = 600,
  Rect bubbleNorm = const Rect.fromLTRB(0.2, 0.2, 0.8, 0.7),
  bool darkBubble = false,
}) {
  final canvas = img.Image(width: width, height: height, numChannels: 4);
  // Fill exterior with medium gray artwork background.
  img.fill(canvas, color: img.ColorRgba8(120, 120, 120, 255));

  final cx = (bubbleNorm.center.dx * width).round();
  final cy = (bubbleNorm.center.dy * height).round();
  final rx = (bubbleNorm.width * width * 0.48).round();
  final ry = (bubbleNorm.height * height * 0.48).round();

  final fill = darkBubble
      ? img.ColorRgba8(24, 24, 24, 255)
      : img.ColorRgba8(250, 250, 250, 255);
  final outline = darkBubble
      ? img.ColorRgba8(230, 230, 230, 255)
      : img.ColorRgba8(15, 15, 15, 255);

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final dx = (x - cx) / rx;
      final dy = (y - cy) / ry;
      final r2 = dx * dx + dy * dy;
      if (r2 <= 1.0) {
        canvas.setPixel(x, y, r2 >= 0.88 ? outline : fill);
      }
    }
  }

  // Draw synthetic dark/light text strokes inside the bubble to test hole fill.
  final stroke = darkBubble
      ? img.ColorRgba8(240, 240, 240, 255)
      : img.ColorRgba8(20, 20, 20, 255);
  for (var x = cx - 30; x <= cx + 30; x += 15) {
    for (var y = cy - 40; y <= cy + 40; y++) {
      canvas.setPixel(x, y, stroke);
    }
  }

  return Uint8List.fromList(img.encodePng(canvas));
}

void main() {
  test(
    '0 out-of-bounds glyphs across vertical, horizontal and shrink-to-fit',
    () {
      const analyzer = BubbleRoiAnalyzer();
      const typesetter = ContourTypesetter();

      const cases = [
        (
          box: Rect.fromLTRB(0.55, 0.12, 0.85, 0.55),
          orient: TextOrientation.vertical,
          text: '今天天气真不错呢，我们一起去买漫画吧！',
        ),
        (
          box: Rect.fromLTRB(0.10, 0.62, 0.58, 0.80),
          orient: TextOrientation.horizontal,
          text: '放学后的教室里，夕阳把窗帘染成了金色。',
        ),
        (
          box: Rect.fromLTRB(0.20, 0.20, 0.34, 0.42),
          orient: TextOrientation.vertical,
          text: '这是一段超级长超级长非常挤的台词用来测试最小缩字和溢出保护绝对不会超出气泡边界的！',
        ),
      ];

      for (final c in cases) {
        final field = analyzer.buildSyntheticContour(
          textBox: c.box,
          bubbleBox: c.box,
          imageWidth: 800,
          imageHeight: 1200,
        );
        expect(field.bufferBytes, lessThan(1024 * 1024));

        final result = typesetter.typeset(
          text: c.text,
          textBox: c.box,
          bubbleBox: c.box,
          field: field,
          orientation: c.orient,
          imageWidth: 800,
          imageHeight: 1200,
        );

        expect(result.glyphs, isNotEmpty);
        const aspect = 800 / 1200;
        for (final g in result.glyphs) {
          final halfW = (g.fontSize / aspect) * 0.5;
          final halfH = g.fontSize * 0.5;
          expect(g.center.dx - halfW, greaterThanOrEqualTo(c.box.left - 1e-3));
          expect(g.center.dx + halfW, lessThanOrEqualTo(c.box.right + 1e-3));
          expect(g.center.dy - halfH, greaterThanOrEqualTo(c.box.top - 1e-3));
          expect(g.center.dy + halfH, lessThanOrEqualTo(c.box.bottom + 1e-3));
          expect(
            field.distanceAtNorm(g.center.dx, g.center.dy),
            greaterThan(0),
          );
        }
      }
    },
  );

  test('kinsoku forbids punctuation at column/line start and rotates vertical marks', () {
    const analyzer = BubbleRoiAnalyzer();
    const typesetter = ContourTypesetter();
    const box = Rect.fromLTRB(0.3, 0.2, 0.7, 0.45);
    final field = analyzer.buildSyntheticContour(
      textBox: box,
      bubbleBox: box,
      imageWidth: 800,
      imageHeight: 1200,
    );

    final result = typesetter.typeset(
      text: '「你好啊，世界！」测试——省略…结束。',
      textBox: box,
      bubbleBox: box,
      field: field,
      orientation: TextOrientation.vertical,
      imageWidth: 800,
      imageHeight: 1200,
    );

    // Group glyphs by column x-coordinate.
    final columns = <int, List<GlyphPlacement>>{};
    for (final g in result.glyphs) {
      final bucket = (g.center.dx * 1000).round();
      columns.putIfAbsent(bucket, () => []).add(g);
    }
    for (final col in columns.values) {
      col.sort((a, b) => a.center.dy.compareTo(b.center.dy));
      expect(
        ContourTypesetter.lineStartForbidden.contains(col.first.char),
        isFalse,
        reason: 'Forbidden punctuation "${col.first.char}" started a column',
      );
    }

    // v2 maps CJK vertical punctuation via VMAP (`﹁`, `﹂`, `︱`, `︙`) without
    // double `rotate90`; residual brackets/tilde still set `rotate90: true`.
    final glyphChars = result.glyphs.map((g) => g.char).toSet();
    expect(glyphChars, containsAll(['﹁', '﹂', '︱', '︙']));
    for (final g in result.glyphs) {
      if (ContourTypesetter.verticalPunctuationMap.values.contains(g.char)) {
        expect(
          g.rotate90,
          isFalse,
          reason: 'VMAP glyph "${g.char}" must not double-rotate',
        );
      }
    }
  });

  test('ROI analyzer generates PNG erasure patch, fills holes and selects ink', () async {
    final whitePng = _makeBubblePng();
    final darkPng = _makeBubblePng(darkBubble: true);
    const runner = LayoutIsolateRunner(useIsolate: true);

    final whiteOut = await runner.runPageLayout(
      PageLayoutInput(
        imageWidth: 400,
        imageHeight: 600,
        encodedImageBytes: whitePng,
        bubbles: const [
          BubbleLayoutInput(
            bubbleId: 'b0',
            order: 0,
            kind: BubbleKind.dialogue,
            textBox: Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
            bubbleBox: Rect.fromLTRB(0.20, 0.20, 0.80, 0.70),
            orientation: TextOrientation.vertical,
            sourceText: 'テスト',
            translatedText: '你好世界！',
          ),
        ],
      ),
    );

    expect(whiteOut, hasLength(1));
    final b0 = whiteOut.first;
    expect(b0.falsePositive, isFalse);
    // Sampled ink on white bubble is dark (matching drawn stroke RGB 20,20,20).
    expect((b0.inkArgb >> 16) & 0xFF, lessThan(60));
    expect(b0.patchPngBytes, isNotNull);
    expect(b0.patchRect, isNotNull);
    // Verify PNG magic signature (B5: PNG encoding only).
    expect(b0.patchPngBytes!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);

    final darkOut = LayoutIsolateRunner.computePageLayoutSync(
      PageLayoutInput(
        imageWidth: 400,
        imageHeight: 600,
        encodedImageBytes: darkPng,
        bubbles: const [
          BubbleLayoutInput(
            bubbleId: 'b1',
            order: 0,
            kind: BubbleKind.dialogue,
            textBox: Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
            bubbleBox: Rect.fromLTRB(0.20, 0.20, 0.80, 0.70),
            orientation: TextOrientation.vertical,
            sourceText: '暗い',
            translatedText: '深色气泡',
          ),
        ],
      ),
    );
    // Sampled ink on dark bubble is light (matching drawn stroke RGB 240,240,240).
    expect((darkOut.first.inkArgb >> 16) & 0xFF, greaterThan(200));
  });

  test('colorful photographic non-bubble ROI is flagged as false positive', () {
    final photo = img.Image(width: 200, height: 200, numChannels: 4);
    for (var y = 0; y < 200; y++) {
      for (var x = 0; x < 200; x++) {
        photo.setPixelRgba(
          x,
          y,
          (x * 7 + y * 3) % 256,
          (x * 13) % 256,
          (y * 17) % 256,
          255,
        );
      }
    }
    const analyzer = BubbleRoiAnalyzer();
    final res = analyzer.analyzeAndPatch(
      sourceImage: photo,
      textBox: const Rect.fromLTRB(0.2, 0.2, 0.8, 0.8),
      generatePatch: true,
    );
    expect(res.field.falsePositive, isTrue);
    expect(res.patchPngBytes, isNull);
  });
}
