import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart' as dio;
import 'package:eros_fe/pages/image_view/translate/translate_layer_painter.dart';
import 'package:eros_fe/translate/engine/detector_ogkalu.dart';
import 'package:eros_fe/translate/engine/ort_session_port.dart';
import 'package:eros_fe/translate/layout/chamfer_field.dart';
import 'package:eros_fe/translate/layout/contour_typesetter.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
import 'package:eros_fe/translate/layout/layout_models.dart';
import 'package:eros_fe/translate/providers/cancel_token_impl.dart';
import 'package:eros_fe/translate/providers/google_provider.dart';
import 'package:eros_fe/translate/scheduler/lane_pool.dart';
import 'package:eros_fe/translate/scheduler/translate_scheduler.dart';
import 'package:eros_fe/translate/store/layer_repository.dart';
import 'package:eros_fe/translate/store/patch_store.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart' as fort;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

img.Image _drawThinBorderBubbleWithText({
  int width = 320,
  int height = 420,
  bool darkBubble = false,
}) {
  final canvas = img.Image(width: width, height: height, numChannels: 4);
  img.fill(canvas, color: img.ColorRgba8(90, 110, 140, 255));

  final fill = darkBubble
      ? img.ColorRgba8(20, 20, 22, 255)
      : img.ColorRgba8(252, 252, 252, 255);
  final border = darkBubble
      ? img.ColorRgba8(240, 240, 240, 255)
      : img.ColorRgba8(12, 12, 12, 255);
  final ink = darkBubble
      ? img.ColorRgba8(245, 245, 245, 255)
      : img.ColorRgba8(18, 18, 18, 255);

  const cx = 160.0;
  const cy = 210.0;
  const rx = 80.0;
  const ry = 130.0;

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final dx = (x - cx) / rx;
      final dy = (y - cy) / ry;
      final d = dx * dx + dy * dy;
      if (d <= 1.0) {
        // Thin 2px border along ellipse edge.
        final innerDx = (x - cx) / (rx - 2.2);
        final innerDy = (y - cy) / (ry - 2.2);
        canvas.setPixel(
          x,
          y,
          innerDx * innerDx + innerDy * innerDy > 1.0 ? border : fill,
        );
      }
    }
  }

  // Draw two compact vertical glyph columns well inside the bubble.
  for (final colX in [145, 175]) {
    for (var row = 0; row < 4; row++) {
      final topY = 140 + row * 34;
      for (var dy = 0; dy < 16; dy++) {
        for (var dx = -4; dx <= 4; dx++) {
          if (dy < 3 || dy > 12 || dx.abs() < 2) {
            canvas.setPixel(colX + dx, topY + dy, ink);
          }
        }
      }
    }
  }
  return canvas;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('v2 ink-only erasure patch & decoupled contour', () {
    test('preserves thin black border pixels (alpha == 0), tight patchRect, and erases ink cleanly', () {
      final image = _drawThinBorderBubbleWithText();
      // Deliberately make textBox close enough to the right ellipse edge
      // so the thin black border intersects the padded patch window.
      const textBox = Rect.fromLTRB(126 / 320, 128 / 420, 242 / 320, 290 / 420);
      const bubbleBox = Rect.fromLTRB(76 / 320, 76 / 420, 244 / 320, 344 / 420);

      const analyzer = BubbleRoiAnalyzer();
      final res = analyzer.analyzeAndPatch(
        sourceImage: image,
        textBox: textBox,
        bubbleBox: bubbleBox,
        generatePatch: true,
      );

      expect(res.patchPngBytes, isNotNull);
      expect(res.patchRect, isNotNull);

      // patchRect MUST stay tight around textBox (+pad), NOT bubbleBox + 25%.
      expect(res.patchRect!.width, lessThan(textBox.width + 0.05));
      expect(res.patchRect!.height, lessThan(textBox.height + 0.05));
      expect(res.patchRect!.top, greaterThan(bubbleBox.top));

      final patch = img.decodePng(res.patchPngBytes!)!;
      final px0 = (res.patchRect!.left * image.width).round();
      final py0 = (res.patchRect!.top * image.height).round();

      // 1. Original text ink pixel at (175, 145) MUST be opaque & filled with bubble white.
      final inkPx = patch.getPixel(175 - px0, 145 - py0);
      expect(inkPx.a.toInt(), equals(255));
      expect(inkPx.r.toInt(), greaterThan(235));

      // 2. Clean bubble background far from ink MUST be transparent (alpha == 0).
      final bgPx = patch.getPixel(160 - px0, 132 - py0);
      expect(bgPx.a.toInt(), equals(0));

      // 3. Thin black bubble border pixel at (239, 210) intersecting patch edge
      //    MUST remain transparent (alpha == 0) so outline is untouched!
      final borderLocalX = (239 - px0).clamp(0, patch.width - 1);
      final borderLocalY = (210 - py0).clamp(0, patch.height - 1);
      final borderPx = patch.getPixel(borderLocalX, borderLocalY);
      expect(borderPx.a.toInt(), equals(0));
    });

    test('dark-bubble white-ink erasure fills with dark background and keeps border transparent', () {
      final image = _drawThinBorderBubbleWithText(darkBubble: true);
      const textBox = Rect.fromLTRB(126 / 320, 128 / 420, 242 / 320, 290 / 420);
      const bubbleBox = Rect.fromLTRB(76 / 320, 76 / 420, 244 / 320, 344 / 420);

      const analyzer = BubbleRoiAnalyzer();
      final res = analyzer.analyzeAndPatch(
        sourceImage: image,
        textBox: textBox,
        bubbleBox: bubbleBox,
        generatePatch: true,
      );

      expect(res.patchPngBytes, isNotNull);
      expect((res.field.inkArgb >> 16) & 0xFF, greaterThan(200));

      final patch = img.decodePng(res.patchPngBytes!)!;
      final px0 = (res.patchRect!.left * image.width).round();
      final py0 = (res.patchRect!.top * image.height).round();
      final inkPx = patch.getPixel(175 - px0, 145 - py0);
      expect(inkPx.a.toInt(), equals(255));
      expect(inkPx.r.toInt(), lessThan(45));
    });

    test('LayoutIsolateRunner accepts pre-decoded RGBA bytes without encoded bytes', () async {
      final image = _drawThinBorderBubbleWithText();
      final rgba = Uint8List(image.width * image.height * 4);
      var offset = 0;
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          final p = image.getPixel(x, y);
          rgba[offset++] = p.r.toInt();
          rgba[offset++] = p.g.toInt();
          rgba[offset++] = p.b.toInt();
          rgba[offset++] = p.a.toInt();
        }
      }

      const runner = LayoutIsolateRunner(useIsolate: true);
      final outputs = await runner.runPageLayout(
        PageLayoutInput(
          imageWidth: image.width,
          imageHeight: image.height,
          decodedRgba: rgba,
          bubbles: const [
            BubbleLayoutInput(
              bubbleId: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(
                128 / 320,
                132 / 420,
                192 / 320,
                286 / 420,
              ),
              bubbleBox: Rect.fromLTRB(
                80 / 320,
                80 / 420,
                240 / 320,
                340 / 420,
              ),
              orientation: TextOrientation.vertical,
              sourceText: 'テスト',
              translatedText: '你好世界！',
            ),
          ],
        ),
      );

      expect(outputs, hasLength(1));
      expect(outputs.first.patchPngBytes, isNotNull);
      expect(outputs.first.patchRect, isNotNull);
      expect(outputs.first.patchPngBytes!.sublist(0, 4), [
        0x89,
        0x50,
        0x4E,
        0x47,
      ]);
    });
  });

  group('conjoined twin bubbles & two-pass painting', () {
    test('splitOverlappingBubbleBoxes clips shared twin bubble safe boxes without overlap', () {
      const sharedBubble = Rect.fromLTRB(0.10, 0.20, 0.50, 0.70);
      const rightText = Rect.fromLTRB(0.32, 0.26, 0.46, 0.62);
      const leftText = Rect.fromLTRB(0.14, 0.30, 0.28, 0.66);

      final v1 = DetectorOgkalu.selectV1Bubbles(const [
        DetectedBox(sharedBubble, DetectedClass.bubble, 0.95),
        DetectedBox(rightText, DetectedClass.textBubble, 0.93),
        DetectedBox(leftText, DetectedClass.textBubble, 0.91),
      ]);

      expect(v1, hasLength(2));
      final box0 = v1[0].bubbleBox!;
      final box1 = v1[1].bubbleBox!;
      final inter = box0.intersect(box1);
      expect(inter.width <= 0 || inter.height <= 0, isTrue);

      // Run layout on both twin bubbles and verify zero glyph collisions.
      final outputs = LayoutIsolateRunner.computePageLayoutSync(
        PageLayoutInput(
          imageWidth: 960,
          imageHeight: 1358,
          generatePatches: false,
          bubbles: [
            BubbleLayoutInput(
              bubbleId: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: v1[0].textBox,
              bubbleBox: v1[0].bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '右のセリフ',
              translatedText: '或者说，最近已经有一段时间了。',
            ),
            BubbleLayoutInput(
              bubbleId: 'b1',
              order: 1,
              kind: BubbleKind.dialogue,
              textBox: v1[1].textBox,
              bubbleBox: v1[1].bubbleBox,
              orientation: TextOrientation.vertical,
              sourceText: '左のセリフ',
              translatedText: '真是让人坐立不安啊……',
            ),
          ],
        ),
      );

      expect(outputs, hasLength(2));
      final rightGlyphMinX = outputs[0].glyphs
          .map((g) => g.center.dx)
          .reduce((a, b) => a < b ? a : b);
      final leftGlyphMaxX = outputs[1].glyphs
          .map((g) => g.center.dx)
          .reduce((a, b) => a > b ? a : b);
      expect(leftGlyphMaxX, lessThan(rightGlyphMinX));
    });

    testWidgets(
      'two-pass painting never lets bubble B patch occlude bubble A glyphs',
      (tester) async {
        // Create an opaque white 40x40 patch image for bubble B.
        final whitePatch = await tester.runAsync(() async {
          final rec = ui.PictureRecorder();
          final c = Canvas(rec);
          c.drawRect(
            const Rect.fromLTWH(0, 0, 40, 40),
            Paint()..color = const Color(0xFFFFFFFF),
          );
          final pic = rec.endRecording();
          try {
            return await pic.toImage(40, 40);
          } finally {
            pic.dispose();
          }
        });
        addTearDown(() => whitePatch?.dispose());

        // Bubble A has a solid black glyph at (0.5, 0.5).
        // Bubble B (painted AFTER Bubble A in list order) has a patch that
        // covers (0.4..0.6, 0.4..0.6) — directly over Bubble A's glyph!
        // With Two-Pass painting, all patches render in Pass 1 and all glyphs
        // in Pass 2, so Bubble A's black glyph MUST remain visible on top!
        final rendered = await tester.runAsync(() async {
          final rec = ui.PictureRecorder();
          final c = Canvas(rec);
          c.drawRect(
            const Rect.fromLTWH(0, 0, 100, 100),
            Paint()..color = const Color(0xFFFFFFFF),
          );
          TranslateLayerPainter.paintSettledBubblesDirect(
            canvas: c,
            destinationRect: const Rect.fromLTWH(0, 0, 100, 100),
            bubbles: const [
              BubbleRender(
                bubbleId: 'bA',
                order: 0,
                textBox: Rect.fromLTRB(0.35, 0.35, 0.65, 0.65),
                text: '■',
                sourceText: 'A',
                glyphs: [GlyphPlacement('■', Offset(0.5, 0.5), 0.24)],
                inkArgb: 0xFF000000,
                resultKey: 'google:v1:-:zh-Hans',
                version: 0,
                versionCount: 1,
              ),
              BubbleRender(
                bubbleId: 'bB',
                order: 1,
                textBox: Rect.fromLTRB(0.40, 0.40, 0.60, 0.60),
                text: '',
                sourceText: 'B',
                glyphs: [],
                inkArgb: 0xFF000000,
                resultKey: 'google:v1:-:zh-Hans',
                version: 0,
                versionCount: 1,
                patchRect: Rect.fromLTRB(0.40, 0.40, 0.60, 0.60),
              ),
            ],
            patchesByBubbleId: {'bB': whitePatch!},
          );
          final pic = rec.endRecording();
          try {
            final imgOut = await pic.toImage(100, 100);
            try {
              final bd = await imgOut.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              );
              return bd!.buffer.asUint8List();
            } finally {
              imgOut.dispose();
            }
          } finally {
            pic.dispose();
          }
        });

        // Count dark pixels in the center 24x24 square where Bubble A's glyph sits.
        var darkPixels = 0;
        for (var y = 38; y < 62; y++) {
          for (var x = 38; x < 62; x++) {
            final idx = (y * 100 + x) * 4;
            if (rendered![idx] < 120) {
              darkPixels++;
            }
          }
        }
        expect(
          darkPixels,
          greaterThan(20),
          reason: 'Bubble B patch in Pass 1 must never cover Bubble A glyphs in Pass 2',
        );
      },
    );
  });

  group('v0.7 professional vertical typesetting', () {
    test('normalizes punctuation, maps VMAP without double rotation, and groups tate-chu-yoko', () {
      expect(
        ContourTypesetter.normalizeMangaText('现在我想起来...真的吗?!'),
        '现在我想起来…真的吗？！',
      );
      expect(
        ContourTypesetter.normalizeMangaText('发生性关系......等一下,24小时!'),
        '发生性关系……等一下，24小时！',
      );

      const analyzer = BubbleRoiAnalyzer();
      const typesetter = ContourTypesetter();
      const box = Rect.fromLTRB(0.25, 0.15, 0.75, 0.75);
      final field = analyzer.buildSyntheticContour(
        textBox: box,
        bubbleBox: box,
        imageWidth: 960,
        imageHeight: 1358,
      );

      final res = typesetter.typeset(
        text: '还有24分钟...真的吗?!「走吧，好不好。」',
        textBox: box,
        bubbleBox: box,
        field: field,
        orientation: TextOrientation.vertical,
        imageWidth: 960,
        imageHeight: 1358,
      );

      final chars = res.glyphs.map((g) => g.char).toList();
      expect(chars, contains('24'));
      expect(chars, contains('?!'));
      expect(chars, contains('︙'));
      expect(chars, contains('︐'));
      expect(chars, contains('︒'));
      expect(chars, contains('﹁'));
      expect(chars, contains('﹂'));

      final tcy24 = res.glyphs.firstWhere((g) => g.char == '24');
      final tcyBang = res.glyphs.firstWhere((g) => g.char == '?!');
      expect(tcy24.isTcy, isTrue);
      expect(tcy24.rotate90, isFalse);
      expect(tcyBang.isTcy, isTrue);
      expect(tcyBang.rotate90, isFalse);

      // No VMAP character should have rotate90 == true.
      for (final g in res.glyphs) {
        if (ContourTypesetter.verticalPunctuationMap.values.contains(g.char)) {
          expect(g.rotate90, isFalse);
        }
      }
    });

    test('balanced vertical column splitting eliminates single-char orphan columns', () {
      const analyzer = BubbleRoiAnalyzer();
      const typesetter = ContourTypesetter();
      // Tall narrow bubble that naturally fits 2 columns for 7 chars (4+3, not 6+1!).
      const box = Rect.fromLTRB(0.35, 0.15, 0.65, 0.55);
      final field = analyzer.buildSyntheticContour(
        textBox: box,
        bubbleBox: box,
        imageWidth: 960,
        imageHeight: 1358,
      );

      final res = typesetter.typeset(
        text: '现在我想起来了',
        textBox: box,
        bubbleBox: box,
        field: field,
        orientation: TextOrientation.vertical,
        imageWidth: 960,
        imageHeight: 1358,
      );

      final cols = <int, List<GlyphPlacement>>{};
      for (final g in res.glyphs) {
        final key = (g.center.dx * 1000).round();
        cols.putIfAbsent(key, () => []).add(g);
      }
      if (cols.length >= 2) {
        final lengths = cols.values.map((c) => c.length).toList();
        final maxLen = lengths.reduce((a, b) => a > b ? a : b);
        final minLen = lengths.reduce((a, b) => a < b ? a : b);
        expect(
          minLen,
          greaterThan(1),
          reason:
              'Balanced columns must avoid single-character orphan column: $lengths',
        );
        expect(maxLen - minLen, lessThanOrEqualTo(1));
      }
    });
  });

  group('v1 -> v2 patch cache auto-upgrade', () {
    test(
      'renderLayer rebuilds legacy v1 patch files into _v2.png automatically',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('patch_v2_test');
        addTearDown(() => tempDir.delete(recursive: true));

        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore(tempDir.path);
        final lanes = TranslateLanePool();
        addTearDown(lanes.dispose);

        final image = _drawThinBorderBubbleWithText();
        final pngBytes = Uint8List.fromList(img.encodePng(image));

        // Seed a cached layer with a legacy v1 patch filename (no `_v2.png`).
        final legacyLayer = TranslationLayer(
          imageKey: 'eh:legacy1234',
          gid: '999',
          ser: 1,
          imageWidth: image.width,
          imageHeight: image.height,
          detectorId: 'det',
          ocrId: 'ocr',
          sourceLang: 'ja',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(
                128 / 320,
                132 / 420,
                192 / 320,
                286 / 420,
              ),
              bubbleBox: Rect.fromLTRB(
                80 / 320,
                80 / 420,
                240 / 320,
                340 / 420,
              ),
              orientation: TextOrientation.vertical,
              sourceText: 'テスト',
              patchFile: '999/eh_legacy1234_b0.png',
              patchRect: Rect.fromLTRB(0.1, 0.1, 0.9, 0.9),
            ),
          ],
          results: {
            'google:v1:-:zh-Hans': TranslationSourceResult(
              resultKey: 'google:v1:-:zh-Hans',
              sourceId: 'google',
              versions: [
                TranslationVersion(
                  texts: const {'b0': '测试译文'},
                  createdAt: DateTime.now().toUtc(),
                  ocrRevisions: const {'b0': 0},
                ),
              ],
              current: 0,
            ),
          },
          updatedAt: DateTime.now().toUtc(),
        );
        await repo.saveLayer(legacyLayer);

        final scheduler = TranslateScheduler(
          lanes: lanes,
          repository: repo,
          patchStore: patchStore,
          detector: _NoopDetector(),
          ocr: _NoopOcr(),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final rendered = await scheduler.renderLayer(
          layer: legacyLayer,
          resultKey: 'google:v1:-:zh-Hans',
          settings: const ImageTranslateSettings(),
          priority: 0,
          tag: 'test',
          loadBytesIfNeeded: () async => pngBytes,
        );

        expect(rendered.renders, hasLength(1));
        final newPatchFile = rendered.renders.first.patchFile!;
        expect(PatchStore.isCurrentPatchFile(newPatchFile), isTrue);
        expect(newPatchFile.endsWith(PatchStore.currentPatchSuffix), isTrue);
        // Upgraded patchRect must be tight around textBox, NOT the huge legacy 0.1..0.9 rect!
        expect(rendered.renders.first.patchRect!.width, lessThan(0.30));
      },
    );
  });

  group('Codex review fixes: ORT CPU reopen/close race & Google CancelToken', () {
    const ortChannel = MethodChannel('flutter_onnxruntime');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ortChannel, null);
    });

    test('ORT CPU fallback coordinates with concurrent close() without leaking recreated session', () async {
      final closedIds = <String>[];
      var createCount = 0;
      final reopenGate = Completer<void>();
      final reopenStarted = Completer<void>();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ortChannel, (call) async {
            switch (call.method) {
              case 'getAvailableProviders':
                return <String>['CORE_ML', 'CPU'];
              case 'createSession':
                createCount++;
                if (createCount == 1) {
                  return <String, Object?>{
                    'sessionId': 'hw-1',
                    'inputNames': <String>['x'],
                    'outputNames': <String>['y'],
                  };
                }
                if (!reopenStarted.isCompleted) {
                  reopenStarted.complete();
                }
                await reopenGate.future;
                return <String, Object?>{
                  'sessionId': 'cpu-2',
                  'inputNames': <String>['x'],
                  'outputNames': <String>['y'],
                };
              case 'createOrtValue':
                return <String, Object?>{
                  'valueId': 'v-${DateTime.now().microsecondsSinceEpoch}',
                  'dataType': 'float32',
                  'shape': <int>[1],
                };
              case 'disposeOrtValue':
              case 'releaseOrtValue':
                return null;
              case 'runInference':
                final args = (call.arguments as Map).cast<String, Object?>();
                if (args['sessionId'] == 'hw-1') {
                  throw PlatformException(
                    code: 'INFERENCE_ERROR',
                    message: 'CoreML failed',
                  );
                }
                return <String, Object?>{
                  'y': <Object?>[
                    'out-1',
                    'float32',
                    <int>[1],
                  ],
                };
              case 'closeSession':
                final args = (call.arguments as Map).cast<String, Object?>();
                closedIds.add(args['sessionId'] as String);
                return null;
            }
            return null;
          });

      final port = FlutterOnnxRuntimePort(
        preferredProviders: const [
          fort.OrtProvider.CORE_ML,
          fort.OrtProvider.CPU,
        ],
      );
      final session = await port.openSession('/tmp/model.onnx');

      final runExpectation = expectLater(
        session.run({
          'x': OrtTensor.float32(Float32List.fromList([1.0]), const [1]),
        }),
        throwsA(isA<StateError>()),
      );

      // Wait until CPU session reopen is in flight, then concurrently close().
      await reopenStarted.future;
      final closeFuture = session.close();
      reopenGate.complete();

      await runExpectation;
      await closeFuture;

      // Both the original hardware session AND the newly created CPU session
      // must be closed (zero native handle leak).
      expect(closedIds, containsAll(['hw-1', 'cpu-2']));
      expect(createCount, equals(2));
    });

    test('ORT concurrent failing run() calls deduplicate CPU session recreation to 1', () async {
      var createCount = 0;
      final reopenGate = Completer<void>();
      final reopenStarted = Completer<void>();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ortChannel, (call) async {
            switch (call.method) {
              case 'getAvailableProviders':
                return <String>['CORE_ML', 'CPU'];
              case 'createSession':
                createCount++;
                if (createCount == 1) {
                  return <String, Object?>{
                    'sessionId': 'hw-1',
                    'inputNames': <String>['x'],
                    'outputNames': <String>['y'],
                  };
                }
                if (!reopenStarted.isCompleted) {
                  reopenStarted.complete();
                }
                await reopenGate.future;
                return <String, Object?>{
                  'sessionId': 'cpu-2',
                  'inputNames': <String>['x'],
                  'outputNames': <String>['y'],
                };
              case 'createOrtValue':
                return <String, Object?>{
                  'valueId': 'v-${DateTime.now().microsecondsSinceEpoch}',
                  'dataType': 'float32',
                  'shape': <int>[1],
                };
              case 'getOrtValueData':
                return <String, Object?>{
                  'data': <double>[42.0],
                  'shape': <int>[1],
                };
              case 'disposeOrtValue':
              case 'releaseOrtValue':
              case 'closeSession':
                return null;
              case 'runInference':
                final args = (call.arguments as Map).cast<String, Object?>();
                if (args['sessionId'] == 'hw-1') {
                  throw PlatformException(
                    code: 'INFERENCE_ERROR',
                    message: 'CoreML failed',
                  );
                }
                return <String, Object?>{
                  'y': <Object?>[
                    'out-1',
                    'float32',
                    <int>[1],
                  ],
                };
            }
            return null;
          });

      final port = FlutterOnnxRuntimePort(
        preferredProviders: const [
          fort.OrtProvider.CORE_ML,
          fort.OrtProvider.CPU,
        ],
      );
      final session = await port.openSession('/tmp/model.onnx');
      addTearDown(session.close);

      final input = {
        'x': OrtTensor.float32(Float32List.fromList([1.0]), const [1]),
      };
      final f1 = session.run(input);
      final f2 = session.run(input);

      await reopenStarted.future;
      reopenGate.complete();

      final results = await Future.wait([f1, f2]);
      expect(results[0]['y']!.asFloat32.first, 42.0);
      expect(results[1]['y']!.asFloat32.first, 42.0);
      // Only 1 initial hardware session + 1 shared CPU fallback session.
      expect(createCount, equals(2));
    });

    test('GoogleProvider wires CancelToken to dio.CancelToken and aborts in-flight HTTP immediately', () async {
      final requestStarted = Completer<void>();
      final dioCancelled = Completer<void>();

      final client = dio.Dio()
        ..httpClientAdapter = _CancelAwareAdapter(
          onFetch: (options, cancelFuture) async {
            if (!requestStarted.isCompleted) {
              requestStarted.complete();
            }
            if (cancelFuture != null) {
              unawaited(
                cancelFuture.whenComplete(() {
                  if (!dioCancelled.isCompleted) {
                    dioCancelled.complete();
                  }
                }),
              );
            }
            // Hang indefinitely unless cancelled via dio.CancelToken.
            await Completer<void>().future;
            return dio.ResponseBody.fromString(
              jsonEncode([
                [
                  ['x', 'y'],
                ],
              ]),
              200,
            );
          },
        );

      final provider = GoogleProvider(httpClient: client);
      final cancel = SimpleCancelToken();

      final expectation = expectLater(
        provider
            .translatePage(
              const TranslatePageRequest(
                gid: '1',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', 'こんにちは', BubbleKind.dialogue)],
              ),
              cancel: cancel,
            )
            .toList(),
        throwsA(isA<TranslateCancelled>()),
      );

      await requestStarted.future;
      cancel.cancel();

      await dioCancelled.future.timeout(const Duration(seconds: 2));
      await expectation;
    });
  });
}

class _NoopDetector implements BubbleDetector {
  @override
  String get id => 'noop';
  @override
  int get inputSize => 640;
  @override
  bool get loaded => true;
  @override
  Future<void> load() async {}
  @override
  Future<void> unload() async {}
  @override
  Future<DetectionResult> detect(DetectorInput input) async =>
      const DetectionResult([], Duration.zero);
}

class _NoopOcr implements MangaOcrEngine {
  @override
  String get id => 'noop';
  @override
  bool get loaded => true;
  @override
  Future<void> load() async {}
  @override
  Future<void> unload() async {}
  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) =>
      const Stream.empty();
}

class _CancelAwareAdapter implements dio.HttpClientAdapter {
  _CancelAwareAdapter({required this.onFetch});

  final Future<dio.ResponseBody> Function(
    dio.RequestOptions options,
    Future<void>? cancelFuture,
  )
  onFetch;

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => onFetch(options, cancelFuture);

  @override
  void close({bool force = false}) {}
}
