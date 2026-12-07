import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart' as dio;
import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/image_view/controller/view_state.dart';
import 'package:eros_fe/pages/image_view/reader_pagination.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_bridge.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_button.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_menu.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/translate/engine/detector_ogkalu.dart';
import 'package:eros_fe/translate/engine/model_assets.dart';
import 'package:eros_fe/translate/engine/ocr_manga_ocr.dart';
import 'package:eros_fe/translate/engine/ort_session_port.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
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
import 'package:eros_fe/translate/store/settings_store.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:image/image.dart' as img;

class _FakeOrtSession implements OrtSession {
  _FakeOrtSession(this._handler);

  final Map<String, OrtTensor> Function(Map<String, OrtTensor> inputs) _handler;

  @override
  Future<Map<String, OrtTensor>> run(Map<String, OrtTensor> inputs) async =>
      _handler(inputs);

  @override
  Future<void> close() async {}
}

class _FakeOrtPort implements OrtSessionPort {
  _FakeOrtPort(this._sessions);

  final Map<String, _FakeOrtSession> _sessions;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<OrtSession> openSession(String modelPath) async {
    for (final entry in _sessions.entries) {
      if (modelPath.endsWith(entry.key)) {
        return entry.value;
      }
    }
    throw SourceUnavailable('No fake session for $modelPath');
  }
}

class _FakeNativeBridge implements NativeTranslateBridge {
  int translateCalls = 0;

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
    translateCalls++;
    return [for (final t in texts) '系统译:$t'];
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _FakePaidHttpAdapter implements dio.HttpClientAdapter {
  int calls = 0;

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return dio.ResponseBody.fromString(
      '{"choices":[{"message":{"content":"{\\"b0\\":\\"自费译文#$calls\\"}"}}]}',
      200,
      headers: {
        dio.Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FixtureImageSource implements ReaderImageSource {
  _FixtureImageSource({required this.pngBytes, this.count = 3});

  final Uint8List pngBytes;
  final int count;

  @override
  int get fileCount => count;

  @override
  List<int> groupOf(int ser) => [ser];

  @override
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel}) async {
    if (ser < 1 || ser > count) {
      return null;
    }
    return TranslateImageRef(
      ser: ser,
      imageKey: 'eh:e2e000000$ser',
      width: 120,
      height: 120,
      loadBytes: () async => pngBytes,
    );
  }
}

Uint8List _buildComicBubblePng() {
  final image = img.Image(width: 120, height: 120);
  // White background with a black-bordered oval speech bubble.
  img.fill(image, color: img.ColorRgb8(245, 245, 245));
  img.drawRect(
    image,
    x1: 20,
    y1: 20,
    x2: 100,
    y2: 100,
    color: img.ColorRgb8(15, 15, 15),
    thickness: 2,
  );
  return Uint8List.fromList(img.encodePng(image));
}

Widget _wrapApp(Widget child) {
  return GetCupertinoApp(
    locale: const Locale('zh', 'CN'),
    supportedLocales: L10n.delegate.supportedLocales,
    localizationsDelegates: const [
      L10n.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    home: MediaQuery(
      data: const MediaQueryData(size: Size(412, 874)),
      child: AdaptiveEnvironmentScope(
        snapshot: const AdaptiveEnvironmentSnapshot(size: Size(412, 874)),
        child: child,
      ),
    ),
  );
}

Future<T> _awaitInTest<T>(WidgetTester tester, Future<T> future) async {
  var done = false;
  late T value;
  Object? err;
  StackTrace? st;
  unawaited(
    future.then(
      (v) {
        value = v;
        done = true;
      },
      onError: (Object e, StackTrace s) {
        err = e;
        st = s;
        done = true;
      },
    ),
  );
  for (var i = 0; i < 200 && !done; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 10));
  }
  if (!done) {
    throw TimeoutException('Future did not complete in widget test');
  }
  if (err != null) {
    Error.throwWithStackTrace(err!, st!);
  }
  return value;
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate, {
  int maxPumps = 120,
}) async {
  for (var i = 0; i < maxPumps; i++) {
    if (predicate()) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 15));
  }
}

void main() {
  tearDown(() {
    PlatformCapabilities.debugHostPlatformOverride = null;
    Get.reset();
  });

  testWidgets(
    'End-to-end real ImageTranslateService + ReaderTranslateControllerImpl + ReaderTranslateBridge + UI',
    (tester) async {
      const a11yChannel = MethodChannel('eros/accessibility-settings');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        a11yChannel,
        (_) async => null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          a11yChannel,
          null,
        ),
      );

      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
      Get.testMode = true;
      Get.put<LocaleService>(LocaleService());
      final ehSettings = Get.put<EhSettingService>(_FakeEhSettings(preload: 2));

      final tempDir = Directory.systemTemp.createTempSync('translate_e2e');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      // Create verified fake ONNX + vocab assets on disk with exact SHA-256.
      final detBytes = Uint8List.fromList([1, 2, 3, 4]);
      final encBytes = Uint8List.fromList([5, 6, 7, 8]);
      final decBytes = Uint8List.fromList([9, 10, 11, 12]);
      final vocabBytes = Uint8List.fromList(
        utf8.encode('[PAD]\n[UNK]\n[CLS]\n[SEP]\nこ\nん\n新\n'),
      );

      final detFile = File('${tempDir.path}/det.onnx')
        ..writeAsBytesSync(detBytes);
      final encFile = File('${tempDir.path}/enc.onnx')
        ..writeAsBytesSync(encBytes);
      final decFile = File('${tempDir.path}/dec.onnx')
        ..writeAsBytesSync(decBytes);
      final vocabFile = File('${tempDir.path}/vocab.txt')
        ..writeAsBytesSync(vocabBytes);

      final specs = [
        ModelAssetSpec(
          id: 'detector_ogkalu',
          filename: 'det.onnx',
          downloadUrl: 'https://huggingface.co/ogkalu/comic-text-and-bubble-detector/resolve/16e8a622f91fabc6b5b65c96d32d1183f8843546/detector-v4-s_int8.onnx',
          sha256: sha256.convert(detBytes).toString(),
          expectedBytes: detBytes.length,
          license: 'Apache-2.0',
        ),
        ModelAssetSpec(
          id: 'ocr_encoder',
          filename: 'enc.onnx',
          downloadUrl: 'https://huggingface.co/onnx-community/manga-ocr-base-ONNX/resolve/f9023406bb2f6b17df67bc4a327c56ecd20611f0/onnx/encoder_model_int8.onnx',
          sha256: sha256.convert(encBytes).toString(),
          expectedBytes: encBytes.length,
          license: 'Apache-2.0',
        ),
        ModelAssetSpec(
          id: 'ocr_decoder',
          filename: 'dec.onnx',
          downloadUrl: 'https://huggingface.co/onnx-community/manga-ocr-base-ONNX/resolve/f9023406bb2f6b17df67bc4a327c56ecd20611f0/onnx/decoder_model_int8.onnx',
          sha256: sha256.convert(decBytes).toString(),
          expectedBytes: decBytes.length,
          license: 'Apache-2.0',
        ),
        ModelAssetSpec(
          id: 'ocr_vocab',
          filename: 'vocab.txt',
          downloadUrl: 'https://huggingface.co/kha-white/manga-ocr-base/resolve/aa6573bd10b0d446cbf622e29c3e084914df9741/vocab.txt',
          sha256: sha256.convert(vocabBytes).toString(),
          expectedBytes: vocabBytes.length,
          license: 'Apache-2.0',
        ),
      ];
      expect(detFile.existsSync() && encFile.existsSync(), isTrue);
      expect(decFile.existsSync() && vocabFile.existsSync(), isTrue);

      // Mutable OCR token sequence: initially 'こん' (4, 5), later '新' (6).
      var ocrTokenIds = <int>[4, 5];

      final detSession = _FakeOrtSession((inputs) {
        final origSizes = inputs['orig_target_sizes']!.asInt64;
        final w = origSizes[0].toDouble();
        final h = origSizes[1].toDouble();
        return {
          'boxes': OrtTensor.float32(
            Float32List.fromList([w * 0.2, h * 0.2, w * 0.8, h * 0.8]),
            const [1, 1, 4],
          ),
          'scores': OrtTensor.float32(Float32List.fromList([0.96]), const [
            1,
            1,
          ]),
          'labels': OrtTensor.int64(Int64List.fromList([0]), const [1, 1]),
        };
      });
      final encSession = _FakeOrtSession(
        (_) => {
          'last_hidden_state': OrtTensor.float32(Float32List(4), const [
            1,
            1,
            4,
          ]),
        },
      );
      final decSession = _FakeOrtSession((inputs) {
        final seqLen = inputs['input_ids']!.shape.last;
        const vocabSize = 7;
        final logits = Float32List(seqLen * vocabSize);
        final tokenIndex = seqLen - 1;
        final nextId = tokenIndex < ocrTokenIds.length
            ? ocrTokenIds[tokenIndex]
            : 3; // [SEP]
        logits[(seqLen - 1) * vocabSize + nextId] = 10.0;
        return {
          'logits': OrtTensor.float32(logits, [1, seqLen, vocabSize]),
        };
      });

      final ortPort = _FakeOrtPort({
        'det.onnx': detSession,
        'enc.onnx': encSession,
        'dec.onnx': decSession,
      });

      final condition = FakeDeviceConditionProbe();
      addTearDown(condition.dispose);
      final assets = ModelAssetsManager(
        modelsDir: tempDir.path,
        specs: specs,
        deviceConditionProbe: condition,
      );
      expect(assets.state.value.phase, ModelPhase.ready);

      final detector = DetectorOgkalu(ortPort: ortPort, assets: assets);
      final ocr = OcrMangaOcr(ortPort: ortPort, assets: assets);
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final secretStore = InMemorySecretStore();
      final settingsStore = InMemorySettingsStore(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p2),
      );
      final nativeBridge = _FakeNativeBridge();
      final paidHttpAdapter = _FakePaidHttpAdapter();
      final httpClient = dio.Dio()..httpClientAdapter = paidHttpAdapter;

      var googleCallCount = 0;
      Completer<void>? googleGate;
      final googleProvider = GoogleProvider(
        translateFn: (text, {required from, required to}) async {
          final n = ++googleCallCount;
          final gate = googleGate;
          if (gate != null && !gate.isCompleted) {
            await gate.future;
          }
          return '谷歌v$n:$text';
        },
      );

      final registry = ProviderRegistry(
        nativeBridge: nativeBridge,
        secretStore: secretStore,
        googleProvider: googleProvider,
        httpClient: httpClient,
        isWindowsOverride: false,
      );
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: detector,
        ocr: ocr,
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final service = ImageTranslateService(
        settingsStore: settingsStore,
        secretStore: secretStore,
        repository: repo,
        patchStore: patchStore,
        modelAssets: assets,
        nativeBridge: nativeBridge,
        deviceCondition: condition,
        registry: registry,
        scheduler: scheduler,
        initialSettings: const ImageTranslateSettings(
          prefetch: PrefetchPolicy.p2,
        ),
        httpClient: httpClient,
      );
      await service.initialize();
      addTearDown(service.dispose);
      Get.put<ImageTranslateHost>(service, permanent: true);

      final pngBytes = _buildComicBubblePng();
      final fixtureImages = _FixtureImageSource(pngBytes: pngBytes, count: 3);

      // Wire real ViewExtController subclass + real ReaderTranslateControllerImpl
      // + real ReaderTranslateBridge.
      final viewState = _FakeViewState(ehSettings, fileCount: 3);
      final reader = _FakeViewController(viewState);
      Get.put<ViewExtController>(reader);

      final controller = service.createReaderController(
        ReaderTranslateSession(
          gid: '9001',
          galleryLanguage: 'japanese',
          images: fixtureImages,
        ),
      );
      expect(controller, isA<ReaderTranslateControllerImpl>());
      final bridge = ReaderTranslateBridge(
        host: service,
        controller: controller,
      );
      reader.translateBridge = bridge;
      addTearDown(() {
        reader.translateBridge = null;
        bridge.dispose();
        unawaited(controller.dispose());
      });

      // Pump real ReaderTranslateButton.
      await tester.pumpWidget(
        _wrapApp(
          CupertinoPageScaffold(
            child: Center(
              child: ReaderTranslateButton(
                bridge: bridge,
                size: 44,
                style: TranslateButtonChromeStyle.nativeGlassCircle,
                menuDirection: TranslateMenuDirection.topLeft,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // 1) Initial disabled state: preloadImage untouched, requiredPreloadCount == 0.
      expect(controller.snapshot.value.enabled, isFalse);
      expect(controller.requiredPreloadCount, 0);
      expect(reader.resolveEffectivePreloadCount(), 2);
      expect(ehSettings.preloadImage.value, 2);

      // Tap ReaderTranslateButton -> enables translation and runs full pipeline.
      await tester.tap(find.byType(ReaderTranslateButton));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => controller.page(1).value.phase == PageTranslatePhase.ready,
      );

      expect(controller.snapshot.value.enabled, isTrue);
      expect(controller.page(1).value.bubbles, isNotEmpty);
      expect(controller.page(1).value.bubbles.first.sourceText, 'こん');
      expect(controller.page(1).value.bubbles.first.text, '系统译:こん');
      // Effective preload increases via max() while user setting stays 2.
      expect(reader.resolveEffectivePreloadCount(), greaterThan(2));
      expect(ehSettings.preloadImage.value, 2);

      // 2) Switch source to Google (gated) -> NO flashback (retains cached system text
      //    as fallback while Google runs, then switches cleanly to Google).
      googleGate = Completer<void>();
      unawaited(controller.switchSource('google'));
      await _pumpUntil(
        tester,
        () =>
            controller.page(1).value.showingFallbackSource &&
            controller.page(1).value.bubbles.isNotEmpty,
      );
      expect(controller.page(1).value.bubbles.first.text, '系统译:こん');
      expect(controller.page(1).value.showingFallbackSource, isTrue);

      googleGate.complete();
      await _pumpUntil(
        tester,
        () =>
            controller.page(1).value.phase == PageTranslatePhase.ready &&
            !controller.page(1).value.showingFallbackSource &&
            controller.page(1).value.resultKey == 'google:v1:-:zh-Hans',
      );
      final googleTextV1 = controller.page(1).value.bubbles.first.text;
      expect(googleTextV1, startsWith('谷歌v'));
      expect(googleTextV1, endsWith(':こん'));

      // 3) Retranslate page -> produces version 2 (index 1, versionCount == 2).
      await _awaitInTest(tester, controller.retranslatePage(1));
      await tester.pump();
      final googleTextV2 = controller.page(1).value.bubbles.first.text;
      expect(googleTextV2, startsWith('谷歌v'));
      expect(googleTextV2, endsWith(':こん'));
      expect(googleTextV2, isNot(googleTextV1));
      expect(controller.page(1).value.bubbles.first.version, 1);
      expect(controller.page(1).value.bubbles.first.versionCount, 2);

      // 4) Re-recognize bubble with new OCR text ('新') -> invalidates older
      //    ocrRevision translations across versions & sources.
      ocrTokenIds = <int>[6];
      await _awaitInTest(tester, controller.rerecognizeBubble(1, 'b0'));
      await tester.pump();
      final googleTextAfterOcr = controller.page(1).value.bubbles.first.text;
      expect(controller.page(1).value.bubbles.first.sourceText, '新');
      expect(googleTextAfterOcr, startsWith('谷歌v'));
      expect(googleTextAfterOcr, endsWith(':新'));

      final layerAfterOcr = (await _awaitInTest(
        tester,
        repo.getLayer('eh:e2e0000001'),
      ))!;
      expect(layerAfterOcr.bubbles.first.ocrRevision, 1);
      // Contract TranslationLayer.textFor rejects stale system result (ocrRevision 0).
      expect(layerAfterOcr.textFor('b0', 'system:v1:-:zh-Hans'), isNull);
      // Attempting to select stale Google version 0 is rejected.
      await _awaitInTest(tester, controller.selectVersion(1, 'b0', 0));
      expect(controller.page(1).value.bubbles.first.text, googleTextAfterOcr);

      // 5) Manual edit pin overrides everything even across source switches.
      await _awaitInTest(tester, controller.editBubble(1, 'b0', '手改最终译文'));
      await tester.pump();
      expect(controller.page(1).value.bubbles.first.text, '手改最终译文');
      expect(controller.page(1).value.bubbles.first.pinned, isTrue);

      await _awaitInTest(tester, controller.switchSource('system'));
      await _pumpUntil(
        tester,
        () =>
            controller.page(1).value.phase == PageTranslatePhase.ready &&
            controller.page(1).value.resultKey == 'system:v1:-:zh-Hans',
      );
      expect(controller.page(1).value.bubbles.first.text, '手改最终译文');

      // 6) Add paid custom source & verify bulk retranslate requires confirmation.
      final paidSource = await _awaitInTest(
        tester,
        service.addCustomSource(
          TranslateSourceDraft(
            kind: TranslateSourceKind.openAiCompatible,
            displayName: '我的自费模型',
            endpoint: Uri.https('paid.example.test', '/v1'),
            model: 'gpt-test',
            priceCnyPer1kTokens: 0.2,
          ),
          apiKey: 'sk-e2e-secret-key',
        ),
      );
      expect(paidSource.cost, TranslateCostTier.paid);

      // Restore pin so paid retranslate updates text visibly.
      await _awaitInTest(tester, controller.restoreBubble(1, 'b0'));
      await _awaitInTest(tester, controller.switchSource(paidSource.id));
      expect(controller.snapshot.value.notice, isA<ConfirmPaidTranslate>());
      await _awaitInTest(
        tester,
        controller.switchSource(paidSource.id, confirmed: true),
      );
      await _pumpUntil(
        tester,
        () =>
            controller.page(1).value.phase == PageTranslatePhase.ready &&
            (controller.page(1).value.resultKey?.startsWith(paidSource.id) ??
                false),
      );
      final paidCallsBeforeBulk = paidHttpAdapter.calls;

      await _awaitInTest(
        tester,
        controller.retranslateGallery(confirmed: false),
      );
      expect(
        controller.snapshot.value.notice,
        isA<ConfirmPaidBulkRetranslate>(),
      );
      expect(paidHttpAdapter.calls, paidCallsBeforeBulk);

      await _awaitInTest(
        tester,
        controller.retranslateGallery(confirmed: true),
      );
      await _pumpUntil(
        tester,
        () => paidHttpAdapter.calls >= paidCallsBeforeBulk + 3,
      );
      expect(
        paidHttpAdapter.calls,
        greaterThanOrEqualTo(paidCallsBeforeBulk + 3),
      );

      // 7) Detail-page prewarm MUST block paid source!
      await _awaitInTest(
        tester,
        service.updateSettings(
          (old) => old.copyWith(
            onOpen: OpenGalleryBehavior.autoWhenNotChinese,
            sourceOrder: [paidSource.id, 'system', 'google'],
          ),
        ),
      );
      final paidCallsBeforePrewarm = paidHttpAdapter.calls;
      await _awaitInTest(
        tester,
        service.prewarmGallery(
          GalleryPrewarmRequest(
            gid: '9999',
            galleryLanguage: 'japanese',
            firstImage: TranslateImageRef(
              ser: 1,
              imageKey: 'eh:prewarm9999',
              width: 120,
              height: 120,
              loadBytes: () async => pngBytes,
            ),
          ),
        ),
      );
      expect(paidHttpAdapter.calls, paidCallsBeforePrewarm);
      expect(
        await _awaitInTest(tester, repo.getLayer('eh:prewarm9999')),
        isNull,
      );

      // 8) Tap ReaderTranslateButton again to turn OFF -> preloadImage remains 2.
      await tester.tap(find.byType(ReaderTranslateButton));
      await tester.pump();
      expect(controller.snapshot.value.enabled, isFalse);
      expect(controller.requiredPreloadCount, 0);
      expect(reader.resolveEffectivePreloadCount(), 2);
      expect(ehSettings.preloadImage.value, 2);

      // 9) Push real ImageTranslateSettingPage connected to Get.find<ImageTranslateHost>()
      //    and verify real service state + Apache-2.0 model license attribution.
      unawaited(Get.to<void>(() => const ImageTranslateSettingPage()));
      await _pumpUntil(
        tester,
        () => find
            .byKey(const ValueKey('img-tr-show-button-switch'))
            .evaluate()
            .isNotEmpty,
      );
      // Let _reloadAsyncData() (listSources + cacheUsage) complete on real I/O.
      await _pumpUntil(
        tester,
        () => find
            .byKey(ValueKey<String>('img-tr-source-${paidSource.id}'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.scrollUntilVisible(
        find.byKey(ValueKey<String>('img-tr-source-${paidSource.id}')),
        200,
      );
      expect(find.text('我的自费模型'), findsOneWidget);

      ModelAssetsManager.registerModelLicenses();
      final licenseEntries = await _awaitInTest(
        tester,
        LicenseRegistry.licenses.toList(),
      );
      final detectorLicense = licenseEntries.where(
        (e) => e.packages.contains('ogkalu/comic-text-and-bubble-detector'),
      );
      final ocrLicense = licenseEntries.where(
        (e) => e.packages.contains('manga-ocr (ONNX)'),
      );
      expect(detectorLicense, isNotEmpty);
      expect(ocrLicense, isNotEmpty);
      final detText = detectorLicense.first.paragraphs
          .map((p) => p.text)
          .join('\n');
      final ocrText = ocrLicense.first.paragraphs.map((p) => p.text).join('\n');
      expect(detText, contains('Apache-2.0'));
      expect(detText, contains(ModelAssetsManager.defaultSpecs.first.sha256));
      expect(ocrText, contains('Apache-2.0'));
      expect(ocrText, contains(ModelAssetsManager.defaultSpecs[1].sha256));
      expect(ocrText, contains(ModelAssetsManager.defaultSpecs[2].sha256));
      expect(ocrText, contains(ModelAssetsManager.defaultSpecs[3].sha256));

      // Cancel pending idle & UI flash timers before testWidgets checks invariants.
      await _awaitInTest(tester, assets.unloadLoadedModels());
      await tester.pump(const Duration(seconds: 2));
    },
  );
}

class _FakeEhSettings extends EhSettingService {
  _FakeEhSettings({int preload = 2}) {
    viewMode.value = ViewMode.rightToLeft;
    preloadImage.value = preload;
  }

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _FakeViewState extends Fake implements ViewExtState {
  _FakeViewState(this.ehSettingService, {required this.fileCount});

  @override
  final EhSettingService ehSettingService;
  @override
  final int fileCount;
  @override
  String? gid = '9001';
  @override
  GalleryPageState? pageState;
  @override
  LoadFrom loadFrom = LoadFrom.gallery;
  @override
  ViewColumnMode columnMode = ViewColumnMode.single;
  @override
  int currentItemIndex = 0;
  @override
  ViewMode get viewMode => ehSettingService.viewMode.value;
  @override
  ReaderPagination get pagination =>
      ReaderPagination(mode: columnMode, imageCount: fileCount);
}

class _FakeViewController extends ViewExtController {
  _FakeViewController(ViewExtState state) : super(state: state);

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  void onReady() {}

  @override
  // ignore: must_call_super
  void onClose() {}
}
