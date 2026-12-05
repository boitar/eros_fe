import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart' as dio;
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/image_view/translate/view_ext_reader_image_source.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_preview.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/translate/engine/ort_session_port.dart';
import 'package:eros_fe/translate/layout/chamfer_field.dart';
import 'package:eros_fe/translate/layout/contour_typesetter.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
import 'package:eros_fe/translate/layout/layout_models.dart';
import 'package:eros_fe/translate/native/device_condition_probe.dart';
import 'package:eros_fe/translate/providers/google_provider.dart';
import 'package:eros_fe/translate/providers/provider_registry.dart';
import 'package:eros_fe/translate/scheduler/lane_pool.dart';
import 'package:eros_fe/translate/scheduler/translate_scheduler.dart';
import 'package:eros_fe/translate/service/image_translate_service.dart';
import 'package:eros_fe/translate/service/reader_translate_controller_impl.dart';
import 'package:eros_fe/translate/store/layer_repository.dart';
import 'package:eros_fe/translate/store/patch_store.dart';
import 'package:eros_fe/translate/store/secret_store.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart' as fort;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'fakes/fake_image_translate_host.dart';

final Uint8List _validPng = Uint8List.fromList(
  img.encodePng(
    img.Image(width: 16, height: 16)..clear(img.ColorRgb8(255, 255, 255)),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('1. Language normalization & OCR script inference', () {
    test('normalizes localized CJK/EN names and drops sentinel metadata', () {
      expect(normalizeTranslateLanguageTag('Japanese'), 'ja');
      expect(normalizeTranslateLanguageTag('日语'), 'ja');
      expect(normalizeTranslateLanguageTag('日本語'), 'ja');
      expect(normalizeTranslateLanguageTag('English TR'), 'en');
      expect(normalizeTranslateLanguageTag('简体中文'), 'zh-Hans');
      expect(normalizeTranslateLanguageTag('繁體中文'), 'zh-Hant');
      expect(normalizeTranslateLanguageTag('한국어'), 'ko');

      for (final sentinel in const [
        '',
        'N/A',
        'other',
        'speechless',
        'translated',
        'rewritten',
        'auto',
        'und',
      ]) {
        expect(
          normalizeTranslateLanguageTag(sentinel),
          isNull,
          reason: 'Expected null for "$sentinel"',
        );
        expect(normalizeGalleryLanguageTag(sentinel), isNull);
      }
    });

    test('infers ja/ko/en from OCR text scripts with ja fallback', () {
      expect(inferSourceLanguageFromTexts(['ところが交通事故の場合は']), 'ja');
      expect(inferSourceLanguageFromTexts(['안녕하세요 반갑습니다']), 'ko');
      expect(inferSourceLanguageFromTexts(['Hello there, how are you?']), 'en');
      expect(inferSourceLanguageFromTexts(['...']), 'ja');
    });
  });

  group('2. GoogleProvider client=gtx, batch fallback & error detail', () {
    test('uses client=gtx GET for short text and POST for long text, concatenates jsonData[0]', () async {
      final recorded = <dio.RequestOptions>[];
      final client = dio.Dio();
      client.httpClientAdapter = _MockDioAdapter((options) async {
        recorded.add(options);
        return dio.ResponseBody.fromString(
          jsonEncode([
            [
              ['今天天气', '今日はいい'],
              ['真不错。', '天気ですね'],
            ],
            null,
            'ja',
          ]),
          200,
        );
      });

      final provider = GoogleProvider(httpClient: client);
      final chunks = await provider
          .translatePage(
            const TranslatePageRequest(
              gid: 'g1',
              ser: 1,
              from: '日语',
              to: 'zh-Hans',
              segments: [
                SourceSegment('b0', '今日はいい天気ですね', BubbleKind.dialogue),
              ],
            ),
          )
          .toList();

      expect(chunks, hasLength(1));
      expect(chunks.first.text, '今天天气真不错。');
      expect(recorded.single.method, 'GET');
      expect(recorded.single.queryParameters['client'], 'gtx');
      expect(recorded.single.queryParameters['sl'], 'ja');
      expect(recorded.single.queryParameters['tl'], 'zh-cn');

      // Long text (> 1200 UTF-8 bytes) switches to POST form-urlencoded.
      final longText = '今日はいい天気ですね。' * 80;
      await provider
          .translatePage(
            TranslatePageRequest(
              gid: 'g1',
              ser: 2,
              from: 'speechless',
              to: 'zh-Hans',
              segments: [SourceSegment('b0', longText, BubbleKind.dialogue)],
            ),
          )
          .toList();
      expect(recorded.last.method, 'POST');
      expect(recorded.last.queryParameters['client'], 'gtx');
      expect(recorded.last.queryParameters['sl'], 'auto');
    });

    test('handles fullwidth bracket delimiter rewrite and falls back per-segment on batch error', () async {
      var calls = 0;
      final provider = GoogleProvider(
        translateFn: (text, {required from, required to}) async {
          calls++;
          if (text.contains('EROS_SEG')) {
            return '第一句\n《《《 EROS_SEG 》》》\n第二句';
          }
          return 'single:$text';
        },
      );
      final res = await provider
          .translatePage(
            const TranslatePageRequest(
              gid: 'g1',
              ser: 1,
              from: 'N/A',
              to: 'zh-Hans',
              segments: [
                SourceSegment('b0', 'A', BubbleKind.dialogue),
                SourceSegment('b1', 'B', BubbleKind.dialogue),
              ],
            ),
          )
          .toList();
      expect(calls, 1);
      expect(res.map((c) => c.text).toList(), ['第一句', '第二句']);

      // Batch throws HTTP 500 -> smoothly falls back to per-segment.
      var segCalls = 0;
      final fallbackProvider = GoogleProvider(
        translateFn: (text, {required from, required to}) async {
          if (text.contains('EROS_SEG')) {
            throw Exception('HTTP 500 batch too large');
          }
          segCalls++;
          return 'ok:$text';
        },
      );
      final res2 = await fallbackProvider
          .translatePage(
            const TranslatePageRequest(
              gid: 'g1',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [
                SourceSegment('b0', 'A', BubbleKind.dialogue),
                SourceSegment('b1', 'B', BubbleKind.dialogue),
              ],
            ),
          )
          .toList();
      expect(segCalls, 2);
      expect(res2.map((c) => c.text).toList(), ['ok:A', 'ok:B']);
    });

    test('preserves HTTP 403 / 429 readable failure reasons', () async {
      final client403 = dio.Dio()
        ..httpClientAdapter = _MockDioAdapter(
          (options) async => dio.ResponseBody.fromString('Forbidden', 403),
        );
      final p403 = GoogleProvider(httpClient: client403);
      await expectLater(
        p403
            .translatePage(
              const TranslatePageRequest(
                gid: 'g1',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', 'テスト', BubbleKind.dialogue)],
              ),
            )
            .toList(),
        throwsA(
          isA<NetworkFailed>().having(
            (e) => e.reason,
            'reason',
            contains('403'),
          ),
        ),
      );

      final client429 = dio.Dio()
        ..httpClientAdapter = _MockDioAdapter(
          (options) async =>
              dio.ResponseBody.fromString('Too Many Requests', 429),
        );
      final p429 = GoogleProvider(httpClient: client429);
      await expectLater(
        p429
            .translatePage(
              const TranslatePageRequest(
                gid: 'g1',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', 'テスト', BubbleKind.dialogue)],
              ),
            )
            .toList(),
        throwsA(
          isA<RateLimited>().having((e) => e.reason, 'reason', contains('429')),
        ),
      );
    });
  });

  group('3. FlutterOnnxRuntimePort CoreML -> CPU fallback', () {
    const ortChannel = MethodChannel('flutter_onnxruntime');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ortChannel, null);
    });

    test('dynamic int8 models select pure CPU by default; hardware EP open failure falls back to CPU', () async {
      final createCalls = <List<Object?>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ortChannel, (call) async {
            switch (call.method) {
              case 'getAvailableProviders':
                return <String>['CORE_ML', 'CPU'];
              case 'createSession':
                final args = (call.arguments as Map).cast<String, Object?>();
                final opts =
                    (args['sessionOptions'] as Map?)?.cast<String, Object?>() ??
                    {};
                final providers =
                    (opts['providers'] as List?)?.cast<Object?>() ?? const [];
                createCalls.add(providers);
                if (providers.contains('CORE_ML')) {
                  throw PlatformException(
                    code: 'SESSION_CREATION_FAILED',
                    message: 'CoreML Espresso exception',
                  );
                }
                return <String, Object?>{
                  'sessionId': 'cpu-sess-${createCalls.length}',
                  'inputNames': <String>['images'],
                  'outputNames': <String>['boxes'],
                };
              case 'closeSession':
                return null;
            }
            return null;
          });

      final port = FlutterOnnxRuntimePort();
      // 1) int8 model directly picks CPU without touching CoreML.
      final s1 = await port.openSession('/models/detector-v4-s_int8.onnx');
      expect(createCalls.last, ['CPU']);
      await s1.close();

      // 2) Explicit [CORE_ML, CPU] fails on CoreML -> falls back to [CPU].
      final hwPort = FlutterOnnxRuntimePort(
        preferredProviders: const [
          fort.OrtProvider.CORE_ML,
          fort.OrtProvider.CPU,
        ],
      );
      final s2 = await hwPort.openSession('/models/fp16_model.onnx');
      expect(createCalls.length, 3);
      expect(createCalls[1], ['CORE_ML', 'CPU']);
      expect(createCalls[2], ['CPU']);
      await s2.close();
    });

    test('first-run hardware EP inference error recreates CPU session and retries once', () async {
      final createProviders = <List<Object?>>[];
      var runCount = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ortChannel, (call) async {
            switch (call.method) {
              case 'getAvailableProviders':
                return <String>['CORE_ML', 'CPU'];
              case 'createSession':
                final args = (call.arguments as Map).cast<String, Object?>();
                final opts =
                    (args['sessionOptions'] as Map?)?.cast<String, Object?>() ??
                    {};
                final providers =
                    (opts['providers'] as List?)?.cast<Object?>() ?? const [];
                createProviders.add(providers);
                return <String, Object?>{
                  'sessionId': 'sess-${createProviders.length}',
                  'inputNames': <String>['x'],
                  'outputNames': <String>['y'],
                };
              case 'createOrtValue':
                return <String, Object?>{
                  'valueId': 'val-in',
                  'dataType': 'float32',
                  'shape': <int>[1],
                };
              case 'runInference':
                runCount++;
                if (runCount == 1) {
                  throw PlatformException(
                    code: 'INFERENCE_ERROR',
                    message: 'CoreML execution failed',
                  );
                }
                return <String, Object?>{
                  'y': <Object?>[
                    'val-out',
                    'float32',
                    <int>[1],
                  ],
                };
              case 'getOrtValueData':
                return <String, Object?>{
                  'data': <double>[42.0],
                  'shape': <int>[1],
                };
              case 'releaseOrtValue':
              case 'closeSession':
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
      final session = await port.openSession('/models/fp16_model.onnx');
      final out = await session.run({
        'x': OrtTensor.float32(Float32List.fromList([1.0]), const [1]),
      });

      expect(runCount, 2);
      expect(createProviders, [
        ['CORE_ML', 'CPU'],
        ['CPU'],
      ]);
      expect(out['y']!.asFloat32.single, closeTo(42.0, 1e-5));
      await session.close();
    });
  });

  group('4. Decode failure, model-not-ready guard & error notice separation', () {
    test('empty/corrupt image bytes throw LocalRecognitionFailed and never pollute cache', () async {
      final tempDir = await Directory.systemTemp.createTemp('decode_fail');
      addTearDown(() => tempDir.delete(recursive: true));
      final repo = InMemoryLayerRepository();
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: PatchStore('${tempDir.path}/patches'),
        detector: _NeverCalledDetector(),
        ocr: _NeverCalledOcr(),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      addTearDown(scheduler.lanes.dispose);

      await expectLater(
        scheduler.ensureDetectedLayer(
          gid: 'g1',
          imageRef: TranslateImageRef(
            ser: 1,
            imageKey: 'eh:badbytes00',
            loadBytes: () async => Uint8List.fromList([0, 1, 2, 3, 4]),
          ),
          sourceLang: '',
          priority: 0,
          tag: 'test',
        ),
        throwsA(isA<LocalRecognitionFailed>()),
      );
      expect(await repo.getLayer('eh:badbytes00'), isNull);
    });

    test('model not ready keeps ModelDownloadRequired without calling detector, and auto-resumes when ready', () async {
      final tempDir = await Directory.systemTemp.createTemp('model_guard');
      addTearDown(() => tempDir.delete(recursive: true));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final detector = _CountingDetector();
      final ocr = _FixedOcr();
      final condition = FakeDeviceConditionProbe();
      addTearDown(condition.dispose);

      final modelState = ValueNotifier<ModelDownloadState>(
        const ModelDownloadState(ModelPhase.notDownloaded),
      );
      addTearDown(modelState.dispose);
      final settings = ValueNotifier<ImageTranslateSettings>(
        const ImageTranslateSettings(),
      );
      addTearDown(settings.dispose);

      final bridge = _OkNativeBridge();
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'g-model',
          galleryLanguage: 'N/A',
          images: _SinglePngImages(_validPng),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: bridge,
          secretStore: InMemorySecretStore(),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: detector,
          ocr: ocr,
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        ),
        deviceCondition: condition,
        shouldShowButton: true,
        modelExpectedBytes: 127 * 1024 * 1024,
        requireModelsReadyOnDevice: true,
      );
      addTearDown(controller.dispose);

      await controller.setEnabled(true, sourceId: 'system');
      await Future<void>.delayed(const Duration(milliseconds: 60));

      // Must keep ModelDownloadRequired and NEVER invoke detector or SuggestSwitchSource.
      expect(detector.calls, 0);
      expect(controller.snapshot.value.notice, isA<ModelDownloadRequired>());

      // Once models become ready, controller automatically resumes translation.
      modelState.value = const ModelDownloadState(
        ModelPhase.ready,
        received: 100,
        total: 100,
      );
      for (var i = 0; i < 20; i++) {
        if (controller.page(1).value.phase == PageTranslatePhase.ready) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }

      expect(detector.calls, 1);
      expect(controller.page(1).value.phase, PageTranslatePhase.ready);
      expect(
        controller.snapshot.value.notice,
        isNot(isA<ModelDownloadRequired>()),
      );
      // Gallery metadata was "N/A" -> OCR Japanese text inferred sourceLang == 'ja'.
      final savedLayer = await repo.getLayer('eh:a1b2c3d4e5');
      expect(savedLayer?.sourceLang, 'ja');
    });

    test('local recognition failure emits TranslateErrorNotice and never suggests switching source', () async {
      final tempDir = await Directory.systemTemp.createTemp('recog_err');
      addTearDown(() => tempDir.delete(recursive: true));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final condition = FakeDeviceConditionProbe();
      addTearDown(condition.dispose);
      final modelState = ValueNotifier<ModelDownloadState>(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);
      final settings = ValueNotifier<ImageTranslateSettings>(
        const ImageTranslateSettings(),
      );
      addTearDown(settings.dispose);

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'g-err',
          galleryLanguage: 'Japanese',
          images: _SinglePngImages(_validPng),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _OkNativeBridge(),
          secretStore: InMemorySecretStore(),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _ThrowingDetector(),
          ocr: _FixedOcr(),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        ),
        deviceCondition: condition,
        shouldShowButton: true,
        modelExpectedBytes: 127 * 1024 * 1024,
        requireModelsReadyOnDevice: true,
      );
      addTearDown(controller.dispose);

      await controller.setEnabled(true, sourceId: 'system');
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final notice = controller.snapshot.value.notice;
      expect(notice, isA<TranslateErrorNotice>());
      final errNotice = notice! as TranslateErrorNotice;
      expect(errNotice.isLocalRecognition, isTrue);
      expect(errNotice.reason, contains('ORT boom'));
    });
  });

  group('5. Typesetting zero-overlap, zero-overflow & preview policy updates', () {
    test('preview & portrait bubbles have 0 glyph overlap and 0 ellipse overflow across all policies', () {
      const analyzer = BubbleRoiAnalyzer();
      const typesetter = ContourTypesetter();

      final scenarios = <({int w, int h, List<BubbleLayoutInput> bubbles})>[
        (
          w: ImageTranslateService.previewCanvasWidth,
          h: ImageTranslateService.previewCanvasHeight,
          bubbles: const [
            BubbleLayoutInput(
              bubbleId: 'preview-0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: ImageTranslateService.previewOvalTextRect,
              bubbleBox: ImageTranslateService.previewOvalBubbleRect,
              orientation: TextOrientation.vertical,
              sourceText: '今日もいい天気だね！',
              translatedText: '今天天气真不错呢！',
            ),
            BubbleLayoutInput(
              bubbleId: 'preview-1',
              order: 1,
              kind: BubbleKind.narration,
              textBox: ImageTranslateService.previewNarrationTextRect,
              bubbleBox: ImageTranslateService.previewNarrationRect,
              orientation: TextOrientation.horizontal,
              sourceText: '放課後の教室にて',
              translatedText: '放学后的教室里',
            ),
          ],
        ),
        (
          w: 800,
          h: 1200,
          bubbles: const [
            BubbleLayoutInput(
              bubbleId: 'portrait-0',
              order: 0,
              kind: BubbleKind.dialogue,
              textBox: Rect.fromLTRB(0.55, 0.14, 0.85, 0.46),
              bubbleBox: Rect.fromLTRB(0.50, 0.10, 0.90, 0.50),
              orientation: TextOrientation.vertical,
              sourceText: 'ところが交通事故の場合はちょっと違う',
              translatedText: '然而发生交通事故时情况就有点不同了！',
            ),
          ],
        ),
      ];

      for (final sc in scenarios) {
        for (final sizePolicy in FontSizePolicy.values) {
          for (final hPolicy in HorizontalTextPolicy.values) {
            final outputs = LayoutIsolateRunner.computePageLayoutSync(
              PageLayoutInput(
                imageWidth: sc.w,
                imageHeight: sc.h,
                bubbles: sc.bubbles,
                fontSizePolicy: sizePolicy,
                horizontalPolicy: hPolicy,
                generatePatches: false,
              ),
            );
            for (var bi = 0; bi < outputs.length; bi++) {
              final out = outputs[bi];
              final b = sc.bubbles[bi];
              expect(out.glyphs, isNotEmpty);
              final field = analyzer.buildSyntheticContour(
                textBox: b.textBox,
                bubbleBox: b.bubbleBox,
                imageWidth: sc.w,
                imageHeight: sc.h,
              );
              // Check every glyph strictly inside the ellipse contour AND
              // strictly non-overlapping in pixel space (using imageHeight for fontSize).
              final pixelRects = <Rect>[];
              for (final g in out.glyphs) {
                final fontPx = g.fontSize * sc.h;
                final cx = g.center.dx * sc.w;
                final cy = g.center.dy * sc.h;
                final r = Rect.fromCenter(
                  center: Offset(cx, cy),
                  width: fontPx * 0.92,
                  height: fontPx * 0.92,
                );
                for (final prev in pixelRects) {
                  expect(
                    prev.overlaps(r),
                    isFalse,
                    reason:
                        'Glyph overlap in ${b.bubbleId} (${sc.w}x${sc.h}, $sizePolicy, $hPolicy): $prev vs $r',
                  );
                }
                pixelRects.add(r);

                final aspect = sc.w / sc.h;
                final halfW = (g.fontSize / aspect) * 0.5;
                final halfH = g.fontSize * 0.5;
                expect(
                  field.containsNormBox(g.center.dx, g.center.dy, halfW, halfH),
                  isTrue,
                  reason:
                      'Glyph "${g.char}" out of contour in ${b.bubbleId} (${sc.w}x${sc.h}, $sizePolicy, $hPolicy)',
                );
              }
              expect(
                typesetter.resolveOrientation(b.orientation, hPolicy),
                isNotNull,
              );
            }
          }
        }
      }
    });

    testWidgets(
      'ImageTranslatePreviewCard refreshes on fontSizePolicy and horizontalPolicy change',
      (tester) async {
        final host = _CountingPreviewHost();
        addTearDown(host.dispose);

        Widget buildCard(FontSizePolicy fs, HorizontalTextPolicy hp) =>
            CupertinoApp(
              locale: const Locale('zh', 'CN'),
              supportedLocales: L10n.delegate.supportedLocales,
              localizationsDelegates: const [
                L10n.delegate,
                GlobalCupertinoLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
              ],
              home: CupertinoPageScaffold(
                child: Center(
                  child: ImageTranslatePreviewCard(
                    host: host,
                    fontFamily: 'system',
                    sourceId: 'google',
                    sourceDisplayName: '谷歌翻译',
                    fontLabel: '跟随系统',
                    fontSizePolicy: fs,
                    horizontalPolicy: hp,
                  ),
                ),
              ),
            );

        await tester.pumpWidget(
          buildCard(
            FontSizePolicy.perBubble,
            HorizontalTextPolicy.followSource,
          ),
        );
        await tester.pumpAndSettle();
        expect(host.previewCalls, 1);

        await tester.pumpWidget(
          buildCard(
            FontSizePolicy.unifyPage,
            HorizontalTextPolicy.followSource,
          ),
        );
        await tester.pumpAndSettle();
        expect(host.previewCalls, 2);

        await tester.pumpWidget(
          buildCard(
            FontSizePolicy.unifyPage,
            HorizontalTextPolicy.alwaysHorizontal,
          ),
        );
        await tester.pumpAndSettle();
        expect(host.previewCalls, 3);
      },
    );
  });

  group('6. Settings page hierarchy & built-in source test translation', () {
    testWidgets(
      'Models section is elevated right below master switch and Google/System have Test Translation',
      (tester) async {
        final host = FakeImageTranslateHost(
          sourceTestResult: const SourceTestResult(
            ok: true,
            sample: '今日はいい天気ですね',
            translated: '今天天气很好',
            latency: Duration(milliseconds: 120),
          ),
        );
        addTearDown(host.dispose);

        await tester.pumpWidget(
          CupertinoApp(
            locale: const Locale('zh', 'CN'),
            supportedLocales: L10n.delegate.supportedLocales,
            localizationsDelegates: const [
              L10n.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            home: ImageTranslateSettingPage(hostOverride: host),
          ),
        );
        await tester.pumpAndSettle();

        final switchRect = tester.getRect(
          find.byKey(const ValueKey<String>('img-tr-show-button-switch')),
        );
        final modelsRect = tester.getRect(
          find.byKey(const ValueKey<String>('img-tr-models-row')),
        );
        final sourceRect = tester.getRect(
          find.byKey(const ValueKey<String>('img-tr-source-system')),
        );

        // Models section sits directly below master switch and above sources!
        expect(modelsRect.top, greaterThan(switchRect.bottom));
        expect(modelsRect.bottom, lessThan(sourceRect.top));
        expect(
          find.byKey(
            const ValueKey<String>('img-tr-inline-download-models-btn'),
          ),
          findsOneWidget,
        );

        // Tap Google source -> opens test page -> run test translation -> shows result.
        await tester.tap(
          find.byKey(const ValueKey<String>('img-tr-source-google')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('img-tr-run-test-translate-btn')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('img-tr-run-test-translate-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('img-tr-test-translate-result')),
          findsOneWidget,
        );
      },
    );
  });
}

class _MockDioAdapter implements dio.HttpClientAdapter {
  _MockDioAdapter(this._handler);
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

class _NeverCalledDetector implements BubbleDetector {
  @override
  String get id => 'never';
  @override
  int get inputSize => 640;
  @override
  bool get loaded => false;
  @override
  Future<void> load() async => throw StateError('Should not load');
  @override
  Future<void> unload() async {}
  @override
  Future<DetectionResult> detect(DetectorInput input) async =>
      throw StateError('Should not detect');
}

class _NeverCalledOcr implements MangaOcrEngine {
  @override
  String get id => 'never-ocr';
  @override
  bool get loaded => false;
  @override
  Future<void> load() async {}
  @override
  Future<void> unload() async {}
  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) =>
      const Stream.empty();
}

class _CountingDetector implements BubbleDetector {
  int calls = 0;
  @override
  String get id => 'counting-det';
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
    calls++;
    return const DetectionResult([
      DetectedBox(
        Rect.fromLTRB(0.2, 0.2, 0.8, 0.8),
        DetectedClass.bubble,
        0.95,
      ),
    ], Duration(milliseconds: 5));
  }
}

class _ThrowingDetector implements BubbleDetector {
  @override
  String get id => 'throwing-det';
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
    throw const LocalRecognitionFailed('ORT boom');
  }
}

class _FixedOcr implements MangaOcrEngine {
  @override
  String get id => 'fixed-ocr';
  @override
  bool get loaded => true;
  @override
  Future<void> load() async {}
  @override
  Future<void> unload() async {}
  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) async* {
    for (final c in crops) {
      yield OcrLine(c.bubbleId, '今日はいい天気ですね', 0.99);
    }
  }
}

class _OkNativeBridge implements NativeTranslateBridge {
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
    return [for (final t in texts) '译:$t'];
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _SinglePngImages implements ReaderImageSource {
  _SinglePngImages(this.pngBytes);
  final Uint8List pngBytes;
  @override
  int get fileCount => 1;
  @override
  List<int> groupOf(int ser) => [ser];
  @override
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel}) async =>
      TranslateImageRef(
        ser: ser,
        imageKey: 'eh:a1b2c3d4e5',
        width: 16,
        height: 16,
        loadBytes: () async => pngBytes,
      );
}

class _CountingPreviewHost extends FakeImageTranslateHost {
  int previewCalls = 0;

  @override
  Future<PreviewRender> renderPreview({
    required String fontFamily,
    required String sourceId,
  }) async {
    previewCalls++;
    return super.renderPreview(fontFamily: fontFamily, sourceId: sourceId);
  }
}
