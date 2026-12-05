import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:dio/dio.dart' as dio;
import 'package:eros_fe/translate/engine/model_assets.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
import 'package:eros_fe/translate/native/device_condition_probe.dart';
import 'package:eros_fe/translate/providers/google_provider.dart';
import 'package:eros_fe/translate/providers/provider_registry.dart';
import 'package:eros_fe/translate/scheduler/lane_pool.dart';
import 'package:eros_fe/translate/scheduler/reading_pace.dart';
import 'package:eros_fe/translate/scheduler/translate_scheduler.dart';
import 'package:eros_fe/translate/service/image_translate_service.dart';
import 'package:eros_fe/translate/store/layer_repository.dart';
import 'package:eros_fe/translate/store/patch_store.dart';
import 'package:eros_fe/translate/store/secret_store.dart';
import 'package:eros_fe/translate/store/settings_store.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

class _StubDetector implements BubbleDetector {
  int detectCalls = 0;

  @override
  String get id => 'stub-detector';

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
    detectCalls++;
    return const DetectionResult([
      DetectedBox(
        Rect.fromLTRB(0.25, 0.20, 0.75, 0.55),
        DetectedClass.bubble,
        0.95,
      ),
    ], Duration(milliseconds: 5));
  }
}

class _StubOcr implements MangaOcrEngine {
  int ocrCalls = 0;

  @override
  String get id => 'stub-ocr';

  @override
  bool get loaded => true;

  @override
  Future<void> load() async {}

  @override
  Future<void> unload() async {}

  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) async* {
    ocrCalls++;
    for (final c in crops) {
      yield OcrLine(c.bubbleId, '原文${c.bubbleId}', 0.99);
    }
  }
}

class _StubBridge implements NativeTranslateBridge {
  int calls = 0;
  bool rateLimit = false;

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
    calls++;
    if (rateLimit) {
      throw const RateLimited(retryAfter: Duration(seconds: 10));
    }
    return [for (final t in texts) '系统译:$t'];
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

final Uint8List _kSamplePngBytes = Uint8List.fromList(
  img.encodePng(
    img.Image(width: 2, height: 2)..clear(img.ColorRgb8(255, 255, 255)),
  ),
);

class _StubImages implements ReaderImageSource {
  _StubImages({this.count = 6, this.doublePage = false});

  final int count;
  final bool doublePage;

  @override
  int get fileCount => count;

  @override
  List<int> groupOf(int ser) {
    if (!doublePage) {
      return [ser];
    }
    final start = ser.isOdd ? ser : ser - 1;
    return [start, if (start + 1 <= count) start + 1];
  }

  @override
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel}) async {
    if (ser < 1 || ser > count) {
      return null;
    }
    return TranslateImageRef(
      ser: ser,
      imageKey: 'eh:000000000$ser',
      width: 400,
      height: 600,
      loadBytes: () async => _kSamplePngBytes,
    );
  }
}

class _CountingAdapter implements dio.HttpClientAdapter {
  int requestCount = 0;

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    return dio.ResponseBody.fromString(
      '{"choices":[{"message":{"content":"{\\"b0\\":\\"付费译文\\"}"}}]}',
      200,
      headers: {
        dio.Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('LanePool enforces priority order and cancels queued tasks without aborting running ones', () async {
    final pool = LanePool(name: 'model', concurrency: 1);
    final gate = Completer<void>();
    final order = <String>[];

    final running = pool.enqueue<String>(
      priority: 10,
      tag: 'prefetch:1',
      action: () async {
        order.add('start-1');
        await gate.future;
        order.add('end-1');
        return 'ok-1';
      },
    );
    final lowQueued = pool.enqueue<String>(
      priority: 20,
      tag: 'prefetch:2',
      action: () async {
        order.add('run-2');
        return 'ok-2';
      },
    );
    final highQueued = pool.enqueue<String>(
      priority: 0,
      tag: 'visible:5',
      action: () async {
        order.add('run-5');
        return 'ok-5';
      },
    );

    // Cancel queued prefetch tasks; running task #1 MUST finish, queued #2 cancels.
    final cancelledCount = pool.cancelQueuedWhere(
      (tag) => tag.startsWith('prefetch:'),
    );
    expect(cancelledCount, 1);
    await expectLater(lowQueued.future, throwsA(isA<TranslateCancelled>()));

    gate.complete();
    expect(await running.future, 'ok-1');
    expect(await highQueued.future, 'ok-5');
    expect(order, ['start-1', 'end-1', 'run-5']);
  });

  test('ReadingPace adapts auto window (1-2) and degrades on fair/serious/critical thermal, lowPower, and wifiOnly', () {
    var now = DateTime.utc(2026, 12, 3, 12, 0, 0);
    final pace = ReadingPace(clock: () => now);
    const nominal = DeviceCondition(DeviceThermal.nominal, false, true, false);

    // Initial auto window is 1 (thermal-conscious default).
    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.auto,
        condition: nominal,
        pauseOnLowPower: true,
        wifiOnly: false,
        isOfflineSource: false,
      ),
      1,
    );

    // Fast turns (~1.5s, >= 2 intervals) -> auto expands cautiously to K=2.
    pace.recordTurn(fromSer: 1, toSer: 2);
    now = now.add(const Duration(milliseconds: 1500));
    pace.recordTurn(fromSer: 2, toSer: 3);
    now = now.add(const Duration(milliseconds: 1500));
    pace.recordTurn(fromSer: 3, toSer: 4);

    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.auto,
        condition: nominal,
        pauseOnLowPower: true,
        wifiOnly: false,
        isOfflineSource: false,
      ),
      2,
    );

    // Fair thermal clamps to 1; serious and critical pause prefetch (0).
    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.auto,
        condition: const DeviceCondition(
          DeviceThermal.fair,
          false,
          true,
          false,
        ),
        pauseOnLowPower: true,
        wifiOnly: false,
        isOfflineSource: false,
      ),
      1,
    );
    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.p3,
        condition: const DeviceCondition(
          DeviceThermal.fair,
          false,
          true,
          false,
        ),
        pauseOnLowPower: true,
        wifiOnly: false,
        isOfflineSource: false,
      ),
      1,
    );
    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.auto,
        condition: const DeviceCondition(
          DeviceThermal.serious,
          false,
          true,
          false,
        ),
        pauseOnLowPower: true,
        wifiOnly: false,
        isOfflineSource: false,
      ),
      0,
    );
    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.p3,
        condition: const DeviceCondition(
          DeviceThermal.serious,
          false,
          true,
          false,
        ),
        pauseOnLowPower: true,
        wifiOnly: false,
        isOfflineSource: false,
      ),
      0,
    );
    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.auto,
        condition: const DeviceCondition(
          DeviceThermal.critical,
          false,
          true,
          false,
        ),
        pauseOnLowPower: true,
        wifiOnly: false,
        isOfflineSource: false,
      ),
      0,
    );

    // Low power pauses prefetch when pauseOnLowPower == true.
    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.p3,
        condition: const DeviceCondition(
          DeviceThermal.nominal,
          true,
          true,
          false,
        ),
        pauseOnLowPower: true,
        wifiOnly: false,
        isOfflineSource: false,
      ),
      0,
    );

    // Wi-Fi-only pauses online prefetch on cellular, but allows offline source.
    const cellular = DeviceCondition(DeviceThermal.nominal, false, false, true);
    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.p3,
        condition: cellular,
        pauseOnLowPower: true,
        wifiOnly: true,
        isOfflineSource: false,
      ),
      0,
    );
    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.p3,
        condition: cellular,
        pauseOnLowPower: true,
        wifiOnly: true,
        isOfflineSource: true,
      ),
      3,
    );
  });

  test('Reader controller exposes requiredPreloadCount, shows cached fallback on source switch and protects pins', () async {
    final tempDir = await Directory.systemTemp.createTemp('service_test');
    addTearDown(() => tempDir.delete(recursive: true));

    final bridge = _StubBridge();
    final googleCalls = <String>[];
    final repo = InMemoryLayerRepository();
    final patchStore = PatchStore('${tempDir.path}/patches');
    final secrets = InMemorySecretStore();
    final settingsStore = InMemorySettingsStore(
      const ImageTranslateSettings(prefetch: PrefetchPolicy.p2),
    );
    final condition = FakeDeviceConditionProbe();
    addTearDown(condition.dispose);

    final modelAssets = ModelAssetsManager(
      modelsDir: '${tempDir.path}/models',
      specs: const [],
    );
    final registry = ProviderRegistry(
      nativeBridge: bridge,
      secretStore: secrets,
      googleProvider: GoogleProvider(
        translateFn: (text, {required from, required to}) async {
          googleCalls.add(text);
          return '谷歌译:$text';
        },
      ),
      isWindowsOverride: false,
    );
    final scheduler = TranslateScheduler(
      lanes: TranslateLanePool(),
      repository: repo,
      patchStore: patchStore,
      detector: _StubDetector(),
      ocr: _StubOcr(),
      layoutRunner: const LayoutIsolateRunner(useIsolate: false),
    );
    final service = ImageTranslateService(
      settingsStore: settingsStore,
      secretStore: secrets,
      repository: repo,
      patchStore: patchStore,
      modelAssets: modelAssets,
      nativeBridge: bridge,
      deviceCondition: condition,
      registry: registry,
      scheduler: scheduler,
      initialSettings: const ImageTranslateSettings(
        prefetch: PrefetchPolicy.p2,
      ),
      requireModelsReadyOnDevice: false,
    );
    addTearDown(service.dispose);

    final controller = service.createReaderController(
      ReaderTranslateSession(
        gid: '100',
        galleryLanguage: 'japanese',
        images: _StubImages(count: 6, doublePage: true),
      ),
    );
    addTearDown(controller.dispose);

    // R1: Disabled -> requiredPreloadCount == 0.
    expect(controller.requiredPreloadCount, 0);

    await controller.setEnabled(true);
    // Double-page group (size 2) * (K=2 + 1) = 6.
    expect(controller.requiredPreloadCount, 6);

    // Wait for visible spread [1, 2] to finish translating with system source.
    final spreadDeadline = DateTime.now().add(const Duration(seconds: 2));
    while ((controller.page(1).value.phase != PageTranslatePhase.ready ||
            controller.page(2).value.phase != PageTranslatePhase.ready) &&
        DateTime.now().isBefore(spreadDeadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(controller.page(1).value.phase, PageTranslatePhase.ready);
    expect(controller.page(2).value.phase, PageTranslatePhase.ready);
    expect(controller.page(1).value.bubbles.first.text, '系统译:原文b0');

    // Pin bubble on page 1 with manual edit.
    await controller.editBubble(1, 'b0', '手动编辑');
    expect(controller.page(1).value.bubbles.first.text, '手动编辑');
    expect(controller.page(1).value.bubbles.first.pinned, isTrue);

    // Move to spread [3, 4], then switch source to Google.
    controller.onVisibleGroupChanged(const [3, 4], jump: false);
    await Future<void>.delayed(const Duration(milliseconds: 120));

    final googleCountBeforeSwitch = googleCalls.length;
    await controller.switchSource('google');
    await Future<void>.delayed(const Duration(milliseconds: 120));

    // Page 1 (already read) was NOT eagerly retranslated when switching on [3, 4];
    // and its pinned manual edit remains protected.
    expect(controller.page(1).value.bubbles.first.text, '手动编辑');
    expect(googleCalls.length, greaterThan(googleCountBeforeSwitch));

    // Restore bubble removes pin and falls back to active source once revisited.
    await controller.restoreBubble(1, 'b0');
    controller.onVisibleGroupChanged(const [1, 2], jump: true);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(controller.page(1).value.bubbles.first.text, '谷歌译:原文b0');
    expect(controller.page(1).value.bubbles.first.pinned, isFalse);
  });

  test('Paid source NEVER auto-triggers on open, prewarm, rate-limit fallback, or unconfirmed bulk retranslate', () async {
    final tempDir = await Directory.systemTemp.createTemp('paid_guard_test');
    addTearDown(() => tempDir.delete(recursive: true));

    final adapter = _CountingAdapter();
    final httpClient = dio.Dio()..httpClientAdapter = adapter;
    final bridge = _StubBridge();
    final repo = InMemoryLayerRepository();
    final patchStore = PatchStore('${tempDir.path}/patches');
    final secrets = InMemorySecretStore();
    final settingsStore = InMemorySettingsStore(
      const ImageTranslateSettings(
        onOpen: OpenGalleryBehavior.autoWhenNotChinese,
        onSourceError: SourceErrorPolicy.askToSwitch,
      ),
    );
    final condition = FakeDeviceConditionProbe();
    addTearDown(condition.dispose);

    final modelAssets = ModelAssetsManager(
      modelsDir: '${tempDir.path}/models',
      specs: const [],
    );
    final registry = ProviderRegistry(
      nativeBridge: bridge,
      secretStore: secrets,
      httpClient: httpClient,
      isWindowsOverride: false,
    );
    final detector = _StubDetector();
    final scheduler = TranslateScheduler(
      lanes: TranslateLanePool(),
      repository: repo,
      patchStore: patchStore,
      detector: detector,
      ocr: _StubOcr(),
      layoutRunner: const LayoutIsolateRunner(useIsolate: false),
    );
    final service = ImageTranslateService(
      settingsStore: settingsStore,
      secretStore: secrets,
      repository: repo,
      patchStore: patchStore,
      modelAssets: modelAssets,
      nativeBridge: bridge,
      deviceCondition: condition,
      registry: registry,
      scheduler: scheduler,
      initialSettings: const ImageTranslateSettings(
        onOpen: OpenGalleryBehavior.autoWhenNotChinese,
      ),
      requireModelsReadyOnDevice: false,
      httpClient: httpClient,
    );
    addTearDown(service.dispose);

    const apiKey = 'sk-paid-guard-secret-999';
    final paidSource = await service.addCustomSource(
      TranslateSourceDraft(
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Paid GPT',
        endpoint: Uri.https('api.example.test', '/v1'),
        model: 'gpt-4o-mini',
        priceCnyPer1kTokens: 0.5,
      ),
      apiKey: apiKey,
    );
    // Secret must never appear in persisted settings JSON.
    expect(settingsStore.lastSavedJson, isNot(contains(apiKey)));

    // Put paid source first in sourceOrder.
    await service.reorderSources([paidSource.id, 'system', 'google']);

    // 1. Detail page prewarm with paid default source must do NOTHING.
    await service.prewarmGallery(
      GalleryPrewarmRequest(
        gid: '200',
        galleryLanguage: 'japanese',
        firstImage: TranslateImageRef(
          ser: 1,
          imageKey: 'eh:1111111111',
          loadBytes: () async => _kSamplePngBytes,
        ),
      ),
    );
    expect(adapter.requestCount, 0);
    expect(detector.detectCalls, 0);

    // 2. Opening reader with autoWhenNotChinese + paid default MUST NOT auto-enable.
    final controller = service.createReaderController(
      ReaderTranslateSession(
        gid: '200',
        galleryLanguage: 'japanese',
        images: _StubImages(count: 3),
      ),
    );
    addTearDown(controller.dispose);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(controller.snapshot.value.enabled, isFalse);
    expect(adapter.requestCount, 0);

    // 3. Unconfirmed bulk retranslate emits ConfirmPaidBulkRetranslate with 0 HTTP calls.
    await controller.retranslateGallery(confirmed: false);
    expect(controller.snapshot.value.notice, isA<ConfirmPaidBulkRetranslate>());
    expect(adapter.requestCount, 0);

    // 4. Rate limit on system source suggests Google (never paid!).
    bridge.rateLimit = true;
    await controller.setEnabled(true, sourceId: 'system');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final notice = controller.snapshot.value.notice;
    expect(notice, isA<SuggestSwitchSource>());
    expect((notice! as SuggestSwitchSource).suggestedSourceId, 'google');
  });

  test('prewarmGallery runs detect+OCR+translate only (no patches) for free/offline source', () async {
    final tempDir = await Directory.systemTemp.createTemp('prewarm_test');
    addTearDown(() => tempDir.delete(recursive: true));

    final repo = InMemoryLayerRepository();
    final patchStore = PatchStore('${tempDir.path}/patches');
    final condition = FakeDeviceConditionProbe();
    addTearDown(condition.dispose);
    final detector = _StubDetector();
    final ocr = _StubOcr();
    final bridge = _StubBridge();
    final modelAssets = ModelAssetsManager(
      modelsDir: '${tempDir.path}/models',
      specs: const [],
    );

    final service = ImageTranslateService(
      settingsStore: InMemorySettingsStore(
        const ImageTranslateSettings(
          onOpen: OpenGalleryBehavior.autoWhenNotChinese,
        ),
      ),
      secretStore: InMemorySecretStore(),
      repository: repo,
      patchStore: patchStore,
      modelAssets: modelAssets,
      nativeBridge: bridge,
      deviceCondition: condition,
      registry: ProviderRegistry(
        nativeBridge: bridge,
        secretStore: InMemorySecretStore(),
        isWindowsOverride: false,
      ),
      scheduler: TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: detector,
        ocr: ocr,
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      ),
      initialSettings: const ImageTranslateSettings(
        onOpen: OpenGalleryBehavior.autoWhenNotChinese,
      ),
      requireModelsReadyOnDevice: false,
    );
    addTearDown(service.dispose);

    await service.prewarmGallery(
      GalleryPrewarmRequest(
        gid: '300',
        galleryLanguage: 'japanese',
        firstImage: TranslateImageRef(
          ser: 1,
          imageKey: 'eh:2222222222',
          loadBytes: () async => _kSamplePngBytes,
        ),
      ),
    );

    final layer = await repo.getLayer('eh:2222222222');
    expect(layer, isNotNull);
    expect(layer!.results, isNotEmpty);
    // Prewarm must NOT render layout patches.
    expect(layer.bubbles.every((b) => b.patchFile == null), isTrue);
    expect(await patchStore.totalBytes(), 0);
  });

  test('Switching source while translation is in-flight starts new source immediately and never lets stale source overwrite UI', () async {
    final tempDir = await Directory.systemTemp.createTemp('race_test');
    addTearDown(() => tempDir.delete(recursive: true));

    final repo = InMemoryLayerRepository();
    final patchStore = PatchStore('${tempDir.path}/patches');
    final condition = FakeDeviceConditionProbe();
    addTearDown(condition.dispose);

    // Gate source A (system) and source B (google) independently.
    final sourceAStarted = Completer<void>();
    final sourceAGate = Completer<void>();
    final sourceBStarted = Completer<void>();
    final sourceBGate = Completer<void>();

    final gatedBridge = _GatedBridge(
      onStart: () {
        if (!sourceAStarted.isCompleted) {
          sourceAStarted.complete();
        }
      },
      gate: () => sourceAGate.future,
    );
    final googleProvider = GoogleProvider(
      translateFn: (text, {required from, required to}) async {
        if (!sourceBStarted.isCompleted) {
          sourceBStarted.complete();
        }
        await sourceBGate.future;
        return '谷歌新源:$text';
      },
    );

    final service = ImageTranslateService(
      settingsStore: InMemorySettingsStore(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      ),
      secretStore: InMemorySecretStore(),
      repository: repo,
      patchStore: patchStore,
      modelAssets: ModelAssetsManager(
        modelsDir: '${tempDir.path}/models',
        specs: const [],
      ),
      nativeBridge: gatedBridge,
      deviceCondition: condition,
      registry: ProviderRegistry(
        nativeBridge: gatedBridge,
        secretStore: InMemorySecretStore(),
        googleProvider: googleProvider,
        isWindowsOverride: false,
      ),
      scheduler: TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _StubDetector(),
        ocr: _StubOcr(),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      ),
      initialSettings: const ImageTranslateSettings(
        prefetch: PrefetchPolicy.p1,
      ),
      requireModelsReadyOnDevice: false,
    );
    addTearDown(service.dispose);

    final controller = service.createReaderController(
      ReaderTranslateSession(
        gid: '400',
        galleryLanguage: 'japanese',
        images: _StubImages(count: 1),
      ),
    );
    addTearDown(controller.dispose);

    // Start translating page 1 with source A ('system'); wait until A is in-flight.
    await controller.setEnabled(true);
    await sourceAStarted.future;

    // Switch to source B ('google') WHILE A is still in-flight.
    await controller.switchSource('google');
    await sourceBStarted.future;

    // Case 1: B completes BEFORE A; then A completes later.
    sourceBGate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(controller.page(1).value.resultKey, 'google:v1:-:zh-Hans');
    expect(controller.page(1).value.bubbles.first.text, '谷歌新源:原文b0');

    // Now let stale source A finish AFTER B already rendered.
    sourceAGate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 80));

    // Page UI MUST still display B (never overwritten by stale A).
    expect(controller.page(1).value.resultKey, 'google:v1:-:zh-Hans');
    expect(controller.page(1).value.bubbles.first.text, '谷歌新源:原文b0');
    // Stale A's completed translation is still preserved in cache.
    final cached = await repo.getLayer('eh:0000000001');
    expect(cached!.results.containsKey('system:v1:-:zh-Hans'), isTrue);
    expect(cached.results.containsKey('google:v1:-:zh-Hans'), isTrue);
  });

  test('Switching source mid-flight when stale A finishes BEFORE B still never lets A overwrite B', () async {
    final tempDir = await Directory.systemTemp.createTemp('race_a_before_b');
    addTearDown(() => tempDir.delete(recursive: true));

    final repo = InMemoryLayerRepository();
    final patchStore = PatchStore('${tempDir.path}/patches');
    final condition = FakeDeviceConditionProbe();
    addTearDown(condition.dispose);

    final sourceAStarted = Completer<void>();
    final sourceAGate = Completer<void>();
    final sourceBStarted = Completer<void>();
    final sourceBGate = Completer<void>();

    final gatedBridge = _GatedBridge(
      onStart: () {
        if (!sourceAStarted.isCompleted) {
          sourceAStarted.complete();
        }
      },
      gate: () => sourceAGate.future,
    );
    final googleProvider = GoogleProvider(
      translateFn: (text, {required from, required to}) async {
        if (!sourceBStarted.isCompleted) {
          sourceBStarted.complete();
        }
        await sourceBGate.future;
        return '谷歌最终:$text';
      },
    );

    final service = ImageTranslateService(
      settingsStore: InMemorySettingsStore(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      ),
      secretStore: InMemorySecretStore(),
      repository: repo,
      patchStore: patchStore,
      modelAssets: ModelAssetsManager(
        modelsDir: '${tempDir.path}/models',
        specs: const [],
      ),
      nativeBridge: gatedBridge,
      deviceCondition: condition,
      registry: ProviderRegistry(
        nativeBridge: gatedBridge,
        secretStore: InMemorySecretStore(),
        googleProvider: googleProvider,
        isWindowsOverride: false,
      ),
      scheduler: TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _StubDetector(),
        ocr: _StubOcr(),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      ),
      initialSettings: const ImageTranslateSettings(
        prefetch: PrefetchPolicy.p1,
      ),
      requireModelsReadyOnDevice: false,
    );
    addTearDown(service.dispose);

    final controller = service.createReaderController(
      ReaderTranslateSession(
        gid: '401',
        galleryLanguage: 'japanese',
        images: _StubImages(count: 1),
      ),
    );
    addTearDown(controller.dispose);

    await controller.setEnabled(true);
    await sourceAStarted.future;

    await controller.switchSource('google');
    await sourceBStarted.future;

    // Case 2: Stale A finishes WHILE B is still in-flight.
    sourceAGate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(controller.page(1).value.resultKey, isNot('system:v1:-:zh-Hans'));

    // Now B finishes -> UI displays B cleanly.
    sourceBGate.complete();
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while (controller.page(1).value.resultKey != 'google:v1:-:zh-Hans' &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(controller.page(1).value.resultKey, 'google:v1:-:zh-Hans');
    expect(controller.page(1).value.bubbles.first.text, '谷歌最终:原文b0');
  });

  test('rerecognizeBubble increments ocrRevision and invalidates stale translations across source switches and version selection while preserving manual edit', () async {
    final tempDir = await Directory.systemTemp.createTemp('ocr_rev_test');
    addTearDown(() => tempDir.delete(recursive: true));

    final repo = InMemoryLayerRepository();
    final patchStore = PatchStore('${tempDir.path}/patches');
    final condition = FakeDeviceConditionProbe();
    addTearDown(condition.dispose);
    final ocr = _MutableOcr('旧台词');
    final bridge = _StubBridge();

    final service = ImageTranslateService(
      settingsStore: InMemorySettingsStore(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      ),
      secretStore: InMemorySecretStore(),
      repository: repo,
      patchStore: patchStore,
      modelAssets: ModelAssetsManager(
        modelsDir: '${tempDir.path}/models',
        specs: const [],
      ),
      nativeBridge: bridge,
      deviceCondition: condition,
      registry: ProviderRegistry(
        nativeBridge: bridge,
        secretStore: InMemorySecretStore(),
        googleProvider: GoogleProvider(
          translateFn: (text, {required from, required to}) async => '谷歌:$text',
        ),
        isWindowsOverride: false,
      ),
      scheduler: TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _StubDetector(),
        ocr: ocr,
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      ),
      initialSettings: const ImageTranslateSettings(
        prefetch: PrefetchPolicy.p1,
      ),
      requireModelsReadyOnDevice: false,
    );
    addTearDown(service.dispose);

    final controller = service.createReaderController(
      ReaderTranslateSession(
        gid: '500',
        galleryLanguage: 'japanese',
        images: _StubImages(count: 1),
      ),
    );
    addTearDown(controller.dispose);

    // Translate page 1 with system (ocrRevision 0 -> '系统译:旧台词') and google ('谷歌:旧台词').
    await controller.setEnabled(true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(controller.page(1).value.bubbles.first.text, '系统译:旧台词');

    await controller.switchSource('google');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(controller.page(1).value.bubbles.first.text, '谷歌:旧台词');

    // Re-recognize bubble b0 with updated OCR -> ocrRevision becomes 1.
    ocr.currentText = '新台词';
    await controller.rerecognizeBubble(1, 'b0');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(controller.page(1).value.bubbles.first.sourceText, '新台词');
    expect(controller.page(1).value.bubbles.first.text, '谷歌:新台词');

    // Attempting to select stale google version 0 (ocrRevision 0) MUST NOT display '谷歌:旧台词'.
    await controller.selectVersion(1, 'b0', 0);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(controller.page(1).value.bubbles.first.text, '谷歌:新台词');

    // Switching back to 'system' MUST NOT serve stale '系统译:旧台词'; it re-translates new OCR!
    await controller.switchSource('system');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(controller.page(1).value.bubbles.first.text, '系统译:新台词');

    // Manual edit pin still overrides everything even if OCR increments again.
    await controller.editBubble(1, 'b0', '用户手改最高优先级');
    ocr.currentText = '第三次台词';
    await repo.updateBubbleOcr(
      'eh:0000000001',
      bubbleId: 'b0',
      sourceText: '第三次台词',
    );
    await controller.switchSource('google');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(controller.page(1).value.bubbles.first.text, '用户手改最高优先级');
  });

  test('consecutive force retranslate on same page/source guards UI/events/errors by jobId while caching late result', () async {
    final tempDir = await Directory.systemTemp.createTemp('force_retrans_race');
    addTearDown(() => tempDir.delete(recursive: true));

    final repo = InMemoryLayerRepository();
    final patchStore = PatchStore('${tempDir.path}/patches');
    final condition = FakeDeviceConditionProbe();
    addTearDown(condition.dispose);

    final firstStarted = Completer<void>();
    final firstGate = Completer<void>();
    final secondStarted = Completer<void>();
    var callIdx = 0;

    final queuedBridge = _SequencedBridge((texts) async {
      final n = ++callIdx;
      if (n == 1) {
        if (!firstStarted.isCompleted) {
          firstStarted.complete();
        }
        await firstGate.future;
        return [for (final t in texts) '旧重译v1:$t'];
      }
      if (!secondStarted.isCompleted) {
        secondStarted.complete();
      }
      return [for (final t in texts) '新重译v2:$t'];
    });

    final service = ImageTranslateService(
      settingsStore: InMemorySettingsStore(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      ),
      secretStore: InMemorySecretStore(),
      repository: repo,
      patchStore: patchStore,
      modelAssets: ModelAssetsManager(
        modelsDir: '${tempDir.path}/models',
        specs: const [],
      ),
      nativeBridge: queuedBridge,
      deviceCondition: condition,
      registry: ProviderRegistry(
        nativeBridge: queuedBridge,
        secretStore: InMemorySecretStore(),
        isWindowsOverride: false,
      ),
      scheduler: TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _StubDetector(),
        ocr: _StubOcr(),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      ),
      initialSettings: const ImageTranslateSettings(
        prefetch: PrefetchPolicy.p1,
      ),
      requireModelsReadyOnDevice: false,
    );
    addTearDown(service.dispose);

    final controller = service.createReaderController(
      ReaderTranslateSession(
        gid: '601',
        galleryLanguage: 'japanese',
        images: _StubImages(count: 1),
      ),
    );
    addTearDown(controller.dispose);

    final events = <ReaderTranslateEvent>[];
    final sub = controller.events.listen(events.add);
    addTearDown(sub.cancel);

    await controller.setEnabled(true);
    await firstStarted.future;

    // Trigger a second forced retranslate on the SAME page & SAME source while
    // job #1 is still in-flight.
    final secondFuture = controller.retranslatePage(1);
    await secondStarted.future;
    await secondFuture;

    expect(controller.page(1).value.phase, PageTranslatePhase.ready);
    expect(controller.page(1).value.bubbles.first.text, '新重译v2:原文b0');
    final revealedAfterSecond = events.whereType<PageRevealed>().length;
    final bubbleRevealedAfterSecond = events.whereType<BubbleRevealed>().length;

    // Now let the older job #1 finish late: because forceRetranslate cancelled
    // job #1's token on preemption, it must NOT overwrite page(1) UI, emit
    // stale reveal events, or overwrite cached `current` back to stale v1.
    firstGate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(controller.page(1).value.bubbles.first.text, '新重译v2:原文b0');
    expect(controller.page(1).value.failure, isNull);
    expect(events.whereType<PageRevealed>().length, revealedAfterSecond);
    expect(
      events.whereType<BubbleRevealed>().length,
      bubbleRevealedAfterSecond,
    );

    final cachedLayer = (await repo.getLayer('eh:0000000001'))!;
    final sysResult = cachedLayer.results['system:v1:-:zh-Hans']!;
    expect(sysResult.versions.length, 1);
    expect(sysResult.currentVersion.texts['b0'], '新重译v2:原文b0');
  });

  test('A -> B -> A rapid switch prevents stale A job (or its failure) from overwriting newer A job while caching B silently', () async {
    final tempDir = await Directory.systemTemp.createTemp('aba_switch_race');
    addTearDown(() => tempDir.delete(recursive: true));

    final repo = InMemoryLayerRepository();
    final patchStore = PatchStore('${tempDir.path}/patches');
    final condition = FakeDeviceConditionProbe();
    addTearDown(condition.dispose);

    final a1Started = Completer<void>();
    final a1Gate = Completer<void>();
    final bStarted = Completer<void>();
    final bGate = Completer<void>();
    final a2Finished = Completer<void>();
    var aCallCount = 0;

    final bridge = _SequencedBridge((texts) async {
      final n = ++aCallCount;
      if (n == 1) {
        if (!a1Started.isCompleted) {
          a1Started.complete();
        }
        await a1Gate.future;
        // Simulate stale A job failing late to ensure errors are also dropped!
        throw const NetworkFailed();
      }
      final res = [for (final t in texts) 'A新任务:$t'];
      if (!a2Finished.isCompleted) {
        a2Finished.complete();
      }
      return res;
    });

    final googleProvider = GoogleProvider(
      translateFn: (text, {required from, required to}) async {
        if (!bStarted.isCompleted) {
          bStarted.complete();
        }
        await bGate.future;
        return 'B后台落缓存:$text';
      },
    );

    final service = ImageTranslateService(
      settingsStore: InMemorySettingsStore(
        const ImageTranslateSettings(prefetch: PrefetchPolicy.p1),
      ),
      secretStore: InMemorySecretStore(),
      repository: repo,
      patchStore: patchStore,
      modelAssets: ModelAssetsManager(
        modelsDir: '${tempDir.path}/models',
        specs: const [],
      ),
      nativeBridge: bridge,
      deviceCondition: condition,
      registry: ProviderRegistry(
        nativeBridge: bridge,
        secretStore: InMemorySecretStore(),
        googleProvider: googleProvider,
        isWindowsOverride: false,
      ),
      scheduler: TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _StubDetector(),
        ocr: _StubOcr(),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      ),
      initialSettings: const ImageTranslateSettings(
        prefetch: PrefetchPolicy.p1,
      ),
      requireModelsReadyOnDevice: false,
    );
    addTearDown(service.dispose);

    final controller = service.createReaderController(
      ReaderTranslateSession(
        gid: '602',
        galleryLanguage: 'japanese',
        images: _StubImages(count: 1),
      ),
    );
    addTearDown(controller.dispose);

    final events = <ReaderTranslateEvent>[];
    final sub = controller.events.listen(events.add);
    addTearDown(sub.cancel);

    // 1. Start on A (stale job A1 blocks).
    await controller.setEnabled(true);
    await a1Started.future;

    // 2. Switch A -> B (job B starts and blocks).
    await controller.switchSource('google');
    await bStarted.future;

    // 3. Rapidly switch B -> A (fresh job A2 runs and completes immediately).
    await controller.switchSource('system');
    await a2Finished.future;
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(controller.page(1).value.phase, PageTranslatePhase.ready);
    expect(controller.page(1).value.resultKey, 'system:v1:-:zh-Hans');
    expect(controller.page(1).value.bubbles.first.text, 'A新任务:原文b0');
    expect(controller.page(1).value.failure, isNull);
    final revealedCount = events.whereType<PageRevealed>().length;

    // 4. Now release BOTH stale A1 (throws NetworkFailed) and stale B (succeeds).
    a1Gate.complete();
    bGate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    // UI must stay on A2's clean result, with no error notice or extra reveal!
    expect(controller.page(1).value.phase, PageTranslatePhase.ready);
    expect(controller.page(1).value.resultKey, 'system:v1:-:zh-Hans');
    expect(controller.page(1).value.bubbles.first.text, 'A新任务:原文b0');
    expect(controller.page(1).value.failure, isNull);
    expect(controller.snapshot.value.notice, isNot(isA<SuggestSwitchSource>()));
    expect(events.whereType<PageRevealed>().length, revealedCount);

    // B's late translation was still silently persisted in cache.
    final cachedLayer = (await repo.getLayer('eh:0000000001'))!;
    expect(
      cachedLayer.results['google:v1:-:zh-Hans']?.currentVersion.texts['b0'],
      'B后台落缓存:原文b0',
    );
  });

  test('changing targetLang mid-flight reschedules active visible page and ignores stale targetLang completion', () async {
    final tempDir = await Directory.systemTemp.createTemp('target_lang_race');
    addTearDown(() => tempDir.delete(recursive: true));

    final repo = InMemoryLayerRepository();
    final patchStore = PatchStore('${tempDir.path}/patches');
    final condition = FakeDeviceConditionProbe();
    addTearDown(condition.dispose);

    final zhStarted = Completer<void>();
    final zhGate = Completer<void>();
    final enCompleted = Completer<void>();

    final langBridge = _TargetLangGatedBridge((to, texts) async {
      if (to == 'zh-Hans') {
        if (!zhStarted.isCompleted) {
          zhStarted.complete();
        }
        await zhGate.future;
        return [for (final t in texts) '旧中文:$t'];
      }
      final out = [for (final t in texts) 'EN($to):$t'];
      if (!enCompleted.isCompleted) {
        enCompleted.complete();
      }
      return out;
    });

    final service = ImageTranslateService(
      settingsStore: InMemorySettingsStore(
        const ImageTranslateSettings(
          targetLang: 'zh-Hans',
          prefetch: PrefetchPolicy.p1,
        ),
      ),
      secretStore: InMemorySecretStore(),
      repository: repo,
      patchStore: patchStore,
      modelAssets: ModelAssetsManager(
        modelsDir: '${tempDir.path}/models',
        specs: const [],
      ),
      nativeBridge: langBridge,
      deviceCondition: condition,
      registry: ProviderRegistry(
        nativeBridge: langBridge,
        secretStore: InMemorySecretStore(),
        isWindowsOverride: false,
      ),
      scheduler: TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _StubDetector(),
        ocr: _StubOcr(),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      ),
      initialSettings: const ImageTranslateSettings(
        targetLang: 'zh-Hans',
        prefetch: PrefetchPolicy.p1,
      ),
      requireModelsReadyOnDevice: false,
    );
    addTearDown(service.dispose);

    final controller = service.createReaderController(
      ReaderTranslateSession(
        gid: '603',
        galleryLanguage: 'japanese',
        images: _StubImages(count: 2),
      ),
    );
    addTearDown(controller.dispose);

    final events = <ReaderTranslateEvent>[];
    final sub = controller.events.listen(events.add);
    addTearDown(sub.cancel);

    // 1. Enable translation with targetLang == 'zh-Hans'; job blocks mid-flight.
    await controller.setEnabled(true);
    await zhStarted.future;

    // 2. Change targetLang to 'en' while 'zh-Hans' is still running.
    //    Controller must automatically reschedule visible page 1 for 'en'.
    await service.updateSettings((s) => s.copyWith(targetLang: 'en'));
    await enCompleted.future;
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(controller.page(1).value.phase, PageTranslatePhase.ready);
    expect(controller.page(1).value.resultKey, 'system:v1:-:en');
    expect(controller.page(1).value.bubbles.first.text, 'EN(en):原文b0');
    final revealedAfterEn = events.whereType<PageRevealed>().length;

    // 3. Release the old 'zh-Hans' job -> must NOT overwrite UI or emit events,
    //    while still silently caching the 'zh-Hans' result.
    zhGate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(controller.page(1).value.phase, PageTranslatePhase.ready);
    expect(controller.page(1).value.resultKey, 'system:v1:-:en');
    expect(controller.page(1).value.bubbles.first.text, 'EN(en):原文b0');
    expect(events.whereType<PageRevealed>().length, revealedAfterEn);

    final cached = (await repo.getLayer('eh:0000000001'))!;
    expect(
      cached.results['system:v1:-:zh-Hans']?.currentVersion.texts['b0'],
      '旧中文:原文b0',
    );
    expect(
      cached.results['system:v1:-:en']?.currentVersion.texts['b0'],
      'EN(en):原文b0',
    );
  });
}

class _TargetLangGatedBridge implements NativeTranslateBridge {
  _TargetLangGatedBridge(this._handler);

  final Future<List<String>> Function(String to, List<String> texts) _handler;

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
    return _handler(to, texts);
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _SequencedBridge implements NativeTranslateBridge {
  _SequencedBridge(this._handler);

  final Future<List<String>> Function(List<String> texts) _handler;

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
    return _handler(texts);
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _GatedBridge implements NativeTranslateBridge {
  _GatedBridge({required this.onStart, required this.gate});

  final void Function() onStart;
  final Future<void> Function() gate;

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
    onStart();
    await gate();
    return [for (final t in texts) '系统旧源:$t'];
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _MutableOcr implements MangaOcrEngine {
  _MutableOcr(this.currentText);

  String currentText;

  @override
  String get id => 'mutable-ocr';

  @override
  bool get loaded => true;

  @override
  Future<void> load() async {}

  @override
  Future<void> unload() async {}

  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) async* {
    for (final c in crops) {
      yield OcrLine(c.bubbleId, currentText, 0.99);
    }
  }
}
