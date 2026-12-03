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
    List<String> texts,
  ) async {
    calls++;
    if (rateLimit) {
      throw const RateLimited(retryAfter: Duration(seconds: 10));
    }
    return [for (final t in texts) '系统译:$t'];
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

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
      loadBytes: () async => Uint8List(0),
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

  test('ReadingPace adapts window K (1-5) and degrades on thermal/lowPower/wifiOnly', () {
    var now = DateTime.utc(2026, 12, 3, 12, 0, 0);
    final pace = ReadingPace(clock: () => now);

    // Fast turns (~1.5s) -> K=5
    pace.recordTurn(fromSer: 1, toSer: 2);
    now = now.add(const Duration(milliseconds: 1500));
    pace.recordTurn(fromSer: 2, toSer: 3);
    now = now.add(const Duration(milliseconds: 1500));
    pace.recordTurn(fromSer: 3, toSer: 4);

    const nominal = DeviceCondition(DeviceThermal.nominal, false, true, false);
    expect(
      pace.effectiveWindow(
        policy: PrefetchPolicy.auto,
        condition: nominal,
        pauseOnLowPower: true,
        wifiOnly: false,
        isOfflineSource: false,
      ),
      5,
    );

    // Serious thermal clamps to 1; critical pauses to 0.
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
      1,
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
    await Future<void>.delayed(const Duration(milliseconds: 120));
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
          loadBytes: () async => Uint8List(0),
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
          loadBytes: () async => Uint8List(0),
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
}
