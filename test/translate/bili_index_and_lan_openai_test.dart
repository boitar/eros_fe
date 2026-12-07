import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart' as dio;
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/setting/image_translate/add_translate_api_page.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/translate/engine/model_assets.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
import 'package:eros_fe/translate/providers/cancel_token_impl.dart';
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

class _MockDioAdapter implements dio.HttpClientAdapter {
  _MockDioAdapter(this.handler);

  final Future<dio.ResponseBody> Function(
    dio.RequestOptions options,
    Future<void>? cancelFuture,
  )
  handler;

  final List<dio.RequestOptions> recordedRequests = <dio.RequestOptions>[];
  int closeCount = 0;

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    recordedRequests.add(options);
    return handler(options, cancelFuture);
  }

  @override
  void close({bool force = false}) {
    closeCount++;
  }
}

class _TrackingCancelToken extends SimpleCancelToken {
  int addedListeners = 0;
  int removedListeners = 0;

  @override
  void addListener(VoidCallback listener) {
    addedListeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    removedListeners++;
    super.removeListener(listener);
  }
}

class _StubBridge implements NativeTranslateBridge {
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
    return texts.map((t) => 'sys:$t').toList();
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _StubProbe implements DeviceConditionProbe {
  @override
  DeviceCondition get current =>
      const DeviceCondition(DeviceThermal.nominal, false, true, false);

  @override
  Stream<DeviceCondition> get changes => const Stream.empty();

  @override
  Future<void> excludeFromBackup(String path) async {}
}

class _FixedDetector implements BubbleDetector {
  @override
  String get id => 'fixed-det';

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
      const DetectionResult(<DetectedBox>[
        DetectedBox(
          Rect.fromLTRB(0.15, 0.15, 0.75, 0.65),
          DetectedClass.bubble,
          0.95,
        ),
        DetectedBox(
          Rect.fromLTRB(0.22, 0.22, 0.68, 0.58),
          DetectedClass.textBubble,
          0.95,
        ),
      ], Duration(milliseconds: 5));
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
    for (var i = 0; i < crops.length; i++) {
      yield OcrLine(crops[i].bubbleId, 'おはよう$i', 0.95, decoderSteps: 4);
    }
  }
}

class _TinyImageSource implements ReaderImageSource {
  _TinyImageSource(this._pngBytes, {this.fileCount = 3});

  final Uint8List _pngBytes;

  @override
  final int fileCount;

  @override
  List<int> groupOf(int ser) => <int>[ser];

  @override
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel}) async =>
      TranslateImageRef(
        imageKey: 'img-$ser',
        ser: ser,
        loadBytes: () async => _pngBytes,
      );
}

Uint8List _makeTinyPng() {
  final image = img.Image(width: 32, height: 32);
  img.fill(image, color: img.ColorRgb8(255, 255, 255));
  return Uint8List.fromList(img.encodePng(image));
}

dio.ResponseBody _jsonResponse(String body, {int statusCode = 200}) =>
    dio.ResponseBody.fromString(
      body,
      statusCode,
      headers: <String, List<String>>{
        dio.Headers.contentTypeHeader: <String>[dio.Headers.jsonContentType],
      },
    );

Widget _wrapApp(Widget home, {Locale locale = const Locale('zh', 'CN')}) =>
    CupertinoApp(
      locale: locale,
      supportedLocales: L10n.delegate.supportedLocales,
      localizationsDelegates: const [
        L10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: home,
    );

class _HostWithBili extends FakeImageTranslateHost {
  _HostWithBili({required super.initialSettings, super.sourceTestResult});

  final List<TranslateSourceDraft> testedDrafts = <TranslateSourceDraft>[];

  @override
  Future<List<SourceMenuEntry>> listSources() async {
    final biliEntry = SourceMenuEntry(
      TranslateSourceConfig(
        id: BiliIndexProvider.sourceId,
        kind: TranslateSourceKind.biliIndex,
        displayName: 'Bilibili Index',
        builtin: true,
        cost: TranslateCostTier.free,
        endpoint: Uri.parse(BiliIndexProvider.defaultBaseUrl),
        model: settings.value.biliModel,
      ),
      SourcePageStatus.notYet,
    );
    final base = await super.listSources();
    final byId = <String, SourceMenuEntry>{
      for (final e in base) e.config.id: e,
      BiliIndexProvider.sourceId: biliEntry,
    };
    return <SourceMenuEntry>[
      for (final id in {...settings.value.sourceOrder, ...byId.keys})
        if (byId[id] case final entry?) entry,
    ];
  }

  @override
  Future<SourceTestResult> testSource(
    TranslateSourceDraft draft, {
    String? apiKey,
    String? existingSourceId,
  }) async {
    testedDrafts.add(draft);
    return super.testSource(
      draft,
      apiKey: apiKey,
      existingSourceId: existingSourceId,
    );
  }
}

void main() {
  group('Part 1: BiliIndexProvider protocol, sanitization, fallback & errors', () {
    test('sends User-Agent without Authorization, uses instTrans + enable_thinking:false, no image_url, and separates resultKey by model', () async {
      final adapter = _MockDioAdapter((options, _) async {
        return _jsonResponse(
          '{"choices":[{"message":{"content":"[0] 早上好\\n[1] 真的假的！？"}}]}',
        );
      });
      final client = dio.Dio()..httpClientAdapter = adapter;
      final provider9b = BiliIndexProvider(
        model: BiliIndexProvider.defaultModel,
        httpClient: client,
      );
      final provider35b = BiliIndexProvider(
        model: BiliIndexProvider.largeModel,
        httpClient: client,
      );

      expect(provider9b.config.id, 'bili');
      expect(provider9b.config.kind, TranslateSourceKind.biliIndex);
      expect(provider9b.config.cost, TranslateCostTier.free);
      expect(provider9b.config.autoAllowed, isTrue);
      expect(
        provider9b.resultKeyFor('zh-Hans'),
        'bili:Index-Translate-9B:inst-line-v1:zh-Hans',
      );
      expect(
        provider35b.resultKeyFor('zh-Hans'),
        'bili:Index-Translate-35B-A3B:inst-line-v1:zh-Hans',
      );
      expect(
        provider9b.resultKeyFor('zh-Hans'),
        isNot(provider35b.resultKeyFor('zh-Hans')),
      );
      expect(
        (await provider9b.availability(from: 'ja', to: 'zh-Hans')).status,
        TranslateAvailabilityStatus.ready,
      );
      expect(
        await provider9b.estimateCostCny(
          const TranslatePageRequest(
            gid: 'g',
            ser: 1,
            from: 'ja',
            to: 'zh-Hans',
            segments: [SourceSegment('b0', 'おはよう', BubbleKind.dialogue)],
          ),
        ),
        0.0,
      );

      var dispatchedCount = 0;
      final chunks = await provider9b
          .translatePage(
            TranslatePageRequest(
              gid: 'g1',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: const [
                SourceSegment('b0', 'おはよう\r\nございます', BubbleKind.dialogue),
                SourceSegment('b1', 'マジかよ！？', BubbleKind.dialogue),
              ],
              requestTimeoutSeconds: 45,
              onRequestDispatched: () => dispatchedCount++,
            ),
          )
          .toList();

      expect(dispatchedCount, 1);
      expect(chunks.map((c) => (c.bubbleId, c.text)).toList(), [
        ('b0', '早上好'),
        ('b1', '真的假的！？'),
      ]);
      expect(adapter.recordedRequests, hasLength(1));
      final req = adapter.recordedRequests.single;
      expect(
        req.uri.toString(),
        'https://index-translate.bilibili.com/v1/chat/completions',
      );
      expect(req.headers['User-Agent'], BiliIndexProvider.userAgent);
      expect(req.headers.containsKey('Authorization'), isFalse);
      expect(req.receiveTimeout, const Duration(seconds: 45));

      final body = req.data! as Map<String, Object?>;
      expect(body['model'], 'Index-Translate-9B');
      expect(body['temperature'], 0);
      expect(body['chat_template_kwargs'], {'enable_thinking': false});
      final messages = body['messages']! as List<Object?>;
      expect(messages, hasLength(1));
      final userMsg = messages.single! as Map<Object?, Object?>;
      expect(userMsg['role'], 'user');
      final content = userMsg['content']! as String;
      expect(content, contains('[0] おはよう ございます'));
      expect(content, contains('[1] マジかよ！？'));
      expect(content.contains('image_url'), isFalse);
      expect(body.toString().contains('image_url'), isFalse);
    });

    test('parses fullwidth 【i】 numbering, strips closed/unclosed <think> and markdown fences', () {
      const segs = [
        SourceSegment('b0', 'おはよう', BubbleKind.dialogue),
        SourceSegment('b1', 'ありがとう', BubbleKind.dialogue),
      ];

      final withThinkAndFence = BiliIndexProvider.parseNumberedLines(
        '<think>internal reasoning</think>\n```text\n【0】 早上好\n  [1] 谢谢你\n```',
        segs,
      );
      expect(withThinkAndFence, ['早上好', '谢谢你']);

      final withUnclosedThinkTail = BiliIndexProvider.parseNumberedLines(
        '[0] 早上好\n[1] 谢谢你\n<think>trailing unclosed reasoning',
        segs,
      );
      expect(withUnclosedThinkTail, ['早上好', '谢谢你']);

      final withStrayCloseThink = BiliIndexProvider.parseNumberedLines(
        'leading stray thinking</think>\n[0] 早上好\n[1] 谢谢你',
        segs,
      );
      expect(withStrayCloseThink, ['早上好', '谢谢你']);

      // Strict rejections: duplicate, out-of-range, missing, empty translation.
      expect(
        BiliIndexProvider.parseNumberedLines('[0] A\n[0] B', segs),
        isNull,
      );
      expect(
        BiliIndexProvider.parseNumberedLines('[0] A\n[2] B', segs),
        isNull,
      );
      expect(BiliIndexProvider.parseNumberedLines('[0] A', segs), isNull);
      expect(
        BiliIndexProvider.parseNumberedLines('[0] A\n[1]   ', segs),
        isNull,
      );
    });

    test('falls back to per-bubble translation on missing/duplicate/out-of-range numbering', () async {
      var call = 0;
      final adapter = _MockDioAdapter((options, _) async {
        call++;
        if (call == 1) {
          // Missing [1] -> triggers per-bubble fallback.
          return _jsonResponse(
            '{"choices":[{"message":{"content":"[0] 只有第一句"}}]}',
          );
        }
        if (call == 2) {
          return _jsonResponse(
            '{"choices":[{"message":{"content":"<think>hmm</think>第一句"}}]}',
          );
        }
        return _jsonResponse('{"choices":[{"message":{"content":"第二句"}}]}');
      });
      final provider = BiliIndexProvider(
        httpClient: dio.Dio()..httpClientAdapter = adapter,
      );

      final chunks = await provider
          .translatePage(
            const TranslatePageRequest(
              gid: 'g1',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [
                SourceSegment('b0', '最初', BubbleKind.dialogue),
                SourceSegment('b1', '次', BubbleKind.dialogue),
              ],
            ),
          )
          .toList();

      expect(call, 3);
      expect(chunks.map((c) => (c.bubbleId, c.text)).toList(), [
        ('b0', '第一句'),
        ('b1', '第二句'),
      ]);
    });

    test('NEVER falls back to per-bubble on 429, 412, 500/502/503/504, timeout, or network error', () async {
      final cases = <(int?, dio.DioExceptionType, Matcher)>[
        (429, dio.DioExceptionType.badResponse, isA<RateLimited>()),
        (412, dio.DioExceptionType.badResponse, isA<SourceUnavailable>()),
        (500, dio.DioExceptionType.badResponse, isA<SourceUnavailable>()),
        (502, dio.DioExceptionType.badResponse, isA<SourceUnavailable>()),
        (503, dio.DioExceptionType.badResponse, isA<SourceUnavailable>()),
        (504, dio.DioExceptionType.badResponse, isA<SourceUnavailable>()),
        (null, dio.DioExceptionType.receiveTimeout, isA<RequestTimedOut>()),
        (null, dio.DioExceptionType.connectionError, isA<NetworkFailed>()),
      ];

      for (final (status, type, matcher) in cases) {
        var calls = 0;
        final adapter = _MockDioAdapter((options, _) async {
          calls++;
          throw dio.DioException(
            requestOptions: options,
            type: type,
            response: status == null
                ? null
                : dio.Response<Object?>(
                    requestOptions: options,
                    statusCode: status,
                    statusMessage: 'Error $status',
                  ),
          );
        });
        final provider = BiliIndexProvider(
          httpClient: dio.Dio()..httpClientAdapter = adapter,
        );
        await expectLater(
          provider
              .translatePage(
                const TranslatePageRequest(
                  gid: 'g',
                  ser: 1,
                  from: 'ja',
                  to: 'zh-Hans',
                  segments: [
                    SourceSegment('b0', '一', BubbleKind.dialogue),
                    SourceSegment('b1', '二', BubbleKind.dialogue),
                  ],
                ),
              )
              .toList(),
          throwsA(matcher),
        );
        expect(
          calls,
          1,
          reason: 'status=$status type=$type must not fan out per-bubble',
        );
      }
    });

    test('honors requestTimeoutSeconds == 0 as Duration.zero, shouldDispatch gate, and cleans up cancel listener', () async {
      final adapter = _MockDioAdapter((options, _) async {
        return _jsonResponse('{"choices":[{"message":{"content":"你好"}}]}');
      });
      final provider = BiliIndexProvider(
        httpClient: dio.Dio()..httpClientAdapter = adapter,
      );

      // 1. shouldDispatch == false aborts before sending HTTP request.
      var dispatched = 0;
      final blockedToken = _TrackingCancelToken();
      await expectLater(
        provider
            .translatePage(
              TranslatePageRequest(
                gid: 'g',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: const [
                  SourceSegment('b0', 'こんにちは', BubbleKind.dialogue),
                ],
                shouldDispatch: () => false,
                onRequestDispatched: () => dispatched++,
              ),
              cancel: blockedToken,
            )
            .toList(),
        throwsA(isA<TranslateCancelled>()),
      );
      expect(dispatched, 0);
      expect(adapter.recordedRequests, isEmpty);
      expect(blockedToken.addedListeners, blockedToken.removedListeners);

      // 2. requestTimeoutSeconds == 0 passes Duration.zero and removes listener.
      final okToken = _TrackingCancelToken();
      final chunks = await provider
          .translatePage(
            TranslatePageRequest(
              gid: 'g',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: const [
                SourceSegment('b0', 'こんにちは', BubbleKind.dialogue),
              ],
              requestTimeoutSeconds: 0,
              onRequestDispatched: () => dispatched++,
            ),
            cancel: okToken,
          )
          .toList();
      expect(chunks.single.text, '你好');
      expect(dispatched, 1);
      expect(adapter.recordedRequests.single.receiveTimeout, Duration.zero);
      expect(adapter.recordedRequests.single.sendTimeout, Duration.zero);
      expect(okToken.addedListeners, 1);
      expect(okToken.removedListeners, 1);

      // 3. Cancelling in-flight bridges to dioCancel and cleans up listener.
      final inFlightStarted = Completer<void>();
      final cancelAdapter = _MockDioAdapter((options, cancelFuture) async {
        inFlightStarted.complete();
        await cancelFuture;
        throw dio.DioException(
          requestOptions: options,
          type: dio.DioExceptionType.cancel,
        );
      });
      final cancelProvider = BiliIndexProvider(
        httpClient: dio.Dio()..httpClientAdapter = cancelAdapter,
      );
      final cancelToken = _TrackingCancelToken();
      final future = cancelProvider
          .translatePage(
            const TranslatePageRequest(
              gid: 'g',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [SourceSegment('b0', 'こんにちは', BubbleKind.dialogue)],
            ),
            cancel: cancelToken,
          )
          .toList();
      await inFlightStarted.future;
      cancelToken.cancel();
      await expectLater(future, throwsA(isA<TranslateCancelled>()));
      expect(cancelToken.addedListeners, 1);
      expect(cancelToken.removedListeners, 1);

      // 4. testConnection returns ok=true with translated text.
      final testRes = await provider.testConnection(
        sample: 'こんにちは',
        from: 'ja',
        to: 'zh-Hans',
      );
      expect(testRes.ok, isTrue);
      expect(testRes.translated, '你好');
    });
  });

  group('Part 2: Settings, ProviderRegistry, Service & ReaderController', () {
    test('ImageTranslateSettings.biliModel defaults, legacy JSON compat, normalization, equality & ProviderRegistry switching', () {
      const defaults = ImageTranslateSettings();
      expect(defaults.biliModel, 'Index-Translate-9B');
      expect(defaults.sourceOrder, ['system', 'google', 'bili']);

      // Legacy JSON missing biliModel falls back to default.
      final legacy = ImageTranslateSettings.fromJson(const {
        'targetLang': 'zh-Hans',
        'sourceOrder': ['system', 'google'],
      });
      expect(legacy.biliModel, 'Index-Translate-9B');
      expect(legacy.sourceOrder, ['system', 'google']);

      // Unknown biliModel normalizes to default in fromJson and copyWith.
      final unknownJson = ImageTranslateSettings.fromJson(const {
        'biliModel': 'Index-Translate-999B',
      });
      expect(unknownJson.biliModel, 'Index-Translate-9B');
      expect(
        defaults.copyWith(biliModel: 'unknown').biliModel,
        'Index-Translate-9B',
      );

      final large = defaults.copyWith(biliModel: 'Index-Translate-35B-A3B');
      expect(large.biliModel, 'Index-Translate-35B-A3B');
      expect(large == defaults, isFalse);
      expect(large.hashCode == defaults.hashCode, isFalse);
      expect(ImageTranslateSettings.fromJson(large.toJson()), large);

      // ProviderRegistry switches cached BiliIndexProvider on model change
      // and appends bili for legacy sourceOrder.
      final registry = ProviderRegistry(
        nativeBridge: _StubBridge(),
        secretStore: InMemorySecretStore(),
        isWindowsOverride: false,
      );
      final p1 = registry.findById('bili', legacy)!;
      expect(p1.config.model, 'Index-Translate-9B');
      expect(registry.orderedProviders(legacy).map((p) => p.config.id), [
        'system',
        'google',
        'bili',
      ]);

      final p2 = registry.findById('bili', large)!;
      expect(p2.config.model, 'Index-Translate-35B-A3B');
      expect(p2.resultKeyFor('zh-Hans'), isNot(p1.resultKeyFor('zh-Hans')));
      expect(
        registry
            .suggestFreeFallback(failedId: 'bili', settings: large)
            ?.config
            .id,
        'google',
      );
    });

    test('ImageTranslateService.testSource invokes BiliIndexProvider with selected model', () async {
      final tempDir = await Directory.systemTemp.createTemp('bili_svc_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final adapter = _MockDioAdapter((options, _) async {
        return _jsonResponse('{"choices":[{"message":{"content":"今天天气真好"}}]}');
      });
      final http = dio.Dio()..httpClientAdapter = adapter;
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final svc = ImageTranslateService(
        settingsStore: InMemorySettingsStore(),
        secretStore: InMemorySecretStore(),
        repository: repo,
        patchStore: patchStore,
        modelAssets: ModelAssetsManager(
          modelsDir: '${tempDir.path}/models',
          specs: const [],
          allowUnverifiedForTest: true,
        ),
        nativeBridge: _StubBridge(),
        deviceCondition: _StubProbe(),
        registry: ProviderRegistry(
          nativeBridge: _StubBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: http,
          isWindowsOverride: false,
        ),
        scheduler: TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _FixedDetector(),
          ocr: _FixedOcr(),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        ),
        httpClient: http,
      );

      final res = await svc.testSource(
        TranslateSourceDraft(
          kind: TranslateSourceKind.biliIndex,
          displayName: 'Bilibili Index',
          endpoint: Uri.parse(BiliIndexProvider.defaultBaseUrl),
          model: BiliIndexProvider.largeModel,
        ),
      );
      expect(res.ok, isTrue);
      expect(res.translated, '今天天气真好');
      final body =
          adapter.recordedRequests.single.data! as Map<String, Object?>;
      expect(body['model'], BiliIndexProvider.largeModel);
    });

    test('ReaderTranslateControllerImpl reschedules on biliModel switch and suggests google when bili fails', () async {
      final tempDir = await Directory.systemTemp.createTemp('bili_ctrl_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final modelsRequested = <String>[];
      var failNextWith504 = false;
      final adapter = _MockDioAdapter((options, _) async {
        if (failNextWith504) {
          throw dio.DioException(
            requestOptions: options,
            type: dio.DioExceptionType.badResponse,
            response: dio.Response<Object?>(
              requestOptions: options,
              statusCode: 504,
              statusMessage: 'Gateway Timeout',
            ),
          );
        }
        final body = options.data! as Map<String, Object?>;
        final model = body['model']! as String;
        modelsRequested.add(model);
        return _jsonResponse(
          '{"choices":[{"message":{"content":"translated-$model"}}]}',
        );
      });
      final http = dio.Dio()..httpClientAdapter = adapter;
      final settings = ValueNotifier<ImageTranslateSettings>(
        const ImageTranslateSettings(
          sourceOrder: ['bili', 'google', 'system'],
          biliModel: BiliIndexProvider.defaultModel,
          prefetch: PrefetchPolicy.p1,
        ),
      );
      final modelState = ValueNotifier<ModelDownloadState>(
        const ModelDownloadState(ModelPhase.ready),
      );
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final registry = ProviderRegistry(
        nativeBridge: _StubBridge(),
        secretStore: InMemorySecretStore(),
        httpClient: http,
        isWindowsOverride: false,
      );
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _FixedDetector(),
        ocr: _FixedOcr(),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'g-bili',
          galleryLanguage: 'ja',
          images: _TinyImageSource(_makeTinyPng(), fileCount: 2),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: registry,
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 1,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      await controller.setEnabled(true, sourceId: 'bili');
      // Wait for initial 9B translation of page 1 to become ready.
      for (var i = 0; i < 40; i++) {
        if (controller.page(1).value.phase == PageTranslatePhase.ready) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(controller.page(1).value.phase, PageTranslatePhase.ready);
      expect(
        controller.page(1).value.resultKey,
        contains(BiliIndexProvider.defaultModel),
      );

      // Switch biliModel to 35B-A3B while activeSourceId == 'bili' & enabled.
      settings.value = settings.value.copyWith(
        biliModel: BiliIndexProvider.largeModel,
      );
      for (var i = 0; i < 40; i++) {
        if (controller.page(1).value.phase == PageTranslatePhase.ready &&
            (controller.page(1).value.resultKey ?? '').contains(
              BiliIndexProvider.largeModel,
            )) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(
        controller.page(1).value.resultKey,
        contains(BiliIndexProvider.largeModel),
      );
      expect(modelsRequested, contains(BiliIndexProvider.defaultModel));
      expect(modelsRequested, contains(BiliIndexProvider.largeModel));
      final biliMenuEntry = controller.snapshot.value.sources.firstWhere(
        (e) => e.config.id == 'bili',
      );
      expect(biliMenuEntry.config.model, BiliIndexProvider.largeModel);

      // Now force 504 on bili and move to page 2 (uncached for 35B) ->
      // SuggestSwitchSource should suggest 'google'.
      failNextWith504 = true;
      await controller.retranslatePage(2);
      for (var i = 0; i < 40; i++) {
        if (controller.snapshot.value.notice is SuggestSwitchSource) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      final notice = controller.snapshot.value.notice;
      expect(notice, isA<SuggestSwitchSource>());
      final switchNotice = notice! as SuggestSwitchSource;
      expect(switchNotice.failedSourceId, 'bili');
      expect(switchNotice.suggestedSourceId, 'google');
    });
  });

  group('Part 3: _BiliIndexSourcePage & AddTranslateApiPage UI', () {
    testWidgets(
      'opens _BiliIndexSourcePage, switches 9B -> 35B-A3B, persists setting, and tests with selected model',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(430, 1200);
        addTearDown(tester.view.reset);

        final host = _HostWithBili(
          initialSettings: const ImageTranslateSettings(
            sourceOrder: ['system', 'google', 'bili'],
            biliModel: BiliIndexProvider.defaultModel,
          ),
          sourceTestResult: const SourceTestResult(
            ok: true,
            sample: '今日はいい天気ですね',
            translated: '今天天气真好呀',
            latency: Duration(milliseconds: 420),
          ),
        );
        addTearDown(host.dispose);

        await tester.pumpWidget(
          _wrapApp(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pumpAndSettle();

        final biliRow = find.byKey(
          const ValueKey<String>('img-tr-source-bili'),
        );
        // Scroll the sources header into view (same pattern as
        // image_translate_setting_page_test) so biliRow sits cleanly below the
        // translucent CupertinoNavigationBar.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('img-tr-edit-sources-btn')),
          200,
        );
        await tester.pumpAndSettle();
        expect(find.text('哔哩哔哩 Index'), findsOneWidget);
        expect(
          find.descendant(
            of: biliRow,
            matching: find.textContaining('Index-Translate-9B'),
          ),
          findsOneWidget,
        );

        // Tap row -> pushes _BiliIndexSourcePage.
        await tester.tap(biliRow);
        await tester.pumpAndSettle();

        final modelSelector = find.byKey(
          const ValueKey<String>('img-tr-bili-model-selector'),
        );
        expect(modelSelector, findsOneWidget);

        // Switch model to 35B-A3B via selector dialog/sheet.
        await tester.tap(modelSelector);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Index-Translate-35B-A3B（更大 · 偶发波动）'));
        await tester.pumpAndSettle();
        expect(host.settings.value.biliModel, BiliIndexProvider.largeModel);

        // Tap test translate button -> passes selected model 35B-A3B.
        await tester.tap(
          find.byKey(const ValueKey<String>('img-tr-run-test-translate-btn')),
        );
        await tester.pumpAndSettle();

        expect(host.testedDrafts, hasLength(1));
        expect(host.testedDrafts.single.kind, TranslateSourceKind.biliIndex);
        expect(host.testedDrafts.single.model, BiliIndexProvider.largeModel);
        expect(
          find.byKey(const ValueKey<String>('img-tr-test-translate-result')),
          findsOneWidget,
        );
        expect(find.textContaining('今天天气真好呀'), findsOneWidget);
      },
    );

    testWidgets(
      'AddTranslateApiPage shows optional key hint live for local/LAN OpenAI endpoints only',
      (tester) async {
        final host = FakeImageTranslateHost();
        addTearDown(host.dispose);

        await tester.pumpWidget(_wrapApp(AddTranslateApiPage(host: host)));
        await tester.pumpAndSettle();

        CupertinoTextField keyField() => tester.widget<CupertinoTextField>(
          find.byKey(const ValueKey<String>('add-api-key-field')),
        );

        // Default public OpenAI endpoint -> 'sk-…'.
        expect(keyField().placeholder, 'sk-…');

        // Enter localhost endpoint -> optional local/LAN hint.
        await tester.enterText(
          find.byKey(const ValueKey<String>('add-api-endpoint-field')),
          'http://127.0.0.1:11434/v1',
        );
        await tester.pump();
        expect(keyField().placeholder, '本机 / 局域网地址可留空');

        // Enter spoofed public domain -> reverts to 'sk-…'.
        await tester.enterText(
          find.byKey(const ValueKey<String>('add-api-endpoint-field')),
          'https://localhost.evil.com/v1',
        );
        await tester.pump();
        expect(keyField().placeholder, 'sk-…');

        // Enter LAN IP -> optional hint again.
        await tester.enterText(
          find.byKey(const ValueKey<String>('add-api-endpoint-field')),
          'http://192.168.1.50:1234/v1',
        );
        await tester.pump();
        expect(keyField().placeholder, '本机 / 局域网地址可留空');

        // Switch kind to DeepL -> reverts to 'sk-…'.
        await tester.tap(find.text('DeepL'));
        await tester.pumpAndSettle();
        expect(keyField().placeholder, 'sk-…');
      },
    );
  });

  group('Part 4: OpenAiCompatibleProvider local/LAN keyless support', () {
    test('isLocalOrLanEndpoint strictly validates local & private ranges', () {
      const allowed = <String>[
        'http://localhost:11434/v1',
        'https://LOCALHOST./v1',
        'http://ollama.localhost:11434/v1',
        'http://api.localhost:8000/v1',
        'http://mac-mini.local:1234/v1',
        'http://my-server.local:11434/v1',
        'http://127.0.0.1:11434/v1',
        'http://127.255.255.1:8080/v1',
        'http://10.0.0.1:8000/v1',
        'http://172.16.0.1:8000/v1',
        'http://172.31.255.254:8000/v1',
        'http://192.168.1.100:11434/v1',
        'http://169.254.10.20:8080/v1',
        'http://100.64.0.1:11434/v1',
        'http://100.127.255.254:11434/v1',
        'http://[::1]:11434/v1',
        'http://[fc00::1]:8080/v1',
        'http://[fd12:3456::1]:8080/v1',
        'http://[fe80::1]:8080/v1',
        'http://[fe80::1%25en0]/v1',
        'http://[fe80::1%25en0.local]/v1',
        'http://[::ffff:192.168.1.2]:8080/v1',
        'http://[::ffff:127.0.0.1]:8080/v1',
      ];
      for (final raw in allowed) {
        expect(
          OpenAiCompatibleProvider.isLocalOrLanEndpoint(Uri.parse(raw)),
          isTrue,
          reason: 'Expected local/LAN=true for $raw',
        );
      }

      const rejected = <String>[
        'https://localhost.evil.com/v1',
        'http://192.168.1.1.evil.com/v1',
        'http://172.15.0.1:8000/v1',
        'http://172.32.0.1:8000/v1',
        'http://100.63.255.255:8000/v1',
        'http://100.128.0.1:8000/v1',
        'http://8.8.8.8/v1',
        'https://api.openai.com/v1',
        'ftp://localhost/v1',
        'ws://localhost:11434/v1',
        'http://[::ffff:8.8.8.8]:8080/v1',
        'http://[2001:4860:4860::8888]/v1',
        'http://[2001:4860:4860::8888%25eth0.local]/v1',
        'http://[2001:4860:4860::8888%25eth0.localhost]/v1',
        'http://[::ffff:8.8.8.8%25eth0.local]/v1',
        'http://..local/v1',
        'http://foo..local/v1',
      ];
      for (final raw in rejected) {
        expect(
          OpenAiCompatibleProvider.isLocalOrLanEndpoint(Uri.parse(raw)),
          isFalse,
          reason: 'Expected local/LAN=false for $raw',
        );
      }
      expect(OpenAiCompatibleProvider.isLocalOrLanEndpoint(null), isFalse);
    });

    test('scoped public IPv6 ending with .local reports needsKey and throws AuthFailed when key is empty', () async {
      final spoofedProvider = OpenAiCompatibleProvider(
        config: TranslateSourceConfig(
          id: 'custom:spoof-ipv6-zone',
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'Spoofed IPv6 Zone',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.parse('http://[2001:4860:4860::8888%25eth0.local]/v1'),
          model: 'gpt-4o-mini',
        ),
        secretStore: InMemorySecretStore(),
        httpClient: dio.Dio()
          ..httpClientAdapter = _MockDioAdapter(
            (_, _) async => fail('Must not send HTTP request'),
          ),
      );

      expect(
        (await spoofedProvider.availability(from: 'ja', to: 'zh-Hans')).status,
        TranslateAvailabilityStatus.needsKey,
      );
      await expectLater(
        spoofedProvider
            .translatePage(
              const TranslatePageRequest(
                gid: 'g',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', 'テスト', BubbleKind.dialogue)],
              ),
            )
            .toList(),
        throwsA(isA<AuthFailed>()),
      );
    });

    test('local/LAN keyless provider reports ready, omits Authorization header, and preserves error details without empty-string redaction', () async {
      final adapter = _MockDioAdapter((options, _) async {
        return _jsonResponse(
          '{"choices":[{"message":{"content":"{\\"b0\\":\\"本地译文\\"}"}}]}',
        );
      });
      final localProvider = OpenAiCompatibleProvider(
        config: TranslateSourceConfig(
          id: 'custom:ollama',
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'Local Ollama',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.parse('http://192.168.1.20:11434/v1'),
          model: 'index-translate-9b',
        ),
        secretStore: InMemorySecretStore(),
        httpClient: dio.Dio()..httpClientAdapter = adapter,
      );

      expect(
        (await localProvider.availability(from: 'ja', to: 'zh-Hans')).status,
        TranslateAvailabilityStatus.ready,
      );

      final chunks = await localProvider
          .translatePage(
            const TranslatePageRequest(
              gid: 'g',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [SourceSegment('b0', 'テスト', BubbleKind.dialogue)],
            ),
          )
          .toList();
      expect(chunks.single.text, '本地译文');
      final headers = adapter.recordedRequests.single.headers;
      expect(headers.containsKey('Authorization'), isFalse);

      // Error path with empty key must not redact empty string ''.
      final errAdapter = _MockDioAdapter((options, _) async {
        throw dio.DioException(
          requestOptions: options,
          type: dio.DioExceptionType.badResponse,
          message: 'HTTP 502 Bad Gateway',
          response: dio.Response<Object?>(
            requestOptions: options,
            statusCode: 502,
          ),
        );
      });
      final errLocalProvider = OpenAiCompatibleProvider(
        config: localProvider.config,
        secretStore: InMemorySecretStore(),
        httpClient: dio.Dio()..httpClientAdapter = errAdapter,
      );
      await expectLater(
        errLocalProvider
            .translatePage(
              const TranslatePageRequest(
                gid: 'g',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', 'テスト', BubbleKind.dialogue)],
              ),
            )
            .toList(),
        throwsA(
          isA<SourceUnavailable>().having(
            (e) => e.reason,
            'reason',
            'HTTP 502 Bad Gateway',
          ),
        ),
      );
    });

    test(
      'public endpoint with empty key reports needsKey and throws AuthFailed',
      () async {
        final publicProvider = OpenAiCompatibleProvider(
          config: TranslateSourceConfig(
            id: 'custom:public',
            kind: TranslateSourceKind.openAiCompatible,
            displayName: 'Public API',
            builtin: false,
            cost: TranslateCostTier.paid,
            endpoint: Uri.parse('https://api.openai.com/v1'),
            model: 'gpt-4o-mini',
          ),
          secretStore: InMemorySecretStore(),
          httpClient: dio.Dio()
            ..httpClientAdapter = _MockDioAdapter(
              (_, _) async => fail('Must not send HTTP request'),
            ),
        );

        expect(
          (await publicProvider.availability(from: 'ja', to: 'zh-Hans')).status,
          TranslateAvailabilityStatus.needsKey,
        );
        await expectLater(
          publicProvider
              .translatePage(
                const TranslatePageRequest(
                  gid: 'g',
                  ser: 1,
                  from: 'ja',
                  to: 'zh-Hans',
                  segments: [SourceSegment('b0', 'テスト', BubbleKind.dialogue)],
                ),
              )
              .toList(),
          throwsA(isA<AuthFailed>()),
        );
      },
    );
  });

  group('Review R1 fixes (#1, #2, #4, #5, #6, #7, #8)', () {
    test('#1 strips inherited Authorization (case-insensitively) from shared Dio without mutating BaseOptions.headers', () async {
      for (final headerCase in [
        ('Authorization', 'Bearer shared-upper'),
        ('authorization', 'Bearer shared-lower'),
      ]) {
        final (authKey, authVal) = headerCase;
        final sharedAdapter = _MockDioAdapter((options, _) async {
          if (options.uri.host == 'index-translate.bilibili.com') {
            return _jsonResponse('{"choices":[{"message":{"content":"译文"}}]}');
          }
          return _jsonResponse(
            '{"choices":[{"message":{"content":"{\\"b0\\":\\"本地译文\\"}"}}]}',
          );
        });
        final sharedDio = dio.Dio(
          dio.BaseOptions(
            headers: <String, Object?>{
              authKey: authVal,
              'X-Custom-Header': 'keep-me',
            },
          ),
        )..httpClientAdapter = sharedAdapter;

        final bili = BiliIndexProvider(httpClient: sharedDio);
        final biliChunks = await bili
            .translatePage(
              const TranslatePageRequest(
                gid: 'g',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', 'こんにちは', BubbleKind.dialogue)],
              ),
            )
            .toList();
        expect(biliChunks.single.text, '译文');

        final localOpenAi = OpenAiCompatibleProvider(
          config: TranslateSourceConfig(
            id: 'custom:local',
            kind: TranslateSourceKind.openAiCompatible,
            displayName: 'Local Ollama',
            builtin: false,
            cost: TranslateCostTier.paid,
            endpoint: Uri.parse('http://127.0.0.1:11434/v1'),
            model: 'llama3',
          ),
          secretStore: InMemorySecretStore(),
          httpClient: sharedDio,
        );
        final openAiChunks = await localOpenAi
            .translatePage(
              const TranslatePageRequest(
                gid: 'g',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', 'こんにちは', BubbleKind.dialogue)],
              ),
            )
            .toList();
        expect(openAiChunks.single.text, '本地译文');

        expect(sharedAdapter.recordedRequests, hasLength(2));
        for (final req in sharedAdapter.recordedRequests) {
          final hasAuth = req.headers.keys.any(
            (k) => k.toLowerCase() == 'authorization',
          );
          expect(
            hasAuth,
            isFalse,
            reason: 'req ${req.uri} leaked $authKey header',
          );
          expect(req.headers['X-Custom-Header'], 'keep-me');
        }
        // Shared Dio BaseOptions.headers remain untouched.
        expect(sharedDio.options.headers[authKey], authVal);
      }
    });

    test('#2 setEnabled(false) during malformed Bili batch or mid per-bubble fallback blocks subsequent fallback HTTP calls while valid in-flight batch caches cleanly', () async {
      for (final stopPoint in [
        'afterBatch',
        'afterFirstFallbackBubble',
        'validBatchAfterDisable',
      ]) {
        final tempDir = await Directory.systemTemp.createTemp('r1_fix2_');
        addTearDown(() => tempDir.delete(recursive: true));

        final firstGate = Completer<void>();
        final releaseFirst = Completer<void>();
        final secondGate = Completer<void>();
        final releaseSecond = Completer<void>();
        final translateFinished = Completer<void>();
        var dispatchCallbackCount = 0;
        var httpCalls = 0;

        final adapter = _MockDioAdapter((options, _) async {
          final callNo = ++httpCalls;
          if (callNo == 1) {
            if (!firstGate.isCompleted) {
              firstGate.complete();
            }
            await releaseFirst.future;
            if (stopPoint == 'validBatchAfterDisable') {
              return _jsonResponse(
                '{"choices":[{"message":{"content":"[0] 第一句译文\\n[1] 第二句译文"}}]}',
              );
            }
            // Return malformed batch response (missing [1]) to trigger fallback.
            return _jsonResponse(
              '{"choices":[{"message":{"content":"[0] 只有一句"}}]}',
            );
          }
          if (callNo == 2) {
            if (!secondGate.isCompleted) {
              secondGate.complete();
            }
            await releaseSecond.future;
            return _jsonResponse('{"choices":[{"message":{"content":"第一句"}}]}');
          }
          return _jsonResponse('{"choices":[{"message":{"content":"第二句"}}]}');
        });
        final http = dio.Dio()..httpClientAdapter = adapter;
        final settings = ValueNotifier(
          const ImageTranslateSettings(
            sourceOrder: ['bili', 'google'],
            prefetch: PrefetchPolicy.p1,
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');
        final scheduler = _TrackingTranslateScheduler(
          onTranslateDone: () {
            if (!translateFinished.isCompleted) {
              translateFinished.complete();
            }
          },
          onDispatchedCallback: () => dispatchCallbackCount++,
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _TwoBubbleDetector(),
          ocr: _FixedOcr(),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'g-fix2-$stopPoint',
            galleryLanguage: 'ja',
            images: _TinyImageSource(_makeTinyPng(), fileCount: 1),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubBridge(),
            secretStore: InMemorySecretStore(),
            httpClient: http,
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 1,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        await controller.setEnabled(true, sourceId: 'bili');
        await firstGate.future.timeout(const Duration(seconds: 3));

        if (stopPoint == 'afterBatch') {
          await controller.setEnabled(false);
          releaseFirst.complete();
          await translateFinished.future.timeout(const Duration(seconds: 3));
          expect(
            httpCalls,
            1,
            reason: 'No per-bubble fallback HTTP call may fire after setEnabled(false)',
          );
          expect(dispatchCallbackCount, 1);
        } else if (stopPoint == 'afterFirstFallbackBubble') {
          releaseFirst.complete();
          await secondGate.future.timeout(const Duration(seconds: 3));
          await controller.setEnabled(false);
          releaseSecond.complete();
          await translateFinished.future.timeout(const Duration(seconds: 3));
          expect(
            httpCalls,
            2,
            reason: 'Second fallback bubble must not dispatch after setEnabled(false)',
          );
          expect(dispatchCallbackCount, 1);
        } else {
          await controller.setEnabled(false);
          releaseFirst.complete();
          await translateFinished.future.timeout(const Duration(seconds: 3));
          expect(httpCalls, 1);
          expect(dispatchCallbackCount, 1);
          final cached = await repo.getLayer('img-1');
          final biliKey = BiliIndexProvider().resultKeyFor('zh-Hans');
          expect(cached?.results.containsKey(biliKey), isTrue);
          expect(
            cached?.results[biliKey]?.currentVersion.texts.values.toList(),
            ['第一句译文', '第二句译文'],
          );
        }
      }
    });

    test('#4 cleanSingleTranslation and single-bubble translatePage preserve literal [0] / 【0】 prefixes', () async {
      expect(BiliIndexProvider.cleanSingleTranslation('[0]号房间'), '[0]号房间');
      expect(BiliIndexProvider.cleanSingleTranslation('[0]'), '[0]');
      expect(
        BiliIndexProvider.cleanSingleTranslation('正文里的 [0] 不变'),
        '正文里的 [0] 不变',
      );
      expect(
        BiliIndexProvider.cleanSingleTranslation(
          '<think>r</think>```text\n【0】号室\n```',
        ),
        '【0】号室',
      );

      final outputs = <String>['[0]号房间', '[0]', '正文里的 [0] 不变'];
      var idx = 0;
      final adapter = _MockDioAdapter((options, _) async {
        final text = outputs[idx++];
        return _jsonResponse('{"choices":[{"message":{"content":"$text"}}]}');
      });
      final provider = BiliIndexProvider(
        httpClient: dio.Dio()..httpClientAdapter = adapter,
      );
      for (final expected in outputs) {
        final chunks = await provider
            .translatePage(
              const TranslatePageRequest(
                gid: 'g',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', '[0]号室', BubbleKind.dialogue)],
              ),
            )
            .toList();
        expect(chunks.single.text, expected);
      }
    });

    testWidgets(
      '#5 _BiliIndexSourcePage drops stale 9B test result on switch to 35B and waits for pending save before testing',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(430, 1200);
        addTearDown(tester.view.reset);

        final firstTestStarted = Completer<void>();
        final releaseFirstTest = Completer<SourceTestResult>();
        final saveStarted = Completer<void>();
        final releaseSave = Completer<void>();
        final secondTestStarted = Completer<void>();

        final host = _AsyncBiliTestHost(
          initialSettings: const ImageTranslateSettings(
            sourceOrder: ['system', 'google', 'bili'],
            biliModel: BiliIndexProvider.defaultModel,
          ),
          onUpdateSettings: (fn) async {
            if (!saveStarted.isCompleted) {
              saveStarted.complete();
            }
            await releaseSave.future;
          },
          onTestSource: (draft) async {
            if (draft.model == BiliIndexProvider.defaultModel) {
              if (!firstTestStarted.isCompleted) {
                firstTestStarted.complete();
              }
              return releaseFirstTest.future;
            }
            if (!secondTestStarted.isCompleted) {
              secondTestStarted.complete();
            }
            return const SourceTestResult(
              ok: true,
              sample: BiliIndexProvider.defaultTestSample,
              translated: '35B新译文',
              latency: Duration(milliseconds: 120),
            );
          },
        );
        addTearDown(host.dispose);

        await tester.pumpWidget(
          _wrapApp(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pumpAndSettle();

        final biliRow = find.byKey(
          const ValueKey<String>('img-tr-source-bili'),
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('img-tr-edit-sources-btn')),
          200,
        );
        await tester.pumpAndSettle();
        await tester.tap(biliRow);
        await tester.pumpAndSettle();

        // 1. Start 9B test (blocks in flight).
        await tester.tap(
          find.byKey(const ValueKey<String>('img-tr-run-test-translate-btn')),
        );
        await tester.pump();
        await firstTestStarted.future.timeout(const Duration(seconds: 3));

        // 2. Switch model to 35B-A3B while 9B test is still running (spinner
        //    is animating, so pump explicit frames instead of pumpAndSettle)
        //    and updateSettings save is gated.
        await tester.tap(
          find.byKey(const ValueKey<String>('img-tr-bili-model-selector')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Index-Translate-35B-A3B（更大 · 偶发波动）'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(saveStarted.isCompleted, isTrue);

        // 3. Complete the stale 9B test now -> must NOT overwrite UI!
        releaseFirstTest.complete(
          const SourceTestResult(
            ok: true,
            sample: BiliIndexProvider.defaultTestSample,
            translated: '旧9B过期结果',
            latency: Duration(milliseconds: 80),
          ),
        );
        await tester.pump();
        expect(find.textContaining('旧9B过期结果'), findsNothing);

        // 4. Tap test BEFORE save finishes -> must wait for save, then call
        //    testSource with 35B-A3B!
        await tester.tap(
          find.byKey(const ValueKey<String>('img-tr-run-test-translate-btn')),
        );
        await tester.pump();
        expect(secondTestStarted.isCompleted, isFalse);

        releaseSave.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(secondTestStarted.isCompleted, isTrue);
        await tester.pumpAndSettle();

        expect(host.settings.value.biliModel, BiliIndexProvider.largeModel);
        expect(host.testedDrafts.last.model, BiliIndexProvider.largeModel);
        expect(find.textContaining('35B新译文'), findsOneWidget);
        expect(find.textContaining('旧9B过期结果'), findsNothing);
      },
    );

    testWidgets(
      '#5b _BiliIndexSourcePage resets selector label back to 9B when save fails immediately in microtask',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(430, 1200);
        addTearDown(tester.view.reset);

        final host = _AsyncBiliTestHost(
          initialSettings: const ImageTranslateSettings(
            sourceOrder: ['system', 'google', 'bili'],
            biliModel: BiliIndexProvider.defaultModel,
          ),
          onUpdateSettings: (_) async {
            // Fails immediately before the next frame so oldWidget.initVal
            // equals widget.initVal on SelectorCupertinoListTile.
            throw StateError('persist-boom');
          },
          onTestSource: (draft) async => SourceTestResult(
            ok: true,
            sample: BiliIndexProvider.defaultTestSample,
            translated: 'ok:${draft.model}',
            latency: const Duration(milliseconds: 50),
          ),
        );
        addTearDown(host.dispose);

        await tester.pumpWidget(
          _wrapApp(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pumpAndSettle();

        final biliRow = find.byKey(
          const ValueKey<String>('img-tr-source-bili'),
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('img-tr-edit-sources-btn')),
          200,
        );
        await tester.pumpAndSettle();
        await tester.tap(biliRow);
        await tester.pumpAndSettle();

        final selector = find.byKey(
          const ValueKey<String>('img-tr-bili-model-selector'),
        );
        expect(
          find.descendant(of: selector, matching: find.textContaining('9B')),
          findsOneWidget,
        );

        await tester.tap(selector);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Index-Translate-35B-A3B（更大 · 偶发波动）'));
        await tester.pumpAndSettle();

        // Selector must reset back to 9B (never stuck on 35B-A3B) and surface error.
        expect(host.settings.value.biliModel, BiliIndexProvider.defaultModel);
        expect(find.textContaining('persist-boom'), findsOneWidget);
        expect(
          find.descendant(of: selector, matching: find.textContaining('9B')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: selector,
            matching: find.textContaining('35B-A3B'),
          ),
          findsNothing,
        );

        // Running test translate must use rolled-back model Index-Translate-9B.
        await tester.tap(
          find.byKey(const ValueKey<String>('img-tr-run-test-translate-btn')),
        );
        await tester.pumpAndSettle();
        expect(host.testedDrafts.single.model, BiliIndexProvider.defaultModel);
        expect(find.textContaining('ok:Index-Translate-9B'), findsOneWidget);
      },
    );

    test('#6 ProviderRegistry respects settings.biliModel even with injected biliProvider and never closes shared Dio', () async {
      final adapter = _MockDioAdapter((options, _) async {
        final body = options.data! as Map<String, Object?>;
        return _jsonResponse(
          '{"choices":[{"message":{"content":"from:${body['model']}"}}]}',
        );
      });
      final injectedClient = dio.Dio()..httpClientAdapter = adapter;
      final injectedBili = BiliIndexProvider(
        model: BiliIndexProvider.defaultModel,
        httpClient: injectedClient,
      );
      final registry = ProviderRegistry(
        nativeBridge: _StubBridge(),
        secretStore: InMemorySecretStore(),
        biliProvider: injectedBili,
        isWindowsOverride: false,
      );

      const settings9b = ImageTranslateSettings(
        biliModel: BiliIndexProvider.defaultModel,
      );
      const settings35b = ImageTranslateSettings(
        biliModel: BiliIndexProvider.largeModel,
      );

      final p9 = registry.findById('bili', settings9b)!;
      final p35 = registry.findById('bili', settings35b)!;
      expect(p9.config.model, BiliIndexProvider.defaultModel);
      expect(p35.config.model, BiliIndexProvider.largeModel);
      expect(p9.resultKeyFor('zh-Hans'), isNot(p35.resultKeyFor('zh-Hans')));

      final chunks35 = await p35
          .translatePage(
            const TranslatePageRequest(
              gid: 'g',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [SourceSegment('b0', 'テスト', BubbleKind.dialogue)],
            ),
          )
          .toList();
      expect(chunks35.single.text, 'from:Index-Translate-35B-A3B');

      // Switch back to 9B and verify shared Dio was never closed.
      final p9Again = registry.findById('bili', settings9b)!;
      final chunks9 = await p9Again
          .translatePage(
            const TranslatePageRequest(
              gid: 'g',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [SourceSegment('b0', 'テスト', BubbleKind.dialogue)],
            ),
          )
          .toList();
      expect(chunks9.single.text, 'from:Index-Translate-9B');
      expect(adapter.closeCount, 0);
    });

    test('#7 HTTP 200 malformed JSON triggers batch per-bubble fallback while 429/504 fail without fallback', () async {
      var call = 0;
      final adapter = _MockDioAdapter((options, _) async {
        call++;
        if (call == 1) {
          // HTTP 200 with truncated/corrupted JSON body.
          return _jsonResponse('{"choices":[{"message":{"content":"trunc');
        }
        if (call == 2) {
          return _jsonResponse('{"choices":[{"message":{"content":"回退第一句"}}]}');
        }
        return _jsonResponse('{"choices":[{"message":{"content":"回退第二句"}}]}');
      });
      final provider = BiliIndexProvider(
        httpClient: dio.Dio()..httpClientAdapter = adapter,
      );

      final chunks = await provider
          .translatePage(
            const TranslatePageRequest(
              gid: 'g',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [
                SourceSegment('b0', '一', BubbleKind.dialogue),
                SourceSegment('b1', '二', BubbleKind.dialogue),
              ],
            ),
          )
          .toList();
      expect(call, 3);
      expect(chunks.map((c) => c.text).toList(), ['回退第一句', '回退第二句']);

      // Confirm 429 and 504 with plain ResponseType + malformed JSON body
      // (Content-Type: application/json + "{not-json") map accurately without fallback.
      for (final status in [429, 504]) {
        var errCalls = 0;
        final errAdapter = _MockDioAdapter((options, _) async {
          errCalls++;
          return _jsonResponse('{not-json', statusCode: status);
        });
        final errProvider = BiliIndexProvider(
          httpClient: dio.Dio()..httpClientAdapter = errAdapter,
        );
        await expectLater(
          errProvider
              .translatePage(
                const TranslatePageRequest(
                  gid: 'g',
                  ser: 1,
                  from: 'ja',
                  to: 'zh-Hans',
                  segments: [
                    SourceSegment('b0', '一', BubbleKind.dialogue),
                    SourceSegment('b1', '二', BubbleKind.dialogue),
                  ],
                ),
              )
              .toList(),
          throwsA(
            status == 429 ? isA<RateLimited>() : isA<SourceUnavailable>(),
          ),
        );
        expect(errCalls, 1);
      }
    });

    test('#8 Bili testConnection & ImageTranslateService.testSource send the exact displayed sample text', () async {
      final tempDir = await Directory.systemTemp.createTemp('r1_fix8_');
      addTearDown(() => tempDir.delete(recursive: true));

      final adapter = _MockDioAdapter((options, _) async {
        return _jsonResponse('{"choices":[{"message":{"content":"今天天气真好"}}]}');
      });
      final http = dio.Dio()..httpClientAdapter = adapter;
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final svc = ImageTranslateService(
        settingsStore: InMemorySettingsStore(),
        secretStore: InMemorySecretStore(),
        repository: repo,
        patchStore: patchStore,
        modelAssets: ModelAssetsManager(
          modelsDir: '${tempDir.path}/models',
          specs: const [],
          allowUnverifiedForTest: true,
        ),
        nativeBridge: _StubBridge(),
        deviceCondition: _StubProbe(),
        registry: ProviderRegistry(
          nativeBridge: _StubBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: http,
          isWindowsOverride: false,
        ),
        scheduler: TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _FixedDetector(),
          ocr: _FixedOcr(),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        ),
        httpClient: http,
      );

      final res = await svc.testSource(
        TranslateSourceDraft(
          kind: TranslateSourceKind.biliIndex,
          displayName: 'Bilibili Index',
          endpoint: Uri.parse(BiliIndexProvider.defaultBaseUrl),
          model: BiliIndexProvider.defaultModel,
        ),
      );
      expect(res.ok, isTrue);
      expect(res.sample, '今日はいい天気ですね');
      final sentBody =
          adapter.recordedRequests.single.data! as Map<String, Object?>;
      final sentPrompt =
          ((sentBody['messages']! as List<Object?>).single!
                  as Map<Object?, Object?>)['content']!
              as String;
      expect(sentPrompt, contains('今日はいい天気ですね'));
    });
  });
}

class _TwoBubbleDetector implements BubbleDetector {
  @override
  String get id => 'two-bubble-det';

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
      const DetectionResult(<DetectedBox>[
        DetectedBox(
          Rect.fromLTRB(0.10, 0.10, 0.45, 0.45),
          DetectedClass.bubble,
          0.95,
        ),
        DetectedBox(
          Rect.fromLTRB(0.15, 0.15, 0.40, 0.40),
          DetectedClass.textBubble,
          0.95,
        ),
        DetectedBox(
          Rect.fromLTRB(0.55, 0.10, 0.90, 0.45),
          DetectedClass.bubble,
          0.95,
        ),
        DetectedBox(
          Rect.fromLTRB(0.60, 0.15, 0.85, 0.40),
          DetectedClass.textBubble,
          0.95,
        ),
      ], Duration(milliseconds: 5));
}

class _AsyncBiliTestHost extends _HostWithBili {
  _AsyncBiliTestHost({
    required super.initialSettings,
    required this.onUpdateSettings,
    required this.onTestSource,
  });

  final Future<void> Function(
    ImageTranslateSettings Function(ImageTranslateSettings) update,
  )
  onUpdateSettings;
  final Future<SourceTestResult> Function(TranslateSourceDraft draft)
  onTestSource;

  @override
  Future<void> updateSettings(
    ImageTranslateSettings Function(ImageTranslateSettings) update,
  ) async {
    await onUpdateSettings(update);
    await super.updateSettings(update);
  }

  @override
  Future<SourceTestResult> testSource(
    TranslateSourceDraft draft, {
    String? apiKey,
    String? existingSourceId,
  }) async {
    testedDrafts.add(draft);
    return onTestSource(draft);
  }
}

class _TrackingTranslateScheduler extends TranslateScheduler {
  _TrackingTranslateScheduler({
    required this.onTranslateDone,
    required this.onDispatchedCallback,
    required super.lanes,
    required super.repository,
    required super.patchStore,
    required super.detector,
    required super.ocr,
    required super.layoutRunner,
  });

  final VoidCallback onTranslateDone;
  final VoidCallback onDispatchedCallback;

  @override
  Future<TranslationLayer> translateLayer({
    required TranslationLayer layer,
    required TranslateProvider provider,
    required String targetLang,
    required int priority,
    required String tag,
    FreeTextPolicy freeTextPolicy = FreeTextPolicy.dialogueOnly,
    int requestTimeoutSeconds =
        ImageTranslateSettings.defaultRequestTimeoutSeconds,
    List<String>? onlyBubbleIds,
    bool forceRetranslate = false,
    List<String> context = const [],
    CancelToken? cancel,
    bool Function()? shouldDispatch,
    void Function()? onRequestDispatched,
    void Function()? onOutboundDispatched,
    void Function(String bubbleId, String translated, double progress)? onChunk,
  }) {
    return super
        .translateLayer(
          layer: layer,
          provider: provider,
          targetLang: targetLang,
          priority: priority,
          tag: tag,
          freeTextPolicy: freeTextPolicy,
          requestTimeoutSeconds: requestTimeoutSeconds,
          onlyBubbleIds: onlyBubbleIds,
          forceRetranslate: forceRetranslate,
          context: context,
          cancel: cancel,
          shouldDispatch: shouldDispatch,
          onRequestDispatched: () {
            onDispatchedCallback();
            onRequestDispatched?.call();
          },
          onOutboundDispatched: onOutboundDispatched,
          onChunk: onChunk,
        )
        .whenComplete(onTranslateDone);
  }
}
