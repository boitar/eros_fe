import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_bridge.dart';
import 'package:eros_fe/pages/image_view/translate/translate_layer_painter.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/translate/engine/model_assets.dart';
import 'package:eros_fe/translate/engine/ort_session_port.dart';
import 'package:eros_fe/translate/layout/chamfer_field.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
import 'package:eros_fe/translate/providers/cancel_token_impl.dart';
import 'package:eros_fe/translate/providers/google_provider.dart';
import 'package:eros_fe/translate/providers/provider_registry.dart';
import 'package:eros_fe/translate/scheduler/lane_pool.dart';
import 'package:eros_fe/translate/scheduler/translate_scheduler.dart';
import 'package:eros_fe/translate/service/image_translate_service.dart';
import 'package:eros_fe/translate/store/layer_repository.dart';
import 'package:eros_fe/translate/store/patch_store.dart';
import 'package:eros_fe/translate/store/secret_store.dart';
import 'package:eros_fe/translate/store/settings_store.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart' as fort;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:image/image.dart' as img;

import 'fakes/fake_image_translate_host.dart';
import 'fakes/fake_reader_translate_controller.dart';

img.Image _drawDarkBubbleWithLightInk({int width = 320, int height = 420}) {
  final canvas = img.Image(width: width, height: height, numChannels: 4);
  img.fill(canvas, color: img.ColorRgba8(90, 110, 140, 255));
  final fill = img.ColorRgba8(18, 18, 22, 255);
  final border = img.ColorRgba8(240, 240, 240, 255);
  final ink = img.ColorRgba8(248, 248, 248, 255);

  const cx = 160.0;
  const cy = 210.0;
  const rx = 80.0;
  const ry = 130.0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final dx = (x - cx) / rx;
      final dy = (y - cy) / ry;
      if (dx * dx + dy * dy <= 1.0) {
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

Future<ui.Image> _makeSolidUiImage(int w, int h, Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = color,
  );
  final pic = recorder.endRecording();
  final image = await pic.toImage(w, h);
  pic.dispose();
  return image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Codex R1 #1: dark-bubble inkArgb survives warm-cache re-render', () {
    test(
      'warm re-render with existing v2 patch preserves analyzed light inkArgb',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('r1_ink_');
        addTearDown(() => tempDir.delete(recursive: true));

        final darkPage = _drawDarkBubbleWithLightInk();
        final pngBytes = Uint8List.fromList(img.encodePng(darkPage));

        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore(tempDir.path);
        final scheduler = TranslateScheduler(
          lanes: TranslateLanePool(),
          detector: _NoopDetector(),
          ocr: _NoopOcr(),
          repository: repo,
          patchStore: patchStore,
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        const resultKey = 'google:v1:-:zh-Hans';
        final initialLayer = TranslationLayer(
          imageKey: 'dark-page-1',
          gid: '999',
          ser: 1,
          imageWidth: darkPage.width,
          imageHeight: darkPage.height,
          sourceLang: 'ja',
          detectorId: 'noop',
          ocrId: 'noop',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(
                126 / 320,
                128 / 420,
                210 / 320,
                290 / 420,
              ),
              bubbleBox: Rect.fromLTRB(
                76 / 320,
                76 / 420,
                244 / 320,
                344 / 420,
              ),
              orientation: TextOrientation.vertical,
              sourceText: '暗い吹き出し',
              ocrRevision: 1,
            ),
          ],
          results: {
            resultKey: TranslationSourceResult(
              resultKey: resultKey,
              sourceId: 'google',
              current: 0,
              versions: [
                TranslationVersion(
                  texts: const {'b0': '黑底白字'},
                  createdAt: DateTime.utc(2026),
                  ocrRevisions: const {'b0': 1},
                ),
              ],
            ),
          },
          updatedAt: DateTime.utc(2026),
        );
        await repo.saveLayer(initialLayer);

        // Cold render: analyzes real dark-bubble pixels, writes v2 patch + light ink.
        final cold = await scheduler.renderLayer(
          layer: initialLayer,
          resultKey: resultKey,
          settings: const ImageTranslateSettings(),
          priority: TranslateScheduler.priorityVisible,
          tag: 'cold',
          imageBytes: pngBytes,
        );
        expect(cold.renders, hasLength(1));
        final coldInk = cold.renders.first.inkArgb;
        expect(Color(coldInk).computeLuminance(), greaterThan(0.7));
        expect(
          PatchStore.isCurrentPatchFile(cold.layer.bubbles.first.patchFile),
          isTrue,
        );
        expect(cold.layer.bubbles.first.inkArgb, equals(coldInk));

        // Warm re-render: existing v2 patch -> no source pixels passed -> synthetic contour.
        final warm = await scheduler.renderLayer(
          layer: cold.layer,
          resultKey: resultKey,
          settings: const ImageTranslateSettings(),
          priority: TranslateScheduler.priorityVisible,
          tag: 'warm',
        );
        expect(warm.renders, hasLength(1));
        expect(warm.renders.first.inkArgb, equals(coldInk));
        expect(warm.layer.bubbles.first.inkArgb, equals(coldInk));

        final persisted = await repo.getLayer('dark-page-1');
        expect(persisted, isNotNull);
        expect(persisted!.bubbles.first.inkArgb, equals(coldInk));
      },
    );
  });

  group('Codex R1 #3: oversized textBox inpainting work-buffer cap', () {
    test('computeInpaintWorkDims caps huge dimensions & pixel budget', () {
      final (workW, workH) = BubbleRoiAnalyzer.computeInpaintWorkDims(
        3000,
        2000,
      );
      expect(workW, lessThanOrEqualTo(BubbleRoiAnalyzer.defaultMaxInpaintDim));
      expect(workH, lessThanOrEqualTo(BubbleRoiAnalyzer.defaultMaxInpaintDim));
      expect(
        workW * workH,
        lessThanOrEqualTo(BubbleRoiAnalyzer.defaultMaxInpaintPixels),
      );
      expect(workW, greaterThan(workH));
    });

    test('oversized textBox stays bounded in patch size while erasing ink', () {
      const size = 900;
      final page = img.Image(width: size, height: size, numChannels: 4);
      img.fill(page, color: img.ColorRgba8(250, 250, 250, 255));
      // Paint a large crisp dark glyph block inside the oversized textBox.
      for (var y = 300; y < 500; y++) {
        for (var x = 420; x < 480; x++) {
          page.setPixel(x, y, img.ColorRgba8(16, 16, 16, 255));
        }
      }

      const textBox = Rect.fromLTRB(
        100 / size,
        100 / size,
        800 / size,
        800 / size,
      );
      const analyzer = BubbleRoiAnalyzer(
        maxInpaintDim: 160,
        maxInpaintPixels: 128 * 128,
      );
      final res = analyzer.analyzeAndPatch(
        sourceImage: page,
        textBox: textBox,
        bubbleBox: textBox,
        generatePatch: true,
      );

      expect(res.field.hasAnalyzedInk, isTrue);
      expect(res.patchPngBytes, isNotNull);
      expect(res.patchRect, isNotNull);

      final patch = img.decodePng(res.patchPngBytes!)!;
      expect(patch.width, lessThanOrEqualTo(160));
      expect(patch.height, lessThanOrEqualTo(160));
      expect(patch.width * patch.height, lessThanOrEqualTo(128 * 128));

      // Normalized patchRect still spans the original oversized textBox.
      expect(res.patchRect!.left, lessThanOrEqualTo(textBox.left));
      expect(res.patchRect!.top, lessThanOrEqualTo(textBox.top));
      expect(res.patchRect!.right, greaterThanOrEqualTo(textBox.right));
      expect(res.patchRect!.bottom, greaterThanOrEqualTo(textBox.bottom));

      // Center of the ink block maps into opaque light background fill in the patch.
      final cx = (patch.width * 0.5).floor();
      final cy = (patch.height * 0.45).floor();
      final centerPx = patch.getPixel(cx, cy);
      expect(centerPx.a.toInt(), equals(255));
      expect(centerPx.r.toInt(), greaterThan(220));
    });
  });

  group('Codex R1 #5: PatchImageLruCache async decode race guards', () {
    test('in-flight decode completing after clear(), retainPages(), or dispose() disposes image and returns null', () async {
      final tempDir = await Directory.systemTemp.createTemp('r1_lru_');
      addTearDown(() => tempDir.delete(recursive: true));
      final store = PatchStore(tempDir.path);
      final patchPath = await store.savePatch(
        gid: '1',
        imageKey: 'k1',
        bubbleId: 'b0',
        pngBytes: Uint8List.fromList([1, 2, 3, 4]),
      );

      // 1. Race with clear()
      {
        final decodeStarted = Completer<void>();
        final decodeGate = Completer<ui.Image>();
        final cache = PatchImageLruCache(
          store: store,
          decoder: (_) async {
            if (!decodeStarted.isCompleted) {
              decodeStarted.complete();
            }
            return decodeGate.future;
          },
        );
        final loadFuture = cache.getOrLoad(1, patchPath);
        await decodeStarted.future;
        cache.clear();

        final decoded = await _makeSolidUiImage(8, 8, Colors.white);
        decodeGate.complete(decoded);
        final res = await loadFuture;

        expect(res, isNull);
        expect(cache.length, equals(0));
        expect(decoded.debugDisposed, isTrue);
      }

      // 2. Race with retainPages() excluding ser
      {
        final decodeStarted = Completer<void>();
        final decodeGate = Completer<ui.Image>();
        final cache = PatchImageLruCache(
          store: store,
          decoder: (_) async {
            if (!decodeStarted.isCompleted) {
              decodeStarted.complete();
            }
            return decodeGate.future;
          },
        );
        final loadFuture = cache.getOrLoad(1, patchPath);
        await decodeStarted.future;
        cache.retainPages({5, 6});

        final decoded = await _makeSolidUiImage(8, 8, Colors.white);
        decodeGate.complete(decoded);
        final res = await loadFuture;

        expect(res, isNull);
        expect(cache.length, equals(0));
        expect(decoded.debugDisposed, isTrue);
      }

      // 3. Race with dispose()
      {
        final decodeStarted = Completer<void>();
        final decodeGate = Completer<ui.Image>();
        final cache = PatchImageLruCache(
          store: store,
          decoder: (_) async {
            if (!decodeStarted.isCompleted) {
              decodeStarted.complete();
            }
            return decodeGate.future;
          },
        );
        final loadFuture = cache.getOrLoad(1, patchPath);
        await decodeStarted.future;
        cache.dispose();

        final decoded = await _makeSolidUiImage(8, 8, Colors.white);
        decodeGate.complete(decoded);
        final res = await loadFuture;

        expect(res, isNull);
        expect(cache.length, equals(0));
        expect(decoded.debugDisposed, isTrue);
        expect(await cache.getOrLoad(1, patchPath), isNull);
      }
    });
  });

  group('Codex R1 #6: _FlutterOrtSession.close() never double-closes native handles', () {
    const ortChannel = MethodChannel('flutter_onnxruntime');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ortChannel, null);
    });

    test(
      'concurrent close() during CPU reopen closes hw-1 once and cpu-2 once',
      () async {
        var createCount = 0;
        final closedIds = <String>[];
        final reopenStarted = Completer<void>();
        final reopenGate = Completer<void>();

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
                  throw PlatformException(
                    code: 'INFERENCE_ERROR',
                    message: 'CoreML failed',
                  );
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

        await reopenStarted.future;
        final closeFuture = session.close();
        reopenGate.complete();

        await runExpectation;
        await closeFuture;

        expect(closedIds.where((id) => id == 'hw-1').length, equals(1));
        expect(closedIds.where((id) => id == 'cpu-2').length, equals(1));
      },
    );

    test('concurrent close() while closing old hw-1 closes hw-1 once and skips cpu-2 creation', () async {
      var createCount = 0;
      final closedIds = <String>[];
      final hwCloseStarted = Completer<void>();
      final hwCloseGate = Completer<void>();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ortChannel, (call) async {
            switch (call.method) {
              case 'getAvailableProviders':
                return <String>['CORE_ML', 'CPU'];
              case 'createSession':
                createCount++;
                return <String, Object?>{
                  'sessionId': 'hw-$createCount',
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
                throw PlatformException(
                  code: 'INFERENCE_ERROR',
                  message: 'CoreML failed',
                );
              case 'closeSession':
                final args = (call.arguments as Map).cast<String, Object?>();
                final sid = args['sessionId'] as String;
                closedIds.add(sid);
                if (sid == 'hw-1' && !hwCloseStarted.isCompleted) {
                  hwCloseStarted.complete();
                  await hwCloseGate.future;
                }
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

      await hwCloseStarted.future;
      final closeFuture = session.close();
      hwCloseGate.complete();

      await runExpectation;
      await closeFuture;

      expect(closedIds, equals(['hw-1']));
      expect(createCount, equals(1));
    });
  });

  group('Codex R1 #7: reject empty translations instead of persisting empty versions', () {
    test('GoogleProvider.parseGtxResponse throws SourceUnavailable on empty output', () {
      expect(
        () => GoogleProvider.parseGtxResponse([[]]),
        throwsA(isA<SourceUnavailable>()),
      );
      expect(
        () => GoogleProvider.parseGtxResponse([
          [
            [null, 'こんにちは'],
          ],
        ]),
        throwsA(isA<SourceUnavailable>()),
      );
      expect(
        () => GoogleProvider.parseGtxResponse([
          [
            ['   ', 'こんにちは'],
          ],
        ]),
        throwsA(isA<SourceUnavailable>()),
      );
    });

    test(
      'GoogleProvider rejects empty translation for non-empty source segment',
      () async {
        final provider = GoogleProvider(
          translateFn: (text, {required from, required to}) async => '   ',
        );
        await expectLater(
          provider
              .translatePage(
                const TranslatePageRequest(
                  gid: '1',
                  ser: 1,
                  from: 'ja',
                  to: 'zh-Hans',
                  segments: [SourceSegment('b0', 'こんにちは', BubbleKind.dialogue)],
                ),
              )
              .toList(),
          throwsA(isA<SourceUnavailable>()),
        );
      },
    );

    test('TranslateScheduler.translateLayer throws and refuses to persist empty translation', () async {
      final tempDir = await Directory.systemTemp.createTemp('r1_empty_');
      addTearDown(() => tempDir.delete(recursive: true));
      final repo = InMemoryLayerRepository();
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        detector: _NoopDetector(),
        ocr: _NoopOcr(),
        repository: repo,
        patchStore: PatchStore(tempDir.path),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final layer = TranslationLayer(
        imageKey: 'empty-check',
        gid: '1',
        ser: 1,
        imageWidth: 320,
        imageHeight: 420,
        sourceLang: 'ja',
        detectorId: 'noop',
        ocrId: 'noop',
        bubbles: const [
          TranslationBubble(
            id: 'b0',
            order: 0,
            kind: BubbleKind.dialogue,
            textBox: Rect.fromLTRB(0.2, 0.2, 0.5, 0.5),
            bubbleBox: Rect.fromLTRB(0.1, 0.1, 0.6, 0.6),
            orientation: TextOrientation.vertical,
            sourceText: 'おはようございます',
            ocrRevision: 1,
          ),
        ],
        results: const {},
        updatedAt: DateTime.utc(2026),
      );
      await repo.saveLayer(layer);

      await expectLater(
        scheduler.translateLayer(
          layer: layer,
          provider: _EmptyReturningProvider(),
          targetLang: 'zh-Hans',
          priority: TranslateScheduler.priorityVisible,
          tag: 'test-empty',
        ),
        throwsA(isA<SourceUnavailable>()),
      );

      final saved = await repo.getLayer('empty-check');
      expect(saved, isNotNull);
      expect(saved!.results, isEmpty);
    });
  });

  group('Codex R1 #8: animated source-switch under glyphs stay in Pass 2', () {
    testWidgets(
      'outgoing `under` glyphs remain visible above a later bubble Pass-1 patch',
      (tester) async {
        final host = FakeImageTranslateHost();
        final fakeController = FakeReaderTranslateController(
          initial: const ReaderTranslateSnapshot(
            available: true,
            enabled: true,
            activeSourceId: 'system',
            currentSers: [1],
            currentProgress: 1.0,
            sources: fakeBuiltinSources,
            modelState: ModelDownloadState(ModelPhase.ready),
          ),
        );
        final bridge = ReaderTranslateBridge(
          host: host,
          controller: fakeController,
        );
        // Note: bridge.dispose() also disposes fakeController.
        addTearDown(bridge.dispose);

        // Two overlapping bubbles: bubble A switches source with bright red
        // outgoing (`under`) glyphs; bubble B follows immediately with an opaque
        // white patch overlapping A's glyph center.
        const bubbleAUnder = BubbleRender(
          bubbleId: 'bA',
          order: 0,
          textBox: Rect.fromLTRB(0.1, 0.1, 0.6, 0.9),
          text: 'M',
          sourceText: '元',
          glyphs: [GlyphPlacement('M', Offset(0.35, 0.72), 0.18)],
          inkArgb: 0xFFFF0000,
          resultKey: 'google:v1:-:zh-Hans',
          version: 0,
          versionCount: 1,
          patchFile: 'a_v2.png',
          patchRect: Rect.fromLTRB(0.1, 0.1, 0.6, 0.9),
        );
        const bubbleANew = BubbleRender(
          bubbleId: 'bA',
          order: 0,
          textBox: Rect.fromLTRB(0.1, 0.1, 0.6, 0.9),
          text: 'N',
          sourceText: '元',
          glyphs: [GlyphPlacement('N', Offset(0.35, 0.25), 0.14)],
          inkArgb: 0xFF1A1A1A,
          resultKey: 'system:v1:-:zh-Hans',
          version: 0,
          versionCount: 1,
          patchFile: 'a_v2.png',
          patchRect: Rect.fromLTRB(0.1, 0.1, 0.6, 0.9),
        );
        const bubbleB = BubbleRender(
          bubbleId: 'bB',
          order: 1,
          textBox: Rect.fromLTRB(0.2, 0.55, 0.8, 0.92),
          text: '',
          sourceText: 'B',
          glyphs: [],
          inkArgb: 0xFF1A1A1A,
          resultKey: 'system:v1:-:zh-Hans',
          version: 0,
          versionCount: 1,
          patchFile: 'b_v2.png',
          patchRect: Rect.fromLTRB(0.2, 0.55, 0.8, 0.92),
        );

        final whitePatch = await tester.runAsync(
          () => _makeSolidUiImage(40, 40, Colors.white),
        );
        final sourceImg = await tester.runAsync(
          () => _makeSolidUiImage(200, 200, Colors.white),
        );
        addTearDown(() {
          sourceImg?.dispose();
          whitePatch?.dispose();
        });

        fakeController.patches[(1, 'b_v2.png')] = whitePatch!;
        bridge.ensurePageWatched(1);
        fakeController.setPage(
          1,
          const PageTranslateState(
            ser: 1,
            phase: PageTranslatePhase.ready,
            progress: 1.0,
            fromCache: true,
            bubbles: [bubbleAUnder, bubbleB],
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );

        // Switch bubble A to new translation so `under` is active.
        fakeController.setPage(
          1,
          const PageTranslateState(
            ser: 1,
            phase: PageTranslatePhase.ready,
            progress: 1.0,
            fromCache: false,
            bubbles: [bubbleANew, bubbleB],
            revision: 1,
          ),
        );
        expect(bridge.animationFor(1, 'bA')?.under?.bubbleId, equals('bA'));

        // Wait ~90ms in real time and pump a frame so bridge's Ticker updates
        // `_clockMs` and animation progress advances to ~0.12 (wipe frontier
        // still near top, `under` blur active, well above 0.005 cutoff).
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 90)),
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          bridge.animationFor(1, 'bA')!.progressAt(bridge.nowMs),
          inOpenClosedRange(0.05, 0.35),
        );

        final bytes = await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          canvas.drawRect(
            const Rect.fromLTWH(0, 0, 200, 200),
            Paint()..color = Colors.white,
          );
          TranslateLayerPainter.paintPage(
            canvas: canvas,
            destinationRect: const Rect.fromLTWH(0, 0, 200, 200),
            sourceImage: sourceImg!,
            ser: 1,
            bridge: bridge,
          );
          final picture = recorder.endRecording();
          final rendered = await picture.toImage(200, 200);
          picture.dispose();
          try {
            final byteData = await rendered.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            return byteData!.buffer.asUint8List();
          } finally {
            rendered.dispose();
          }
        });

        expect(bytes, isNotNull);

        // Look around (0.35 * 200 = 70, 0.72 * 200 = 144) — inside BOTH bubble A's
        // outgoing red glyph AND bubble B's opaque white Pass-1 patch.
        var redDominantPixels = 0;
        for (var y = 124; y <= 164; y++) {
          for (var x = 50; x <= 90; x++) {
            final idx = (y * 200 + x) * 4;
            final r = bytes![idx];
            final g = bytes[idx + 1];
            final b = bytes[idx + 2];
            if (r > 180 && r - b > 40 && r - g > 40) {
              redDominantPixels++;
            }
          }
        }
        expect(
          redDominantPixels,
          greaterThan(10),
          reason: 'Outgoing `under` glyphs must paint in Pass 2 above neighboring bubble B Pass-1 patch',
        );
        // Cancel bridge timers before testWidgets checks for pending timers.
        bridge.dispose();
      },
    );
  });

  group('Codex R1 #9: model download cancel UI across page recreation', () {
    Widget wrapApp(Widget home) {
      return GetCupertinoApp(
        locale: const Locale('zh', 'CN'),
        supportedLocales: L10n.delegate.supportedLocales,
        localizationsDelegates: const [
          L10n.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: home,
      );
    }

    tearDown(Get.reset);

    testWidgets(
      'hides non-functional cancel button when re-entered with external downloading host',
      (tester) async {
        final host = FakeImageTranslateHost();
        host.modelState.value = const ModelDownloadState(
          ModelPhase.downloading,
          received: 1024 * 1024,
          total: 4 * 1024 * 1024,
        );

        await tester.pumpWidget(
          wrapApp(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pump();

        expect(
          find.byKey(const ValueKey('img-tr-inline-cancel-models-btn')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('img-tr-inline-downloading-indicator')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'ImageTranslateService keeps cancel working after leaving and re-entering settings page',
      (tester) async {
        final tempDir = Directory.systemTemp.createTempSync('r1_dl_cancel_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final downloadStarted = Completer<void>();
        CancelToken? observedToken;
        final manager = ModelAssetsManager(
          modelsDir: tempDir.path,
          allowUnverifiedForTest: true,
          specs: const [
            ModelAssetSpec(
              id: 'det',
              filename: 'det.onnx',
              downloadUrl: 'https://example.invalid/det.onnx',
              expectedBytes: 1024,
              sha256: '0000000000000000000000000000000000000000000000000000000000000000',
              license: 'Apache-2.0',
            ),
          ],
          downloader:
              ({
                required String url,
                required String savePath,
                required void Function(int received, int total) onProgress,
                CancelToken? cancel,
              }) async {
                observedToken = cancel;
                onProgress(256, 1024);
                if (!downloadStarted.isCompleted) {
                  downloadStarted.complete();
                }
                final cancelGate = Completer<void>();
                if (cancel is SimpleCancelToken) {
                  cancel.addListener(() {
                    if (!cancelGate.isCompleted) {
                      cancelGate.complete();
                    }
                  });
                }
                await cancelGate.future;
                throw const TranslateCancelled();
              },
        );

        final repo = InMemoryLayerRepository();
        // Use a non-existent subdir so `cacheUsage()` returns 0 synchronously
        // without blocking fakeAsync on real directory listing I/O.
        final patchStore = PatchStore('${tempDir.path}/patches');
        final secretStore = InMemorySecretStore();
        final nativeBridge = _NoopNativeBridge();
        final service = ImageTranslateService(
          settingsStore: InMemorySettingsStore(),
          secretStore: secretStore,
          repository: repo,
          patchStore: patchStore,
          modelAssets: manager,
          nativeBridge: nativeBridge,
          deviceCondition: _FixedDeviceCondition(),
          registry: ProviderRegistry(
            nativeBridge: nativeBridge,
            secretStore: secretStore,
          ),
          scheduler: TranslateScheduler(
            lanes: TranslateLanePool(),
            detector: _NoopDetector(),
            ocr: _NoopOcr(),
            repository: repo,
            patchStore: patchStore,
            layoutRunner: const LayoutIsolateRunner(useIsolate: false),
          ),
        );

        await tester.pumpWidget(
          wrapApp(
            ImageTranslateSettingPage(
              key: const ValueKey('page-1'),
              hostOverride: service,
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        // Start download on page instance #1.
        await tester.tap(
          find.byKey(const ValueKey('img-tr-inline-download-models-btn')),
        );
        await tester.runAsync(() => downloadStarted.future);
        await tester.pump();
        expect(service.canCancelModelDownload, isTrue);

        // Leave settings page and re-enter with a brand-new page state instance.
        await tester.pumpWidget(wrapApp(const SizedBox.shrink()));
        await tester.pump();
        await tester.pumpWidget(
          wrapApp(
            ImageTranslateSettingPage(
              key: const ValueKey('page-2'),
              hostOverride: service,
            ),
          ),
        );
        await tester.pump();

        // Cancel button is STILL visible & functional on the recreated page.
        final cancelBtn = find.byKey(
          const ValueKey('img-tr-inline-cancel-models-btn'),
        );
        expect(cancelBtn, findsOneWidget);
        await tester.tap(cancelBtn);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();

        expect(observedToken?.isCancelled, isTrue);
        expect(service.canCancelModelDownload, isFalse);
      },
    );

    testWidgets(
      'Codex R2 #5: secondary models page swallows TranslateCancelled without unhandled async error',
      (tester) async {
        final tempDir = Directory.systemTemp.createTempSync('r2_subpage_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final downloadStarted = Completer<void>();
        CancelToken? observedToken;
        final manager = ModelAssetsManager(
          modelsDir: tempDir.path,
          allowUnverifiedForTest: true,
          specs: const [
            ModelAssetSpec(
              id: 'det',
              filename: 'det.onnx',
              downloadUrl: 'https://example.invalid/det.onnx',
              expectedBytes: 1024,
              sha256: '0000000000000000000000000000000000000000000000000000000000000000',
              license: 'Apache-2.0',
            ),
          ],
          downloader:
              ({
                required String url,
                required String savePath,
                required void Function(int received, int total) onProgress,
                CancelToken? cancel,
              }) async {
                observedToken = cancel;
                onProgress(128, 1024);
                if (!downloadStarted.isCompleted) {
                  downloadStarted.complete();
                }
                final cancelGate = Completer<void>();
                if (cancel is SimpleCancelToken) {
                  cancel.addListener(() {
                    if (!cancelGate.isCompleted) {
                      cancelGate.complete();
                    }
                  });
                }
                await cancelGate.future;
                throw const TranslateCancelled();
              },
        );

        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');
        final secretStore = InMemorySecretStore();
        final nativeBridge = _NoopNativeBridge();
        final service = ImageTranslateService(
          settingsStore: InMemorySettingsStore(),
          secretStore: secretStore,
          repository: repo,
          patchStore: patchStore,
          modelAssets: manager,
          nativeBridge: nativeBridge,
          deviceCondition: _FixedDeviceCondition(),
          registry: ProviderRegistry(
            nativeBridge: nativeBridge,
            secretStore: secretStore,
          ),
          scheduler: TranslateScheduler(
            lanes: TranslateLanePool(),
            detector: _NoopDetector(),
            ocr: _NoopOcr(),
            repository: repo,
            patchStore: patchStore,
            layoutRunner: const LayoutIsolateRunner(useIsolate: false),
          ),
        );

        await tester.pumpWidget(
          wrapApp(ImageTranslateSettingPage(hostOverride: service)),
        );
        await tester.pump();
        await tester.pump();

        // Navigate into secondary _TranslateModelsPage and tap Download.
        await tester.tap(find.byKey(const ValueKey('img-tr-models-row')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await tester.tap(
          find.byKey(const ValueKey('img-tr-download-models-btn')),
        );
        await tester.runAsync(() => downloadStarted.future);
        await tester.pump();

        // Cancel from outside (as if cancelled from main settings page).
        service.cancelModelDownload();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();

        expect(observedToken?.isCancelled, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Codex R2 #3: ORT close() after failed CPU reopen never double-closes old handle', () {
    const ortChannel = MethodChannel('flutter_onnxruntime');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ortChannel, null);
    });

    test('old hw-1 session is closed exactly once when CPU recreate throws and close() follows', () async {
      var createCount = 0;
      final closedIds = <String>[];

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
                throw PlatformException(
                  code: 'CPU_INIT_FAILED',
                  message: 'CPU recreate failed',
                );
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
                throw PlatformException(
                  code: 'INFERENCE_ERROR',
                  message: 'CoreML failed',
                );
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

      await expectLater(
        session.run({
          'x': OrtTensor.float32(Float32List.fromList([1.0]), const [1]),
        }),
        throwsA(isA<PlatformException>()),
      );

      await session.close();
      expect(closedIds, equals(['hw-1']));
    });
  });

  group(
    'Codex R2 #4: legacy empty cached translations are treated as stale',
    () {
      test('staleBubbleIdsFor flags empty/whitespace translations for non-empty source while honoring manual pin edits', () {
        const resultKey = 'google:v1:-:zh-Hans';
        final layer = TranslationLayer(
          imageKey: 'legacy-empty',
          gid: '1',
          ser: 1,
          imageWidth: 400,
          imageHeight: 600,
          sourceLang: 'ja',
          detectorId: 'det',
          ocrId: 'ocr',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.1, 0.1, 0.3, 0.3),
              orientation: TextOrientation.vertical,
              sourceText: 'こんにちは',
              ocrRevision: 1,
            ),
            TranslationBubble(
              id: 'b1',
              order: 1,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.4, 0.1, 0.6, 0.3),
              orientation: TextOrientation.vertical,
              sourceText: 'さようなら',
              ocrRevision: 1,
            ),
            TranslationBubble(
              id: 'b2',
              order: 2,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.7, 0.1, 0.9, 0.3),
              orientation: TextOrientation.vertical,
              sourceText: '手修正',
              ocrRevision: 1,
            ),
            TranslationBubble(
              id: 'b3',
              order: 3,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.1, 0.5, 0.3, 0.7),
              orientation: TextOrientation.vertical,
              sourceText: '正常',
              ocrRevision: 1,
            ),
          ],
          results: {
            resultKey: TranslationSourceResult(
              resultKey: resultKey,
              sourceId: 'google',
              current: 0,
              versions: [
                TranslationVersion(
                  texts: const {'b0': '', 'b1': '   ', 'b2': '', 'b3': '正常译文'},
                  createdAt: DateTime.utc(2026),
                  ocrRevisions: const {'b0': 1, 'b1': 1, 'b2': 1, 'b3': 1},
                ),
              ],
            ),
          },
          pins: const {'b2': BubblePin(bubbleId: 'b2', editedText: '')},
          updatedAt: DateTime.utc(2026),
        );

        expect(staleBubbleIdsFor(layer, resultKey), equals(['b0', 'b1']));
        expect(
          resolveFreshBubbleText(layer, layer.bubbles[0], resultKey),
          isNull,
        );
        expect(
          resolveFreshBubbleText(layer, layer.bubbles[1], resultKey),
          isNull,
        );
        expect(
          resolveFreshBubbleText(layer, layer.bubbles[2], resultKey),
          equals(''),
        );
        expect(
          resolveFreshBubbleText(layer, layer.bubbles[3], resultKey),
          equals('正常译文'),
        );
      });
    },
  );

  group(
    'Codex R2 #6: no-bubbleBox ellipse fallback uses full-resolution em margin',
    () {
      test('downscaled oversized textBox without bubbleBox matches unscaled fallback contour extent', () {
        const size = 600;
        final page = img.Image(width: size, height: size, numChannels: 4);
        // Uniform white page forces flood leak -> ellipse fallback path with bubbleBox == null.
        img.fill(page, color: img.ColorRgba8(252, 252, 252, 255));
        // Draw tall strokes so estimated emPx is large (~60px in full-res).
        for (final colX in [240, 320]) {
          for (var row = 0; row < 3; row++) {
            final topY = 180 + row * 80;
            for (var dy = 0; dy < 56; dy++) {
              for (var dx = -12; dx <= 12; dx++) {
                if (dy < 8 || dy > 48 || dx.abs() < 5) {
                  page.setPixel(
                    colX + dx,
                    topY + dy,
                    img.ColorRgba8(16, 16, 16, 255),
                  );
                }
              }
            }
          }
        }

        const textBox = Rect.fromLTRB(
          150 / size,
          150 / size,
          450 / size,
          450 / size,
        );
        const unscaled = BubbleRoiAnalyzer(
          maxInpaintDim: 600,
          maxInpaintPixels: 600 * 600,
        );
        const downscaled = BubbleRoiAnalyzer(
          maxInpaintDim: 100,
          maxInpaintPixels: 100 * 100,
        );

        final fullRes = unscaled.analyzeAndPatch(
          sourceImage: page,
          textBox: textBox,
          bubbleBox: null,
          generatePatch: false,
        );
        final cappedRes = downscaled.analyzeAndPatch(
          sourceImage: page,
          textBox: textBox,
          bubbleBox: null,
          generatePatch: false,
        );

        expect(fullRes.field.usedEllipseFallback, isTrue);
        expect(cappedRes.field.usedEllipseFallback, isTrue);

        // Compare horizontal span at the vertical midpoint of the contour grid.
        double normSpanAtMid(BubbleContourField field) {
          final midY = field.height ~/ 2;
          var minX = field.width;
          var maxX = -1;
          for (var x = 0; x < field.width; x++) {
            if (field.chamfer[midY * field.width + x] > 0) {
              if (x < minX) {
                minX = x;
              }
              if (x > maxX) {
                maxX = x;
              }
            }
          }
          return (maxX - minX + 1) / field.width * field.roiNorm.width;
        }

        final spanFull = normSpanAtMid(fullRes.field);
        final spanCapped = normSpanAtMid(cappedRes.field);
        expect((spanCapped - spanFull).abs(), lessThan(0.03));
      });
    },
  );

  group('Codex R2 #7: cancel during SHA-256 verification deletes .part and skips rename', () {
    test('cancelling while verifying prevents committing target file and cleans up .part', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'r2_verify_cancel_',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      // Standard NIST SHA-256 for ASCII "abc".
      const abcSha256 =
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
      final cancel = SimpleCancelToken();

      final manager = ModelAssetsManager(
        modelsDir: tempDir.path,
        allowUnverifiedForTest: false,
        specs: const [
          ModelAssetSpec(
            id: 'det',
            filename: 'det.onnx',
            downloadUrl: 'https://example.invalid/det.onnx',
            expectedBytes: 3,
            sha256: abcSha256,
            license: 'Apache-2.0',
          ),
        ],
        downloader:
            ({
              required String url,
              required String savePath,
              required void Function(int received, int total) onProgress,
              CancelToken? cancel,
            }) async {
              await File(savePath).writeAsBytes(const [0x61, 0x62, 0x63]);
              onProgress(3, 3);
            },
      );

      // Cancel immediately when ModelAssetsManager transitions into `verifying`
      // (while verifySha256 is running on the .part file, before rename).
      void onStateChange() {
        if (manager.state.value.phase == ModelPhase.verifying) {
          cancel.cancel();
        }
      }

      manager.state.addListener(onStateChange);
      addTearDown(() => manager.state.removeListener(onStateChange));

      await expectLater(
        manager.downloadAll(cancel: cancel),
        throwsA(isA<TranslateCancelled>()),
      );

      expect(File('${tempDir.path}/det.onnx').existsSync(), isFalse);
      expect(File('${tempDir.path}/det.onnx.part').existsSync(), isFalse);
      expect(manager.state.value.phase, equals(ModelPhase.notDownloaded));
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

class _EmptyReturningProvider implements TranslateProvider {
  @override
  TranslateSourceConfig get config => const TranslateSourceConfig(
    id: 'empty-mock',
    kind: TranslateSourceKind.google,
    displayName: 'EmptyMock',
    builtin: true,
    cost: TranslateCostTier.free,
  );

  @override
  ResultKey resultKeyFor(String to) => 'empty-mock:v1:-:$to';

  @override
  Future<TranslateAvailability> availability({
    required String from,
    required String to,
  }) async => const TranslateAvailability(TranslateAvailabilityStatus.ready);

  @override
  Future<double?> estimateCostCny(TranslatePageRequest req) async => 0.0;

  @override
  Stream<TranslateChunk> translatePage(
    TranslatePageRequest req, {
    CancelToken? cancel,
  }) async* {
    for (final seg in req.segments) {
      yield TranslateChunk(seg.bubbleId, '   ');
    }
  }
}

class _NoopNativeBridge implements NativeTranslateBridge {
  @override
  Future<bool> isSupported() async => false;

  @override
  Future<TranslateAvailability> availability(String from, String to) async =>
      const TranslateAvailability(TranslateAvailabilityStatus.unavailable);

  @override
  Future<bool> requestLanguagePack(String from, String to) async => false;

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
    return const [];
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _FixedDeviceCondition implements DeviceConditionProbe {
  @override
  DeviceCondition get current =>
      const DeviceCondition(DeviceThermal.nominal, false, true, false);

  @override
  Stream<DeviceCondition> get changes => const Stream.empty();

  @override
  Future<void> excludeFromBackup(String directoryPath) async {}
}
