import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' as dio;
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/image_view/controller/view_state.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_bridge.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_menu.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_status_overlay.dart';
import 'package:eros_fe/pages/setting/image_translate/add_translate_api_page.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/translate/engine/model_assets.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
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
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:image/image.dart' as img;

import 'fakes/fake_image_translate_host.dart';
import 'fakes/fake_reader_translate_controller.dart';

Widget _wrapApp(Widget home, {Locale locale = const Locale('zh', 'CN')}) =>
    CupertinoApp(
      locale: locale,
      localizationsDelegates: const [
        L10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: L10n.delegate.supportedLocales,
      home: home,
    );

Uint8List _samplePagePng() {
  final image = img.Image(width: 240, height: 320);
  img.fill(image, color: img.ColorRgba8(250, 250, 250, 255));
  img.fillRect(
    image,
    x1: 60,
    y1: 80,
    x2: 180,
    y2: 200,
    color: img.ColorRgba8(245, 245, 245, 255),
  );
  img.fillRect(
    image,
    x1: 110,
    y1: 100,
    x2: 130,
    y2: 180,
    color: img.ColorRgba8(20, 20, 20, 255),
  );
  return Uint8List.fromList(img.encodePng(image));
}

class _MapSettingsStore implements SettingsStore {
  ImageTranslateSettings _value = const ImageTranslateSettings();

  @override
  Future<ImageTranslateSettings> load() async => _value;

  @override
  Future<void> save(ImageTranslateSettings settings) async {
    _value = settings;
  }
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

class _StubNativeBridge implements NativeTranslateBridge {
  @override
  Future<bool> isSupported() async => false;

  @override
  Future<TranslateAvailability> availability(String from, String to) async =>
      const TranslateAvailability(TranslateAvailabilityStatus.unsupported);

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
    return texts;
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _RecordingAdapter implements dio.HttpClientAdapter {
  _RecordingAdapter(this._onFetch);

  final Future<dio.ResponseBody> Function(dio.RequestOptions options) _onFetch;

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _onFetch(options);

  @override
  void close({bool force = false}) {}
}

class _RecordingDetector implements BubbleDetector {
  _RecordingDetector({required this.onDetect});

  final Future<List<DetectedBox>> Function(DetectorInput input) onDetect;

  @override
  String get id => 'recording-det';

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
    final result = await onDetect(input);
    return DetectionResult(result, const Duration(milliseconds: 5));
  }
}

class _FixedOcr implements MangaOcrEngine {
  _FixedOcr([this.text = 'こんにちは']);
  final String text;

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
    for (final crop in crops) {
      yield OcrLine(crop.bubbleId, text, 0.95, decoderSteps: 4);
    }
  }
}

class _CustomSourceImageSource implements ReaderImageSource {
  _CustomSourceImageSource({
    required this.fileCount,
    required this.groupFn,
    required this.resolveFn,
  });

  @override
  final int fileCount;
  final List<int> Function(int ser) groupFn;
  final Future<TranslateImageRef?> Function(int ser, {CancelToken? cancel})
  resolveFn;

  @override
  List<int> groupOf(int ser) => groupFn(ser);

  @override
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel}) =>
      resolveFn(ser, cancel: cancel);
}

class _OverlayTestSettings extends EhSettingService {
  _OverlayTestSettings() {
    viewMode.value = ViewMode.rightToLeft;
  }

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _OverlayTestState extends Fake implements ViewExtState {
  @override
  bool showBar = false;
  @override
  bool showThumbList = false;
}

class _OverlayTestReader extends ViewExtController {
  _OverlayTestReader(ViewExtState state, this._bridge) : super(state: state);

  final ReaderTranslateBridge _bridge;

  @override
  ReaderTranslateBridge? get translateBridge => _bridge;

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

void main() {
  group('Part 1: TranslateSourceConfig confirmBeforeTranslate & copyWith', () {
    test('defaults to true, handles legacy JSON, round-trips false, updates ==/hashCode and copyWith', () {
      const defaultCfg = TranslateSourceConfig(
        id: 'custom:1',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'DeepSeek',
        builtin: false,
        cost: TranslateCostTier.paid,
      );
      expect(defaultCfg.confirmBeforeTranslate, isTrue);

      // Legacy JSON without confirmBeforeTranslate defaults to true.
      final legacy = TranslateSourceConfig.fromJson(const {
        'id': 'custom:1',
        'kind': 'openAiCompatible',
        'displayName': 'DeepSeek',
        'builtin': false,
        'cost': 'paid',
      });
      expect(legacy.confirmBeforeTranslate, isTrue);
      expect(legacy, equals(defaultCfg));
      expect(legacy.hashCode, equals(defaultCfg.hashCode));

      // False round-trip & equality difference.
      final noConfirm = defaultCfg.copyWith(
        confirmBeforeTranslate: false,
        model: 'deepseek-4.1f',
        priceCnyPer1kTokens: 0.02,
      );
      expect(noConfirm.confirmBeforeTranslate, isFalse);
      expect(noConfirm, isNot(equals(defaultCfg)));
      final roundTrip = TranslateSourceConfig.fromJson(noConfirm.toJson());
      expect(roundTrip, equals(noConfirm));
      expect(roundTrip.hashCode, equals(noConfirm.hashCode));
      expect(roundTrip.confirmBeforeTranslate, isFalse);

      // Explicit null clears nullable fields via copyWith sentinel.
      final cleared = noConfirm.copyWith(
        model: null,
        priceCnyPer1kTokens: null,
      );
      expect(cleared.model, isNull);
      expect(cleared.priceCnyPer1kTokens, isNull);
      expect(cleared.confirmBeforeTranslate, isFalse);
    });
  });

  group('Part 1: ImageTranslateService updateCustomSource & testSource', () {
    test('updateCustomSource preserves existing API key when blank, updates key when provided, and testSource reuses existing key', () async {
      final tempDir = await Directory.systemTemp.createTemp('svc_update_src');
      addTearDown(() => tempDir.delete(recursive: true));

      final secrets = InMemorySecretStore();
      String? lastAuthHeader;
      final testDio = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          lastAuthHeader = options.headers['Authorization'] as String?;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '{"sample":"今天天气真好"}'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final registry = ProviderRegistry(
        nativeBridge: _StubNativeBridge(),
        secretStore: secrets,
        httpClient: testDio,
        isWindowsOverride: false,
      );
      final service = ImageTranslateService(
        settingsStore: _MapSettingsStore(),
        secretStore: secrets,
        repository: InMemoryLayerRepository(),
        patchStore: PatchStore('${tempDir.path}/patches'),
        modelAssets: ModelAssetsManager(
          modelsDir: '${tempDir.path}/models',
          specs: const [],
          allowUnverifiedForTest: true,
        ),
        nativeBridge: _StubNativeBridge(),
        deviceCondition: _StubProbe(),
        registry: registry,
        scheduler: TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: InMemoryLayerRepository(),
          patchStore: PatchStore('${tempDir.path}/patches'),
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr(),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        ),
        httpClient: testDio,
        requireModelsReadyOnDevice: false,
      );

      final added = await service.addCustomSource(
        TranslateSourceDraft(
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'OpenCode Go',
          endpoint: Uri.parse('https://opencode.example/v1'),
          model: 'deepseek-4.1f',
          priceCnyPer1kTokens: 0.015,
          confirmBeforeTranslate: true,
        ),
        apiKey: 'sk-original-secret',
      );
      expect(added.confirmBeforeTranslate, isTrue);
      expect(await secrets.read(added.secretRef!), 'sk-original-secret');

      // Blank apiKey on update preserves original secret & updates switch/price.
      final updated = await service.updateCustomSource(
        added.id,
        TranslateSourceDraft(
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'OpenCode Go Pro',
          endpoint: Uri.parse('https://opencode.example/v1'),
          model: 'deepseek-4.1f',
          priceCnyPer1kTokens: 0.025,
          confirmBeforeTranslate: false,
        ),
        apiKey: null,
      );
      expect(updated.id, added.id);
      expect(updated.displayName, 'OpenCode Go Pro');
      expect(updated.priceCnyPer1kTokens, 0.025);
      expect(updated.confirmBeforeTranslate, isFalse);
      expect(updated.secretRef, added.secretRef);
      expect(await secrets.read(updated.secretRef!), 'sk-original-secret');

      // testSource with blank apiKey + existingSourceId reuses stored secret.
      final testRes = await service.testSource(
        TranslateSourceDraft(
          kind: TranslateSourceKind.openAiCompatible,
          displayName: updated.displayName,
          endpoint: updated.endpoint!,
          model: updated.model,
        ),
        apiKey: '',
        existingSourceId: added.id,
      );
      expect(testRes.ok, isTrue);
      expect(lastAuthHeader, 'Bearer sk-original-secret');

      // Providing a non-empty apiKey updates secretStore.
      await service.updateCustomSource(
        added.id,
        TranslateSourceDraft(
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'OpenCode Go Pro',
          endpoint: Uri.parse('https://opencode.example/v1'),
          model: 'deepseek-4.1f',
          confirmBeforeTranslate: true,
        ),
        apiKey: 'sk-rotated-secret',
      );
      expect(await secrets.read(updated.secretRef!), 'sk-rotated-secret');

      // Updating a source without prior secretRef creates `custom:<id>`.
      final noKeySrc = await service.addCustomSource(
        TranslateSourceDraft(
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'NoKey',
          endpoint: Uri.parse('https://nokey.example/v1'),
        ),
        apiKey: '',
      );
      expect(noKeySrc.secretRef, isNull);
      final withNewKey = await service.updateCustomSource(
        noKeySrc.id,
        TranslateSourceDraft(
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'WithKey',
          endpoint: Uri.parse('https://nokey.example/v1'),
        ),
        apiKey: 'sk-brand-new',
      );
      expect(withNewKey.secretRef, 'custom:${noKeySrc.id}');
      expect(await secrets.read(withNewKey.secretRef!), 'sk-brand-new');

      // Unknown source throws StateError.
      await expectLater(
        service.updateCustomSource(
          'custom:missing',
          TranslateSourceDraft(
            kind: TranslateSourceKind.openAiCompatible,
            displayName: 'Missing',
            endpoint: Uri.parse('https://missing.example/v1'),
          ),
        ),
        throwsStateError,
      );
    });
  });

  group('Part 1: AddTranslateApiPage & ImageTranslateSettingPage edit flow', () {
    testWidgets(
      'create defaults confirmBeforeTranslate=true, toggles false on save; edit pre-fills without exposing key and calls updateCustomSource',
      (tester) async {
        final host = FakeImageTranslateHost();
        addTearDown(host.dispose);

        await tester.pumpWidget(
          _wrapApp(
            Builder(
              builder: (context) => CupertinoPageScaffold(
                child: Center(
                  child: CupertinoButton(
                    key: const ValueKey<String>('open-add-api-test'),
                    onPressed: () => Navigator.of(context).push<bool>(
                      CupertinoPageRoute<bool>(
                        builder: (_) => AddTranslateApiPage(host: host),
                      ),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('open-add-api-test')),
        );
        await tester.pumpAndSettle();

        final switchFinder = find.byKey(
          const ValueKey<String>('add-api-confirm-paid-switch'),
        );
        expect(switchFinder, findsOneWidget);
        expect(tester.widget<CupertinoSwitch>(switchFinder).value, isTrue);

        // Fill name and toggle switch off.
        await tester.enterText(
          find.byKey(const ValueKey<String>('add-api-name-field')),
          'DeepSeek API',
        );
        await tester.tap(switchFinder);
        await tester.pumpAndSettle();
        expect(tester.widget<CupertinoSwitch>(switchFinder).value, isFalse);

        await tester.tap(
          find.byKey(const ValueKey<String>('add-api-save-button')),
        );
        await tester.pumpAndSettle();

        expect(host.settings.value.customSources, hasLength(1));
        final saved = host.settings.value.customSources.first;
        expect(saved.displayName, 'DeepSeek API');
        expect(saved.confirmBeforeTranslate, isFalse);

        // Open edit mode for the saved source via ImageTranslateSettingPage.
        await tester.pumpWidget(
          _wrapApp(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pumpAndSettle();

        final sourceRow = find.byKey(
          ValueKey<String>('img-tr-source-${saved.id}'),
        );
        await tester.scrollUntilVisible(sourceRow, 200);
        // Nudge below translucent CupertinoNavigationBar before tapping.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 140));
        await tester.pumpAndSettle();
        expect(sourceRow, findsOneWidget);
        await tester.tap(sourceRow);
        await tester.pumpAndSettle();

        // Edit page pre-fills name & switch=false, leaves API key field blank.
        expect(find.text('编辑翻译 API'), findsOneWidget);
        final keyField = tester.widget<CupertinoTextField>(
          find.byKey(const ValueKey<String>('add-api-key-field')),
        );
        expect(keyField.controller?.text, isEmpty);
        expect(keyField.placeholder, '留空保持不变');
        expect(tester.widget<CupertinoSwitch>(switchFinder).value, isFalse);

        // Test connection forwards existingSourceId.
        await tester.tap(
          find.byKey(const ValueKey<String>('add-api-test-button')),
        );
        await tester.pumpAndSettle();
        final testCall = host.calls.lastWhere((c) => c.$1 == 'testSource');
        expect(testCall.$2[1], saved.id);

        // Toggle switch back to true & save -> calls updateCustomSource with blank key.
        await tester.tap(switchFinder);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('add-api-save-button')),
        );
        await tester.pumpAndSettle();

        final updateCall = host.calls.lastWhere(
          (c) => c.$1 == 'updateCustomSource',
        );
        expect(updateCall.$2[0], saved.id);
        expect(updateCall.$2[2], isFalse); // apiKey was blank
        expect(
          host.settings.value.customSources.first.confirmBeforeTranslate,
          isTrue,
        );
      },
    );
  });

  group('Part 1: Reader translate menu default highlight & settings sync', () {
    testWidgets(
      'all 3 menus check activeSourceId and show current-default + enable subtitle when enabled == false',
      (tester) async {
        final paidConfig = TranslateSourceConfig(
          id: 'custom:paid-llm',
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'DeepSeek 4.1F',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.parse('https://api.example/v1'),
          model: 'deepseek-4.1f',
          priceCnyPer1kTokens: 0.01,
        );
        final host = FakeImageTranslateHost(
          initialSettings: ImageTranslateSettings(
            customSources: [paidConfig],
            sourceOrder: const ['custom:paid-llm', 'system', 'google'],
          ),
        );
        addTearDown(host.dispose);

        final ctrl = FakeReaderTranslateController(
          initial: ReaderTranslateSnapshot(
            available: true,
            enabled: false,
            activeSourceId: 'custom:paid-llm',
            currentSers: const [1],
            currentProgress: 0,
            sources: [
              SourceMenuEntry(paidConfig, SourcePageStatus.cached),
              ...fakeBuiltinSources,
            ],
            modelState: const ModelDownloadState(ModelPhase.ready),
          ),
        );
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        addTearDown(() {
          PlatformCapabilities.debugHostPlatformOverride = null;
        });
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        addTearDown(bridge.dispose);

        // Intercept native eros/menu calls.
        List<Map<Object?, Object?>>? capturedNativeItems;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('eros/menu'), (
              call,
            ) async {
              final args = call.arguments as Map<Object?, Object?>;
              capturedNativeItems = (args['items'] as List<Object?>)
                  .cast<Map<Object?, Object?>>();
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(const MethodChannel('eros/menu'), null);
        });

        late BuildContext ctx;
        await tester.pumpWidget(
          _wrapApp(
            Builder(
              builder: (context) {
                ctx = context;
                return const SizedBox.expand();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Native UIMenu items
        await showNativeReaderTranslateMenu(
          context: ctx,
          anchorRect: const Rect.fromLTWH(200, 600, 40, 40),
          bridge: bridge,
        );
        expect(capturedNativeItems, isNotNull);
        expect(
          capturedNativeItems![0]['subtitle'] as String?,
          contains('默认：DeepSeek 4.1F'),
        );
        expect(capturedNativeItems![1]['checked'], isTrue);
        expect(
          capturedNativeItems![1]['subtitle'] as String?,
          contains('当前默认 · 本页已翻过'),
        );
        expect(capturedNativeItems![2]['checked'], isFalse);

        // 2. CupertinoMenuAnchor children
        final cupertinoChildren = buildCupertinoTranslateMenuChildren(
          context: ctx,
          bridge: bridge,
        );
        final firstItem = cupertinoChildren[0] as CupertinoMenuItem;
        expect(
          (firstItem.subtitle as Text?)?.data,
          contains('默认：DeepSeek 4.1F'),
        );
        final activeCupertinoItem = cupertinoChildren[1] as CupertinoMenuItem;
        expect(activeCupertinoItem.leading, isA<Icon>());
        expect(
          (activeCupertinoItem.subtitle as Text?)?.style?.color,
          isNotNull,
        );
        final inactiveCupertinoItem = cupertinoChildren[2] as CupertinoMenuItem;
        expect(inactiveCupertinoItem.leading, isNull);
        expect((inactiveCupertinoItem.subtitle as Text?)?.style?.color, isNull);

        // 3. Flutter overlay menu (Android / Desktop)
        final handle = ReaderTranslateOverlayMenuHandle(
          bridge: bridge,
          anchorRect: const Rect.fromLTWH(200, 600, 40, 40),
          direction: TranslateMenuDirection.topLeft,
          onDismissed: () {},
        );
        handle.show(ctx);
        await tester.pumpAndSettle();

        expect(find.textContaining('默认：DeepSeek 4.1F'), findsOneWidget);
        expect(find.textContaining('当前默认 · 本页已翻过'), findsOneWidget);
        expect(find.byIcon(CupertinoIcons.checkmark_alt), findsOneWidget);

        handle.close();
        await tester.pumpAndSettle();
      },
    );

    test('settings sourceOrder change updates activeSourceId when gallery has no explicit choice and is disabled', () async {
      final tempDir = await Directory.systemTemp.createTemp('default_sync');
      addTearDown(() => tempDir.delete(recursive: true));

      final settings = ValueNotifier(
        const ImageTranslateSettings(sourceOrder: ['system', 'google']),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final registry = ProviderRegistry(
        nativeBridge: _StubNativeBridge(),
        secretStore: InMemorySecretStore(),
        isWindowsOverride: false,
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'sync-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => [ser],
            resolveFn: (ser, {cancel}) async => null,
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: registry,
        repository: repo,
        patchStore: patchStore,
        scheduler: TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr(),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        ),
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.snapshot.value.activeSourceId, 'system');

      // Reorder default source to google -> disabled gallery syncs activeSourceId.
      settings.value = settings.value.copyWith(
        sourceOrder: const ['google', 'system'],
      );
      expect(controller.snapshot.value.activeSourceId, 'google');
    });
  });

  group('Part 1: ConfirmPaidTranslate guard & notice card', () {
    test('blocks paid source on enable/switch when confirmBeforeTranslate=true, allows after confirmed, skips when false', () async {
      final tempDir = await Directory.systemTemp.createTemp('paid_confirm');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final secrets = InMemorySecretStore();
      await secrets.write('key:custom:paid', 'sk-test-key');

      var paidHttpCalls = 0;
      final testDio = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          paidHttpCalls++;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '{"b0":"付费译文"}'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final paidConfig = TranslateSourceConfig(
        id: 'custom:paid',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'DeepSeek Paid',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://paid.example/v1'),
        model: 'deepseek-4.1f',
        secretRef: 'key:custom:paid',
        priceCnyPer1kTokens: 0.01,
        confirmBeforeTranslate: true,
      );

      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          customSources: [paidConfig],
          sourceOrder: const ['custom:paid', 'google', 'system'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final registry = ProviderRegistry(
        nativeBridge: _StubNativeBridge(),
        secretStore: secrets,
        googleProvider: GoogleProvider(
          translateFn: (text, {required from, required to}) async =>
              '免费译文:$text',
        ),
        httpClient: testDio,
        isWindowsOverride: false,
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'paid-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 2,
            groupFn: (ser) => [ser],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:paid-p$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: registry,
        repository: repo,
        patchStore: patchStore,
        scheduler: TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(
            onDetect: (_) async => const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ],
          ),
          ocr: _FixedOcr('テスト'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        ),
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // 1. Single tap toggle() intercepts paid source -> 0 HTTP requests, stays disabled.
      await controller.toggle();
      expect(controller.snapshot.value.enabled, isFalse);
      expect(paidHttpCalls, 0);
      final notice = controller.snapshot.value.notice;
      expect(notice, isA<ConfirmPaidTranslate>());
      final paidNotice = notice! as ConfirmPaidTranslate;
      expect(paidNotice.sourceId, 'custom:paid');
      expect(paidNotice.estimateCnyPerPage, closeTo(0.004, 1e-6));
      expect(paidNotice.suggestedFreeSourceId, 'google');
      expect(paidNotice.isSwitch, isFalse);
      expect((await repo.getGalleryPref('paid-gid'))?.enabled, isNot(true));

      // 2. Dismissing keeps disabled & zero requests.
      controller.dismissNotice(paidNotice.id);
      expect(controller.snapshot.value.notice, isNull);
      expect(controller.snapshot.value.enabled, isFalse);
      expect(paidHttpCalls, 0);

      // 3. Switching to free fallback enables cleanly without confirmation.
      await controller.setEnabled(true, sourceId: 'google');
      expect(controller.snapshot.value.enabled, isTrue);
      expect(controller.snapshot.value.activeSourceId, 'google');
      expect(paidHttpCalls, 0);

      // 4. Switching from enabled free source to paid source intercepts with isSwitch=true.
      await controller.switchSource('custom:paid');
      expect(controller.snapshot.value.activeSourceId, 'google');
      expect(paidHttpCalls, 0);
      expect(
        controller.snapshot.value.notice,
        isA<ConfirmPaidTranslate>().having((n) => n.isSwitch, 'isSwitch', true),
      );

      // 5. Turning off confirmBeforeTranslate in settings clears the pending notice.
      settings.value = settings.value.copyWith(
        customSources: [paidConfig.copyWith(confirmBeforeTranslate: false)],
      );
      expect(controller.snapshot.value.notice, isNull);

      // 6. With confirmBeforeTranslate=false, switching to paid starts immediately.
      await controller.switchSource('custom:paid');
      expect(controller.snapshot.value.activeSourceId, 'custom:paid');
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (paidHttpCalls == 0 && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(paidHttpCalls, greaterThanOrEqualTo(1));

      // 7. Re-enabling confirmBeforeTranslate on a fresh unconfirmed paid source,
      // confirming once prevents subsequent prompts in the same gallery.
      final paidConfig2 = paidConfig.copyWith(
        id: 'custom:paid-2',
        confirmBeforeTranslate: true,
      );
      settings.value = settings.value.copyWith(
        customSources: [
          paidConfig.copyWith(confirmBeforeTranslate: false),
          paidConfig2,
        ],
        sourceOrder: const ['custom:paid-2', 'custom:paid', 'google', 'system'],
      );
      await controller.switchSource('custom:paid-2');
      expect(controller.snapshot.value.notice, isA<ConfirmPaidTranslate>());
      await controller.switchSource('custom:paid-2', confirmed: true);
      expect(controller.snapshot.value.activeSourceId, 'custom:paid-2');
      expect(controller.snapshot.value.notice, isNull);

      // Toggle off and back on with same confirmed paid source -> no second prompt.
      await controller.setEnabled(false);
      await controller.setEnabled(true);
      expect(controller.snapshot.value.enabled, isTrue);
      expect(
        controller.snapshot.value.notice,
        isNot(isA<ConfirmPaidTranslate>()),
      );
    });

    testWidgets(
      'ConfirmPaidTranslate notice card renders cost, continue and free-fallback actions without overflow at 375px',
      (tester) async {
        Get.testMode = true;
        Get.reset();
        Get.put<LocaleService>(LocaleService());
        Get.put<EhSettingService>(_OverlayTestSettings());

        final paidConfig = TranslateSourceConfig(
          id: 'custom:paid-ui',
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'DeepSeek 4.1F',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.parse('https://paid.example/v1'),
          priceCnyPer1kTokens: 0.01,
        );
        final host = FakeImageTranslateHost(
          initialSettings: ImageTranslateSettings(customSources: [paidConfig]),
        );
        addTearDown(host.dispose);

        final ctrl = FakeReaderTranslateController(
          initial: ReaderTranslateSnapshot(
            available: true,
            enabled: false,
            activeSourceId: 'custom:paid-ui',
            currentSers: const [1],
            currentProgress: 0,
            sources: [
              SourceMenuEntry(paidConfig, SourcePageStatus.notYet),
              ...fakeBuiltinSources,
            ],
            modelState: const ModelDownloadState(ModelPhase.ready),
            notice: const ConfirmPaidTranslate(
              sourceId: 'custom:paid-ui',
              estimateCnyPerPage: 0.004,
              suggestedFreeSourceId: 'google',
              action: PaidConfirmAction.enable,
            ),
          ),
        );
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        Get.put<ViewExtController>(
          _OverlayTestReader(_OverlayTestState(), bridge),
        );
        addTearDown(Get.reset);

        tester.view.physicalSize = const Size(375, 812);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        try {
          await tester.pumpWidget(
            _wrapApp(
              const SizedBox.expand(child: ReaderTranslateStatusOverlay()),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.textContaining('DeepSeek 4.1F'), findsOneWidget);
          expect(find.textContaining('¥0.004'), findsOneWidget);
          expect(find.text('继续翻译'), findsOneWidget);
          expect(find.textContaining('改用'), findsOneWidget);

          await tester.tap(
            find.byKey(
              const ValueKey<String>(
                'reader-translate-notice-primary-confirm-paid-enable',
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            ctrl.calls.any(
              (c) =>
                  c.$1 == 'setEnabled' &&
                  c.$2[0] == true &&
                  c.$2[1] == 'custom:paid-ui' &&
                  c.$2.length >= 3 &&
                  c.$2[2] == true,
            ),
            isTrue,
          );
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          bridge.dispose();
        }
      },
    );
  });

  group('Part 2: Double-page spread translation order & status overlay', () {
    test('primary page (ser 2) strictly detects and dispatches translatePage before faster-resolving secondary page (ser 3), which then translates in parallel', () async {
      final tempDir = await Directory.systemTemp.createTemp('spread_order');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final detectOrder = <int>[];
      final translateStartOrder = <int>[];
      final ser2Gate = Completer<void>();
      final ser3EnteredTranslate = Completer<void>();
      final ser2ResolveGate = Completer<void>();

      final detector = _RecordingDetector(
        onDetect: (input) async {
          // Identify page via image width encoded into synthetic PNGs below.
          detectOrder.add(input.width == 240 ? 2 : 3);
          return const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ];
        },
      );

      final pngSer2 = png; // width 240
      final img3 = img.Image(width: 244, height: 320);
      img.fill(img3, color: img.ColorRgba8(250, 250, 250, 255));
      final pngSer3 = Uint8List.fromList(img.encodePng(img3));

      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: detector,
        ocr: _FixedOcr('セリフ'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final customProvider = _GatedParallelProvider(
        onTranslateEnter: (ser) async {
          translateStartOrder.add(ser);
          if (ser == 2) {
            await ser2Gate.future;
          } else if (ser == 3) {
            if (!ser3EnteredTranslate.isCompleted) {
              ser3EnteredTranslate.complete();
            }
          }
        },
      );

      final registry = ProviderRegistry(
        nativeBridge: _StubNativeBridge(),
        secretStore: InMemorySecretStore(),
        googleProvider: customProvider,
        isWindowsOverride: false,
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          sourceOrder: ['google', 'system'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'spread-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async {
              if (ser == 2) {
                // Simulate primary page resolving slower than secondary page!
                await ser2ResolveGate.future;
                return TranslateImageRef(
                  ser: 2,
                  imageKey: 'eh:spread-p2',
                  loadBytes: () async => pngSer2,
                );
              }
              return TranslateImageRef(
                ser: 3,
                imageKey: 'eh:spread-p3',
                loadBytes: () async => pngSer3,
              );
            },
          ),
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
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true, sourceId: 'google');

      // Give ser 3 plenty of time after its instant resolve: it MUST NOT detect
      // or mark itself detecting before ser 2 dispatches!
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(detectOrder, isEmpty);
      expect(translateStartOrder, isEmpty);
      expect(controller.page(3).value.phase, PageTranslatePhase.idle);

      // Release ser 2 resolve -> ser 2 detects, OCRs, and dispatches translatePage.
      // While ser 2's translatePage is still blocked on ser2Gate, ser 3 MUST
      // detect and enter translatePage in parallel!
      ser2ResolveGate.complete();
      await ser3EnteredTranslate.future.timeout(const Duration(seconds: 3));

      expect(detectOrder, equals([2, 3]));
      expect(translateStartOrder, equals([2, 3]));
      expect(ser2Gate.isCompleted, isFalse);

      // Release ser 2 and verify both pages complete cleanly.
      ser2Gate.complete();
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while ((controller.page(2).value.phase != PageTranslatePhase.ready ||
              controller.page(3).value.phase != PageTranslatePhase.ready) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.page(2).value.phase, PageTranslatePhase.ready);
      expect(controller.page(3).value.phase, PageTranslatePhase.ready);
    });

    test('secondary page never deadlocks when primary page fails detection, returns null resolve, or has 0 bubbles', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'spread_no_deadlock',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      for (final mode in const [
        'null_resolve',
        'zero_bubbles',
        'detect_error',
      ]) {
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches_$mode');
        final detector = _RecordingDetector(
          onDetect: (input) async {
            if (input.width == 240) {
              if (mode == 'zero_bubbles') {
                return const [];
              }
              if (mode == 'detect_error') {
                throw const LocalRecognitionFailed('simulated detect error');
              }
            }
            return const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ];
          },
        );
        final img3 = img.Image(width: 244, height: 320);
        img.fill(img3, color: img.ColorRgba8(250, 250, 250, 255));
        final png3 = Uint8List.fromList(img.encodePng(img3));

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            sourceOrder: ['google', 'system'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'deadlock-$mode',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 3,
              groupFn: (ser) => const [2, 3],
              resolveFn: (ser, {cancel}) async {
                if (ser == 2 && mode == 'null_resolve') {
                  return null;
                }
                return TranslateImageRef(
                  ser: ser,
                  imageKey: 'eh:$mode-p$ser',
                  loadBytes: () async => ser == 2 ? png : png3,
                );
              },
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            googleProvider: GoogleProvider(
              translateFn: (text, {required from, required to}) async =>
                  '译:$text',
            ),
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: TranslateScheduler(
            lanes: TranslateLanePool(),
            repository: repo,
            patchStore: patchStore,
            detector: detector,
            ocr: _FixedOcr('セリフ'),
            layoutRunner: const LayoutIsolateRunner(useIsolate: false),
          ),
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );

        controller.onVisibleGroupChanged(const [2, 3], jump: false);
        await controller.setEnabled(true, sourceId: 'google');
        final deadline = DateTime.now().add(const Duration(seconds: 3));
        while (controller.page(3).value.phase != PageTranslatePhase.ready &&
            DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(
          controller.page(3).value.phase,
          PageTranslatePhase.ready,
          reason: 'Secondary page must complete without deadlock in mode=$mode',
        );
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      }
    });

    testWidgets(
      'ReaderTranslateStatusOverlay shows translating when primary spread page is ready and secondary page is still translating',
      (tester) async {
        Get.testMode = true;
        Get.reset();
        Get.put<LocaleService>(LocaleService());
        Get.put<EhSettingService>(_OverlayTestSettings());

        final host = FakeImageTranslateHost();
        addTearDown(host.dispose);
        final ctrl = FakeReaderTranslateController(
          initial: const ReaderTranslateSnapshot(
            available: true,
            enabled: true,
            activeSourceId: 'google',
            currentSers: [2, 3],
            currentProgress: 0.8,
            sources: fakeBuiltinSources,
            modelState: ModelDownloadState(ModelPhase.ready),
            busy: true,
          ),
        );
        ctrl.setPage(
          2,
          const PageTranslateState(
            ser: 2,
            phase: PageTranslatePhase.ready,
            progress: 1.0,
          ),
        );
        ctrl.setPage(
          3,
          const PageTranslateState(
            ser: 3,
            phase: PageTranslatePhase.translating,
            progress: 0.6,
          ),
        );
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        Get.put<ViewExtController>(
          _OverlayTestReader(_OverlayTestState(), bridge),
        );
        addTearDown(Get.reset);

        try {
          await tester.pumpWidget(
            _wrapApp(
              const SizedBox.expand(child: ReaderTranslateStatusOverlay()),
            ),
          );
          await tester.pump();

          expect(
            find.byKey(
              const ValueKey<String>('reader-translate-status-capsule'),
            ),
            findsOneWidget,
          );
          expect(find.text('翻译中'), findsOneWidget);
          expect(find.text('翻译完成'), findsNothing);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          bridge.dispose();
        }
      },
    );
  });

  group('Review fixes regression (Sol 7 items)', () {
    test('1. retranslatePage and retranslateBubble block unconfirmed paid source with 0 requests/writes, then proceed when confirmed', () async {
      final tempDir = await Directory.systemTemp.createTemp('paid_retrans');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final secrets = InMemorySecretStore();
      await secrets.write('custom:paid-rt', 'sk-rt');

      var paidHttpCalls = 0;
      final paidDio = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          paidHttpCalls++;
          final body = jsonDecode(
            (options.data as Map<Object?, Object?>)['messages'] != null
                ? ((options.data as Map<Object?, Object?>)['messages']
                              as List<Object?>)
                          .cast<Map<Object?, Object?>>()[1]['content']!
                      as String
                : '{}',
          ) as Map<String, Object?>;
          final translated = {for (final k in body.keys) k: '付费译:$k'};
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': jsonEncode(translated)},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final paidCfg = TranslateSourceConfig(
        id: 'custom:paid-rt',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Paid RT',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://paid-rt.example/v1'),
        model: 'deepseek-4.1f',
        secretRef: 'custom:paid-rt',
        priceCnyPer1kTokens: 0.01,
        confirmBeforeTranslate: true,
      );

      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          customSources: [paidCfg],
          sourceOrder: const ['custom:paid-rt', 'google', 'system'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('おはよう'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final registry = ProviderRegistry(
        nativeBridge: _StubNativeBridge(),
        secretStore: secrets,
        httpClient: paidDio,
        googleProvider: GoogleProvider(
          translateFn: (text, {required from, required to}) async => '免费译',
        ),
        isWindowsOverride: false,
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'paid-rt-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (_) => const [1],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:paidrt0001',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: registry,
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // 1a. Disabled state with unconfirmed paid default source -> retranslatePage must block!
      expect(controller.snapshot.value.enabled, isFalse);
      expect(controller.snapshot.value.activeSourceId, 'custom:paid-rt');
      await controller.retranslatePage(1);
      expect(paidHttpCalls, 0);
      expect(await repo.getLayer('eh:paidrt0001'), isNull);
      expect(controller.snapshot.value.enabled, isFalse);
      expect(
        controller.snapshot.value.notice,
        isA<ConfirmPaidTranslate>()
            .having(
              (n) => n.action,
              'action',
              PaidConfirmAction.retranslatePage,
            )
            .having((n) => n.sourceId, 'sourceId', 'custom:paid-rt')
            .having((n) => n.ser, 'ser', 1),
      );

      // 1b. Switch to free source, translate page, then try retranslateBubble with unconfirmed paid source.
      await controller.setEnabled(true, sourceId: 'google');
      final deadlineFree = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(1).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(deadlineFree)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final layerBefore = await repo.getLayer('eh:paidrt0001');
      expect(layerBefore, isNotNull);
      final bubbleId = layerBefore!.bubbles.first.id;

      await controller.retranslateBubble(
        1,
        bubbleId,
        sourceId: 'custom:paid-rt',
      );
      expect(paidHttpCalls, 0);
      expect(controller.snapshot.value.activeSourceId, 'google');
      expect(
        controller.snapshot.value.notice,
        isA<ConfirmPaidTranslate>()
            .having(
              (n) => n.action,
              'action',
              PaidConfirmAction.retranslateBubble,
            )
            .having((n) => n.sourceId, 'sourceId', 'custom:paid-rt')
            .having((n) => n.ser, 'ser', 1)
            .having((n) => n.bubbleId, 'bubbleId', bubbleId),
      );
      final layerUnchanged = await repo.getLayer('eh:paidrt0001');
      expect(layerUnchanged!.pins, isEmpty);

      // Confirming retranslateBubble runs paid provider, pins bubble, and caches confirmation.
      await controller.retranslateBubble(
        1,
        bubbleId,
        sourceId: 'custom:paid-rt',
        confirmed: true,
      );
      expect(paidHttpCalls, 1);
      final layerAfter = await repo.getLayer('eh:paidrt0001');
      expect(layerAfter!.pins.containsKey(bubbleId), isTrue);
    });

    testWidgets(
      '1c. ConfirmPaidTranslate notice card handles retranslatePage and retranslateBubble primary/secondary/dismiss actions',
      (tester) async {
        Get.testMode = true;
        Get.reset();
        Get.put<LocaleService>(LocaleService());
        Get.put<EhSettingService>(_OverlayTestSettings());

        final paidConfig = TranslateSourceConfig(
          id: 'custom:paid-card',
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'Paid Card',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.parse('https://paid-card.example/v1'),
          priceCnyPer1kTokens: 0.01,
        );
        final host = FakeImageTranslateHost(
          initialSettings: ImageTranslateSettings(customSources: [paidConfig]),
        );
        addTearDown(host.dispose);

        final ctrl = FakeReaderTranslateController(
          initial: ReaderTranslateSnapshot(
            available: true,
            enabled: false,
            activeSourceId: 'custom:paid-card',
            currentSers: const [3],
            currentProgress: 0,
            sources: [
              SourceMenuEntry(paidConfig, SourcePageStatus.notYet),
              ...fakeBuiltinSources,
            ],
            modelState: const ModelDownloadState(ModelPhase.ready),
            notice: const ConfirmPaidTranslate(
              sourceId: 'custom:paid-card',
              estimateCnyPerPage: 0.004,
              suggestedFreeSourceId: 'google',
              action: PaidConfirmAction.retranslateBubble,
              ser: 3,
              bubbleId: 'b7',
            ),
          ),
        );
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        Get.put<ViewExtController>(
          _OverlayTestReader(_OverlayTestState(), bridge),
        );
        addTearDown(Get.reset);

        try {
          await tester.pumpWidget(
            _wrapApp(
              const SizedBox.expand(child: ReaderTranslateStatusOverlay()),
            ),
          );
          await tester.pumpAndSettle();

          // Primary button -> retranslateBubble(3, 'b7', sourceId: 'custom:paid-card', confirmed: true)
          await tester.tap(
            find.byKey(
              const ValueKey<String>(
                'reader-translate-notice-primary-confirm-paid-enable',
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            ctrl.calls.any(
              (c) =>
                  c.$1 == 'retranslateBubble' &&
                  c.$2[0] == 3 &&
                  c.$2[1] == 'b7' &&
                  c.$2[2] == 'custom:paid-card' &&
                  c.$2.length >= 4 &&
                  c.$2[3] == true,
            ),
            isTrue,
          );

          // Secondary button for retranslatePage -> enables free source & retranslates target page.
          ctrl.snapshot.value = ReaderTranslateSnapshot(
            available: true,
            enabled: false,
            activeSourceId: 'custom:paid-card',
            currentSers: const [3],
            currentProgress: 0,
            sources: [
              SourceMenuEntry(paidConfig, SourcePageStatus.notYet),
              ...fakeBuiltinSources,
            ],
            modelState: const ModelDownloadState(ModelPhase.ready),
            notice: const ConfirmPaidTranslate(
              sourceId: 'custom:paid-card',
              estimateCnyPerPage: 0.004,
              suggestedFreeSourceId: 'google',
              action: PaidConfirmAction.retranslatePage,
              ser: 3,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(
              const ValueKey<String>(
                'reader-translate-notice-secondary-confirm-paid-enable',
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            ctrl.calls.any(
              (c) =>
                  c.$1 == 'retranslatePage' &&
                  c.$2[0] == 3 &&
                  c.$2.length >= 2 &&
                  c.$2[1] == 'google',
            ),
            isTrue,
          );
          expect(ctrl.calls.where((c) => c.$1 == 'setEnabled'), isEmpty);
          expect(ctrl.calls.where((c) => c.$1 == 'switchSource'), isEmpty);

          // Primary & secondary buttons for rerecognizeBubble.
          ctrl.snapshot.value = ReaderTranslateSnapshot(
            available: true,
            enabled: true,
            activeSourceId: 'custom:paid-card',
            currentSers: const [3],
            currentProgress: 0,
            sources: [
              SourceMenuEntry(paidConfig, SourcePageStatus.notYet),
              ...fakeBuiltinSources,
            ],
            modelState: const ModelDownloadState(ModelPhase.ready),
            notice: const ConfirmPaidTranslate(
              sourceId: 'custom:paid-card',
              estimateCnyPerPage: 0.004,
              suggestedFreeSourceId: 'google',
              action: PaidConfirmAction.rerecognizeBubble,
              ser: 3,
              bubbleId: 'b9',
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(
              const ValueKey<String>(
                'reader-translate-notice-primary-confirm-paid-enable',
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            ctrl.calls.any(
              (c) =>
                  c.$1 == 'rerecognizeBubble' &&
                  c.$2[0] == 3 &&
                  c.$2[1] == 'b9' &&
                  c.$2[2] == 'custom:paid-card' &&
                  c.$2[3] == true,
            ),
            isTrue,
          );
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          bridge.dispose();
        }
      },
    );

    test('2. deleting active source while enabled never auto-charges unconfirmed paid fallback source', () async {
      final tempDir = await Directory.systemTemp.createTemp('del_fallback');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final secrets = InMemorySecretStore();
      await secrets.write('custom:paid-a', 'sk-a');
      await secrets.write('custom:paid-b', 'sk-b');

      var paidBCalls = 0;
      final httpClient = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          if (options.uri.host == 'paid-b.example') {
            paidBCalls++;
          }
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '{"b0":"已译"}'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final paidA = TranslateSourceConfig(
        id: 'custom:paid-a',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Paid A',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://paid-a.example/v1'),
        model: 'm-a',
        secretRef: 'custom:paid-a',
        confirmBeforeTranslate: false,
      );
      final paidB = TranslateSourceConfig(
        id: 'custom:paid-b',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Paid B',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://paid-b.example/v1'),
        model: 'm-b',
        secretRef: 'custom:paid-b',
        priceCnyPer1kTokens: 0.02,
        confirmBeforeTranslate: true,
      );

      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          customSources: [paidA, paidB],
          sourceOrder: const ['custom:paid-b', 'custom:paid-a', 'google'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('テスト'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'del-fallback-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (_) => const [1],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:delfallback1',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: secrets,
          httpClient: httpClient,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Enable using Paid A (confirmBeforeTranslate=false).
      await controller.setEnabled(true, sourceId: 'custom:paid-a');
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(1).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.snapshot.value.enabled, isTrue);
      expect(controller.snapshot.value.activeSourceId, 'custom:paid-a');

      // Delete Paid A while Paid B (unconfirmed paid) is first in sourceOrder.
      settings.value = settings.value.copyWith(
        customSources: [paidB],
        sourceOrder: const ['custom:paid-b', 'google'],
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));

      // Must disable, switch target to Paid B, emit ConfirmPaidTranslate, and make ZERO calls to Paid B!
      expect(paidBCalls, 0);
      expect(controller.snapshot.value.enabled, isFalse);
      expect(controller.snapshot.value.activeSourceId, 'custom:paid-b');
      expect(
        controller.snapshot.value.notice,
        isA<ConfirmPaidTranslate>()
            .having((n) => n.sourceId, 'sourceId', 'custom:paid-b')
            .having((n) => n.action, 'action', PaidConfirmAction.enable),
      );
    });

    test('3. setEnabled(false) stops waiting secondary spread page from detecting/requesting while letting already-dispatched OpenAI HTTP finish caching', () async {
      final tempDir = await Directory.systemTemp.createTemp('disable_spread');
      addTearDown(() => tempDir.delete(recursive: true));

      final png2 = _samplePagePng();
      final img3 = img.Image(width: 242, height: 320);
      img.fill(img3, color: img.ColorRgba8(250, 250, 250, 255));
      final png3 = Uint8List.fromList(img.encodePng(img3));

      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final secrets = InMemorySecretStore();
      await secrets.write('custom:slow-openai', 'sk-slow');

      final detectedSers = <int>[];
      final httpRequests = <String>[];
      var dioCancelTriggered = false;
      final page2HttpEntered = Completer<void>();
      final releasePage2Http = Completer<void>();
      final page2HttpFinished = Completer<void>();

      final slowDio = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          final cancelToken = options.cancelToken;
          cancelToken?.whenCancel.then((_) => dioCancelTriggered = true);
          final userMsg =
              ((options.data as Map<Object?, Object?>)['messages']
                          as List<Object?>)
                      .cast<Map<Object?, Object?>>()[1]['content']!
                  as String;
          httpRequests.add(userMsg);
          if (!page2HttpEntered.isCompleted) {
            page2HttpEntered.complete();
          }
          await releasePage2Http.future;
          final map = jsonDecode(userMsg) as Map<String, Object?>;
          final resp = dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      for (final k in map.keys) k: '完成:$k',
                    }),
                  },
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
          if (!page2HttpFinished.isCompleted) {
            page2HttpFinished.complete();
          }
          return resp;
        });

      final gatePage2Detect = Completer<void>();
      final page2DetectEntered = Completer<void>();
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (input) async {
            final ser = input.width == 240 ? 2 : 3;
            detectedSers.add(ser);
            if (ser == 2) {
              if (!page2DetectEntered.isCompleted) {
                page2DetectEntered.complete();
              }
              await gatePage2Detect.future;
            }
            return const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ];
          },
        ),
        ocr: _FixedOcr('テスト'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final paidCfg = TranslateSourceConfig(
        id: 'custom:slow-openai',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Slow OpenAI',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://slow-openai.example/v1'),
        model: 'deepseek-4.1f',
        secretRef: 'custom:slow-openai',
        confirmBeforeTranslate: false,
      );

      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          customSources: [paidCfg],
          sourceOrder: const ['custom:slow-openai', 'google'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'disable-spread-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:disablesp$ser',
              loadBytes: () async => ser == 2 ? png2 : png3,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: secrets,
          httpClient: slowDio,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true);
      await page2DetectEntered.future;

      // Turn OFF while page 2 is still in detect and page 3 is waiting on waitForPreviousDispatch.
      await controller.setEnabled(false);
      gatePage2Detect.complete();
      await Future<void>.delayed(const Duration(milliseconds: 120));

      // Neither page 2 (which hadn't dispatched HTTP yet) nor page 3 should have sent HTTP,
      // and page 3 must NOT have entered detect!
      expect(detectedSers, equals([2]));
      expect(httpRequests, isEmpty);

      // Now verify: if page 2 HAS already dispatched OpenAI HTTP and then user disables,
      // page 2's HTTP request is NOT cancelled via dioCancel and still writes cache!
      final controller2 = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'disable-after-dispatch-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 2,
            groupFn: (_) => const [2],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:disafter2',
              loadBytes: () async => png2,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: secrets,
          httpClient: slowDio,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller2.dispose);
      controller2.onVisibleGroupChanged(const [2], jump: false);
      await controller2.setEnabled(true);
      await page2HttpEntered.future;

      // Disable after HTTP is already dispatched -> dioCancel must NOT be triggered.
      await controller2.setEnabled(false);
      expect(dioCancelTriggered, isFalse);

      releasePage2Http.complete();
      await page2HttpFinished.future;
      final deadlineCache = DateTime.now().add(const Duration(seconds: 3));
      while ((await repo.getLayer('eh:disafter2'))?.results.isEmpty != false &&
          DateTime.now().isBefore(deadlineCache)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final cached = await repo.getLayer('eh:disafter2');
      expect(cached?.results.isNotEmpty, isTrue);
    });

    test('4. Real OpenAiCompatibleProvider holds secondary page during slow Keychain read, then runs in parallel once primary HTTP post starts', () async {
      final tempDir = await Directory.systemTemp.createTemp('slow_keychain');
      addTearDown(() => tempDir.delete(recursive: true));

      final png2 = _samplePagePng();
      final img3 = img.Image(width: 244, height: 320);
      img.fill(img3, color: img.ColorRgba8(250, 250, 250, 255));
      final png3 = Uint8List.fromList(img.encodePng(img3));

      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      final firstKeychainReadEntered = Completer<void>();
      final releaseFirstKeychainRead = Completer<void>();
      final slowSecrets = _SlowSecretStore(
        {'custom:kc-openai': 'sk-kc-secret'},
        onFirstRead: () async {
          if (!firstKeychainReadEntered.isCompleted) {
            firstKeychainReadEntered.complete();
          }
          await releaseFirstKeychainRead.future;
        },
      );

      final detectedSers = <int>[];
      final postStartedOrder = <int>[];
      final page2PostStarted = Completer<void>();
      final page3PostStarted = Completer<void>();
      final releaseAllPosts = Completer<void>();

      final httpClient = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          final userJson =
              ((options.data as Map<Object?, Object?>)['messages']
                          as List<Object?>)
                      .cast<Map<Object?, Object?>>()[1]['content']!
                  as String;
          final map = jsonDecode(userJson) as Map<String, Object?>;
          final ser = map.values.any((v) => v == '页2原文') ? 2 : 3;
          postStartedOrder.add(ser);
          if (ser == 2 && !page2PostStarted.isCompleted) {
            page2PostStarted.complete();
          }
          if (ser == 3 && !page3PostStarted.isCompleted) {
            page3PostStarted.complete();
          }
          await releaseAllPosts.future;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      for (final k in map.keys) k: '已译$ser:$k',
                    }),
                  },
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (input) async {
            final ser = input.width == 240 ? 2 : 3;
            detectedSers.add(ser);
            return const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ];
          },
        ),
        ocr: _DynamicOcr(() {
          var n = 0;
          return (_) => (++n == 1) ? '页2原文' : '页3原文';
        }()),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final cfg = TranslateSourceConfig(
        id: 'custom:kc-openai',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Keychain OpenAI',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://kc-openai.example/v1'),
        model: 'deepseek-4.1f',
        secretRef: 'custom:kc-openai',
        confirmBeforeTranslate: false,
      );

      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          customSources: [cfg],
          sourceOrder: const ['custom:kc-openai', 'google'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'slow-kc-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:slowkc000$ser',
              loadBytes: () async => ser == 2 ? png2 : png3,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: slowSecrets,
          httpClient: httpClient,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      // Verify OpenAiCompatibleProvider is genuinely instantiated by registry.
      expect(
        ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: slowSecrets,
          httpClient: httpClient,
          isWindowsOverride: false,
        ).findById('custom:kc-openai', settings.value),
        isA<OpenAiCompatibleProvider>(),
      );

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true);

      // Wait until page 2 enters slow Keychain read.
      await firstKeychainReadEntered.future;
      await Future<void>.delayed(const Duration(milliseconds: 60));

      // While page 2 is still blocked in Keychain (HTTP post not yet issued),
      // page 3 MUST NOT have started detection or HTTP!
      expect(detectedSers, equals([2]));
      expect(postStartedOrder, isEmpty);

      // Release Keychain -> page 2 invokes dio.postUri -> page 3 immediately detects
      // and invokes its own dio.postUri in parallel while page 2 HTTP is still pending!
      releaseFirstKeychainRead.complete();
      await page2PostStarted.future.timeout(const Duration(seconds: 3));
      await page3PostStarted.future.timeout(const Duration(seconds: 3));

      expect(detectedSers, equals([2, 3]));
      expect(postStartedOrder, equals([2, 3]));

      releaseAllPosts.complete();
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while ((controller.page(2).value.phase != PageTranslatePhase.ready ||
              controller.page(3).value.phase != PageTranslatePhase.ready) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.page(2).value.phase, PageTranslatePhase.ready);
      expect(controller.page(3).value.phase, PageTranslatePhase.ready);
    });

    test('5a. ImageTranslateService.updateSettings saves before mutating settings.value and never broadcasts dirty state on save failure', () async {
      final tempDir = await Directory.systemTemp.createTemp('svc_rollback');
      addTearDown(() => tempDir.delete(recursive: true));
      final failingStore = _ToggleFailSettingsStore();
      final svc = ImageTranslateService(
        settingsStore: failingStore,
        secretStore: InMemorySecretStore(),
        repository: InMemoryLayerRepository(),
        patchStore: PatchStore('${tempDir.path}/patches'),
        modelAssets: ModelAssetsManager(
          modelsDir: '${tempDir.path}/models',
          specs: const [],
          allowUnverifiedForTest: true,
        ),
        nativeBridge: _StubNativeBridge(),
        deviceCondition: _StubProbe(),
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          isWindowsOverride: false,
        ),
        scheduler: TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: InMemoryLayerRepository(),
          patchStore: PatchStore('${tempDir.path}/patches2'),
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr(),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        ),
      );
      var listenerNotifications = 0;
      svc.settings.addListener(() => listenerNotifications++);
      failingStore.failNextSave = true;
      await expectLater(
        svc.reorderSources(const ['google', 'system']),
        throwsA(isA<StateError>()),
      );
      expect(
        svc.settings.value.sourceOrder,
        equals(['system', 'google', 'bili']),
      );
      expect(listenerNotifications, 0);
    });

    testWidgets(
      '5b. Settings reorder ignores stale out-of-order listSources and rolls back on save failure',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        addTearDown(() {
          PlatformCapabilities.debugHostPlatformOverride = null;
        });
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(412, 1200);
        addTearDown(tester.view.reset);

        final staleListCompleter = Completer<void>();
        final racingHost = _RacingReorderHost(
          staleListCompleter: staleListCompleter,
        );
        addTearDown(racingHost.dispose);

        await tester.pumpWidget(
          _wrapApp(ImageTranslateSettingPage(hostOverride: racingHost)),
        );
        await tester.pumpAndSettle();

        // Trigger a slow background reload (e.g. from unrelated setting change) that will resolve late.
        racingHost.holdNextListSources = true;
        await racingHost.updateSettings(
          (old) => old.copyWith(showButton: false),
        );
        await tester.pump();

        // Before slow listSources completes, drag 'system' below 'google' via SliverReorderableList.
        final reorderable = tester.widget<SliverReorderableList>(
          find.byKey(const ValueKey<String>('img-tr-sources-reorderable')),
        );
        reorderable.onReorderItem!(0, 1);
        await tester.pumpAndSettle();

        // Now release the earlier stale listSources (which captured ['system', 'google']).
        staleListCompleter.complete();
        await tester.pumpAndSettle();

        // UI must keep ['google', 'system'] ('默认' on google), NOT revert to stale ['system', 'google']!
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('img-tr-source-google')),
            matching: find.text('默认'),
          ),
          findsOneWidget,
        );

        // Now fail the next reorderSources -> UI rolls back to last committed ['google', 'system'].
        racingHost.failNextReorder = true;
        final reorderable2 = tester.widget<SliverReorderableList>(
          find.byKey(const ValueKey<String>('img-tr-sources-reorderable')),
        );
        reorderable2.onReorderItem!(0, 1);
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('img-tr-source-google')),
            matching: find.text('默认'),
          ),
          findsOneWidget,
        );
      },
    );

    test('6. updateCustomSource repairs empty secretRef "" and testSource safely skips empty secretRef', () async {
      final tempDir = await Directory.systemTemp.createTemp('empty_secret');
      addTearDown(() => tempDir.delete(recursive: true));

      final secrets = _RecordingSecretStore();
      final store = _MapSettingsStore();
      await store.save(
        ImageTranslateSettings(
          customSources: [
            TranslateSourceConfig(
              id: 'custom:empty-ref',
              kind: TranslateSourceKind.openAiCompatible,
              displayName: 'EmptyRef API',
              builtin: false,
              cost: TranslateCostTier.paid,
              endpoint: Uri.parse('https://empty-ref.example/v1'),
              model: 'gpt-4o-mini',
              secretRef: '',
            ),
          ],
          sourceOrder: const ['custom:empty-ref', 'system', 'google'],
        ),
      );

      final service = ImageTranslateService(
        settingsStore: store,
        secretStore: secrets,
        repository: InMemoryLayerRepository(),
        patchStore: PatchStore('${tempDir.path}/patches'),
        modelAssets: ModelAssetsManager(
          modelsDir: '${tempDir.path}/models',
          specs: const [],
          allowUnverifiedForTest: true,
        ),
        nativeBridge: _StubNativeBridge(),
        deviceCondition: _StubProbe(),
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: secrets,
          isWindowsOverride: false,
        ),
        scheduler: TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: InMemoryLayerRepository(),
          patchStore: PatchStore('${tempDir.path}/patches2'),
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr(),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        ),
      );
      await service.initialize();

      // testSource with blank apiKey and secretRef=="" must NOT call secretStore.read("").
      await service.testSource(
        TranslateSourceDraft(
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'EmptyRef API',
          endpoint: Uri.parse('https://empty-ref.example/v1'),
          model: 'gpt-4o-mini',
        ),
        apiKey: '',
        existingSourceId: 'custom:empty-ref',
      );
      expect(secrets.readKeys, isNot(contains('')));

      // updateCustomSource with new apiKey replaces "" with 'custom:<id>' and writes secret.
      final updated = await service.updateCustomSource(
        'custom:empty-ref',
        TranslateSourceDraft(
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'EmptyRef API Fixed',
          endpoint: Uri.parse('https://empty-ref.example/v1'),
          model: 'gpt-4o-mini',
        ),
        apiKey: 'sk-repaired',
      );
      expect(updated.secretRef, 'custom:custom:empty-ref');
      expect(await secrets.read(updated.secretRef!), 'sk-repaired');
    });

    test('7. Disabling after translation transitions active source status to cached (and to notYet after cache clear)', () async {
      final tempDir = await Directory.systemTemp.createTemp('disable_cached');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          sourceOrder: ['google', 'system'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('ありがとう'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'disable-cached-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (_) => const [1],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:discached1',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          googleProvider: GoogleProvider(
            translateFn: (text, {required from, required to}) async => '谢谢',
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      await controller.setEnabled(true);
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(1).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(
        controller.snapshot.value.sources
            .singleWhere((s) => s.config.id == 'google')
            .pageStatus,
        SourcePageStatus.showing,
      );

      // Turn OFF translation -> status must refresh to `cached` (so menu shows "当前默认 · 本页已翻过").
      await controller.setEnabled(false);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(
        controller.snapshot.value.sources
            .singleWhere((s) => s.config.id == 'google')
            .pageStatus,
        SourcePageStatus.cached,
      );

      // Clear cache & trigger refresh -> status drops back to `notYet` (no false cached indicator).
      await repo.deleteAll();
      settings.value = settings.value.copyWith(showButton: false);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(
        controller.snapshot.value.sources
            .singleWhere((s) => s.config.id == 'google')
            .pageStatus,
        SourcePageStatus.notYet,
      );
    });
  });

  group('R2 review fixes regression (Sol 6 items)', () {
    test('R2-1a. setEnabled(false) during OpenAI _resolveApiKey aborts via shouldDispatch with 0 HTTP calls', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_keychain');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final readEntered = Completer<void>();
      final releaseRead = Completer<void>();
      final slowSecrets = _SlowSecretStore(
        {'custom:kc-abort': 'sk-abort'},
        onFirstRead: () async {
          if (!readEntered.isCompleted) {
            readEntered.complete();
          }
          await releaseRead.future;
        },
      );
      var httpCalls = 0;
      final httpClient = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((_) async {
          httpCalls++;
          throw StateError('HTTP must not be called after setEnabled(false)');
        });

      final cfg = TranslateSourceConfig(
        id: 'custom:kc-abort',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'KC Abort',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://kc-abort.example/v1'),
        model: 'deepseek-4.1f',
        secretRef: 'custom:kc-abort',
        confirmBeforeTranslate: false,
      );
      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          customSources: [cfg],
          sourceOrder: const ['custom:kc-abort', 'google'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('おはよう'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r2-kc-abort-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (_) => const [1],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:r2kcabort1',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: slowSecrets,
          httpClient: httpClient,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      await controller.setEnabled(true);
      await readEntered.future.timeout(const Duration(seconds: 3));

      // Disable while OpenAI provider is still awaiting Keychain read.
      await controller.setEnabled(false);
      releaseRead.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(httpCalls, 0);
    });

    test('R2-1b. setEnabled(false) during async estimateCostCny aborts before translatePage is invoked', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_est_abort');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final estEntered = Completer<void>();
      final releaseEst = Completer<void>();
      var translateCalls = 0;

      final slowEstProvider = _SlowEstimateProvider(
        onEstimate: () async {
          if (!estEntered.isCompleted) {
            estEntered.complete();
          }
          await releaseEst.future;
        },
        onTranslate: () => translateCalls++,
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          sourceOrder: ['google', 'system'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('テスト'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r2-est-abort-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (_) => const [1],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:r2estabrt1',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          googleProvider: slowEstProvider,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      await controller.setEnabled(true);
      await estEntered.future.timeout(const Duration(seconds: 3));

      await controller.setEnabled(false);
      releaseEst.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(translateCalls, 0);
    });

    test('R2-2. rerecognizeBubble on unconfirmed paid source performs 0 OCR, 0 DB writes, and 0 HTTP calls until confirmed', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_reocr_paid');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final secrets = InMemorySecretStore();
      await secrets.write('custom:paid-ocr', 'sk-ocr');

      var ocrCalls = 0;
      var paidHttpCalls = 0;
      final httpClient = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          paidHttpCalls++;
          final msg =
              ((options.data as Map<Object?, Object?>)['messages']
                          as List<Object?>)
                      .cast<Map<Object?, Object?>>()[1]['content']!
                  as String;
          final map = jsonDecode(msg) as Map<String, Object?>;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      for (final k in map.keys) k: '重识付费译:$k',
                    }),
                  },
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final paidCfg = TranslateSourceConfig(
        id: 'custom:paid-ocr',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Paid OCR',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://paid-ocr.example/v1'),
        model: 'deepseek-4.1f',
        secretRef: 'custom:paid-ocr',
        priceCnyPer1kTokens: 0.01,
        confirmBeforeTranslate: true,
      );

      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          customSources: [paidCfg],
          sourceOrder: const ['google', 'custom:paid-ocr', 'system'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _DynamicOcr((_) {
          ocrCalls++;
          return ocrCalls == 1 ? '初回OCR' : '再認識OCR';
        }),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r2-reocr-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (_) => const [1],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:r2reocr001',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: secrets,
          httpClient: httpClient,
          googleProvider: GoogleProvider(
            translateFn: (text, {required from, required to}) async =>
                '免费:$text',
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      // First translate with free Google source so layer & bubble exist.
      await controller.setEnabled(true);
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(1).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final layerBefore = await repo.getLayer('eh:r2reocr001');
      expect(layerBefore, isNotNull);
      final bubble = layerBefore!.bubbles.first;
      final ocrCallsBefore = ocrCalls;
      final ocrRevBefore = bubble.ocrRevision;

      // Unconfirmed rerecognizeBubble targeting unconfirmed paid source -> 0 OCR, 0 DB write, 0 HTTP!
      await controller.rerecognizeBubble(
        1,
        bubble.id,
        sourceId: 'custom:paid-ocr',
      );
      expect(ocrCalls, ocrCallsBefore);
      expect(paidHttpCalls, 0);
      final layerAfterBlocked = await repo.getLayer('eh:r2reocr001');
      expect(layerAfterBlocked!.bubbles.first.ocrRevision, ocrRevBefore);
      expect(layerAfterBlocked.bubbles.first.sourceText, '初回OCR');
      expect(
        controller.snapshot.value.notice,
        isA<ConfirmPaidTranslate>()
            .having(
              (n) => n.action,
              'action',
              PaidConfirmAction.rerecognizeBubble,
            )
            .having((n) => n.sourceId, 'sourceId', 'custom:paid-ocr')
            .having((n) => n.ser, 'ser', 1)
            .having((n) => n.bubbleId, 'bubbleId', bubble.id),
      );

      // Confirmed rerecognizeBubble -> executes OCR, increments ocrRevision, translates with paid source!
      await controller.rerecognizeBubble(
        1,
        bubble.id,
        sourceId: 'custom:paid-ocr',
        confirmed: true,
      );
      expect(ocrCalls, ocrCallsBefore + 1);
      expect(paidHttpCalls, 1);
      final layerAfterConfirmed = await repo.getLayer('eh:r2reocr001');
      expect(
        layerAfterConfirmed!.bubbles.first.ocrRevision,
        greaterThan(ocrRevBefore),
      );
      expect(layerAfterConfirmed.bubbles.first.sourceText, '再認識OCR');
    });

    test('R2-3. explicit retranslateGallery while disabled actually retranslates all pages without being blocked by requireEnabled', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_gal_dis');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final translatedSers = <int>[];

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          sourceOrder: ['google', 'system'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('一括'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r2-gal-dis-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 2,
            groupFn: (ser) => [ser],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:r2galdis0$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          googleProvider: _GatedParallelProvider(
            onTranslateEnter: (ser) async {
              translatedSers.add(ser);
            },
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(controller.snapshot.value.enabled, isFalse);
      await controller.retranslateGallery();

      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (translatedSers.length < 2 && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(translatedSers.toSet(), equals({1, 2}));
      expect(
        (await repo.getLayer('eh:r2galdis01'))?.results.isNotEmpty,
        isTrue,
      );
      expect(
        (await repo.getLayer('eh:r2galdis02'))?.results.isNotEmpty,
        isTrue,
      );
    });

    test('R2-4. single-page retranslatePage(ser, sourceId: freeId) on enabled double-page spread schedules once and preserves strict spread handoff', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_retrans_sp');
      addTearDown(() => tempDir.delete(recursive: true));

      final png2 = _samplePagePng();
      final img3 = img.Image(width: 244, height: 320);
      img.fill(img3, color: img.ColorRgba8(250, 250, 250, 255));
      final png3 = Uint8List.fromList(img.encodePng(img3));

      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final detectOrder = <int>[];
      final page2DetectEntered = Completer<void>();
      final releasePage2Detect = Completer<void>();
      final page2TranslateDispatched = Completer<void>();
      final page3TranslateDispatched = Completer<void>();
      final releaseTranslate = Completer<void>();
      var page2GoogleCalls = 0;

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (input) async {
            final ser = input.width == 240 ? 2 : 3;
            detectOrder.add(ser);
            if (ser == 2 && !page2DetectEntered.isCompleted) {
              page2DetectEntered.complete();
              await releasePage2Detect.future;
            }
            return const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ];
          },
        ),
        ocr: _FixedOcr('見開き'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final paidCfg = TranslateSourceConfig(
        id: 'custom:paid-sp',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Paid Spread',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://paid-sp.example/v1'),
        model: 'deepseek-4.1f',
        confirmBeforeTranslate: true,
      );
      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          customSources: [paidCfg],
          sourceOrder: const ['system', 'google', 'custom:paid-sp'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r2-retrans-sp-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:r2retsp00$ser',
              loadBytes: () async => ser == 2 ? png2 : png3,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          googleProvider: _GatedParallelProvider(
            onTranslateEnter: (ser) async {
              if (ser == 2) {
                page2GoogleCalls++;
                if (!page2TranslateDispatched.isCompleted) {
                  page2TranslateDispatched.complete();
                }
              }
              if (ser == 3 && !page3TranslateDispatched.isCompleted) {
                page3TranslateDispatched.complete();
              }
              await releaseTranslate.future;
            },
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      // Start enabled on [2, 3] with 'system' (unsupported -> fails quickly, enabled stays true).
      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true);
      await page2DetectEntered.future;
      // Release initial detect for system and wait for it to settle.
      releasePage2Detect.complete();
      await Future<void>.delayed(const Duration(milliseconds: 60));

      // Reset counters for the atomic retranslatePage(2, sourceId: 'google') test!
      detectOrder.clear();
      await repo.deleteAll();
      final p2DetectGate2 = Completer<void>();
      final p2DetectEntered2 = Completer<void>();
      final scheduler2 = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (input) async {
            final ser = input.width == 240 ? 2 : 3;
            detectOrder.add(ser);
            if (ser == 2 && !p2DetectEntered2.isCompleted) {
              p2DetectEntered2.complete();
              await p2DetectGate2.future;
            }
            return const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ];
          },
        ),
        ocr: _FixedOcr('見開き2'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      final controller2 = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r2-retrans-sp-gid2',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:r2retsp20$ser',
              loadBytes: () async => ser == 2 ? png2 : png3,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          googleProvider: _GatedParallelProvider(
            onTranslateEnter: (ser) async {
              if (ser == 2) {
                page2GoogleCalls++;
                if (!page2TranslateDispatched.isCompleted) {
                  page2TranslateDispatched.complete();
                }
              }
              if (ser == 3 && !page3TranslateDispatched.isCompleted) {
                page3TranslateDispatched.complete();
              }
              await releaseTranslate.future;
            },
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler2,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller2.dispose);
      // Enable with system on [2, 3] first, then switch-and-retranslate page 2 to google in ONE call.
      controller2.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller2.setEnabled(true);
      // Complete the system detect gate immediately only after retranslatePage switches source.
      final retransFuture = controller2.retranslatePage(2, sourceId: 'google');
      await p2DetectEntered2.future.timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // While page 2 has not yet dispatched google translation, page 3 MUST NOT have started detecting!
      expect(detectOrder.where((s) => s == 3), isEmpty);
      expect(controller2.snapshot.value.activeSourceId, 'google');

      // Release page 2 detect -> page 2 dispatches google -> page 3 immediately starts & dispatches in parallel!
      p2DetectGate2.complete();
      await page2TranslateDispatched.future.timeout(const Duration(seconds: 3));
      await page3TranslateDispatched.future.timeout(const Duration(seconds: 3));
      releaseTranslate.complete();
      await retransFuture.timeout(const Duration(seconds: 3));

      expect(page2GoogleCalls, 1);
      expect(detectOrder.contains(2), isTrue);
      expect(detectOrder.contains(3), isTrue);
    });

    testWidgets(
      'R2-5. rapid consecutive reorders: first save settings refresh does not overwrite second optimistic order, and second failure rolls back to first committed order',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        addTearDown(() {
          PlatformCapabilities.debugHostPlatformOverride = null;
        });
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(412, 1200);
        addTearDown(tester.view.reset);

        final customCfg = TranslateSourceConfig(
          id: 'custom:c1',
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'Custom C1',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.parse('https://c1.example/v1'),
        );
        final firstReorderGate = Completer<void>();
        final secondReorderGate = Completer<void>();
        final host = _RapidReorderHost(
          initialSettings: ImageTranslateSettings(
            customSources: [customCfg],
            sourceOrder: const ['system', 'google', 'custom:c1'],
          ),
          firstReorderGate: firstReorderGate,
          secondReorderGate: secondReorderGate,
        );
        addTearDown(host.dispose);

        await tester.pumpWidget(
          _wrapApp(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pumpAndSettle();

        final reorderable = tester.widget<SliverReorderableList>(
          find.byKey(const ValueKey<String>('img-tr-sources-reorderable')),
        );

        // Drag #1: ['system', 'google', 'custom:c1'] -> ['google', 'system', 'custom:c1']
        reorderable.onReorderItem!(0, 1);
        await tester.pump();
        // Drag #2 immediately before Drag #1 finishes: -> ['google', 'custom:c1', 'system']
        // Wait: swap index 0 -> 2 so default badge changes distinctly to 'custom:c1'!
        // Starting from ['google', 'system', 'custom:c1'], move index 2 ('custom:c1') to index 0 -> ['custom:c1', 'google', 'system'].
        final reorderableAfter1 = tester.widget<SliverReorderableList>(
          find.byKey(const ValueKey<String>('img-tr-sources-reorderable')),
        );
        reorderableAfter1.onReorderItem!(2, 0);
        await tester.pump();

        // Optimistically, 'custom:c1' is index 0 ('默认').
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('img-tr-source-custom:c1')),
            matching: find.text('默认'),
          ),
          findsOneWidget,
        );

        // Complete Drag #1 (commits ['google', 'system', 'custom:c1'] and fires settings listener -> _reloadAsyncData!).
        firstReorderGate.complete();
        await tester.pumpAndSettle();

        // Drag #1's settings refresh MUST NOT overwrite Drag #2's still-pending optimistic order ['custom:c1', 'google', 'system']!
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('img-tr-source-custom:c1')),
            matching: find.text('默认'),
          ),
          findsOneWidget,
        );

        // Now fail Drag #2 -> MUST roll back cleanly to Drag #1's committed ['google', 'system', 'custom:c1'] ('默认' on 'google')!
        secondReorderGate.completeError(StateError('second-reorder-failed'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('img-tr-source-google')),
            matching: find.text('默认'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('img-tr-source-custom:c1')),
            matching: find.text('默认'),
          ),
          findsNothing,
        );
      },
    );

    test('R2-6. SystemProvider delays handoff during async model check in translateBatch and aborts via shouldDispatch on disable', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_sys_model');
      addTearDown(() => tempDir.delete(recursive: true));

      final png2 = _samplePagePng();
      final img3 = img.Image(width: 244, height: 320);
      img.fill(img3, color: img.ColorRgba8(250, 250, 250, 255));
      final png3 = Uint8List.fromList(img.encodePng(img3));

      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final modelCheckEntered = Completer<void>();
      final releaseModelCheck = Completer<void>();
      final translateEntered = <int>[];
      final detectedSers = <int>[];

      final bridge = _DelayedModelCheckBridge(
        onModelCheck: () async {
          if (!modelCheckEntered.isCompleted) {
            modelCheckEntered.complete();
          }
          await releaseModelCheck.future;
        },
        onTranslate: (texts) {
          translateEntered.add(texts.length);
          return [for (final t in texts) '系统:$t'];
        },
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          sourceOrder: ['system', 'google'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (input) async {
            detectedSers.add(input.width == 240 ? 2 : 3);
            return const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ];
          },
        ),
        ocr: _FixedOcr('システム'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r2-sys-model-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:r2sysmod0$ser',
              loadBytes: () async => ser == 2 ? png2 : png3,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: bridge,
          secretStore: InMemorySecretStore(),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true);
      await modelCheckEntered.future.timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // While page 2 is still awaiting Android model check inside translateBatch,
      // page 3 MUST NOT have started detecting!
      expect(detectedSers, equals([2]));
      expect(translateEntered, isEmpty);

      // Disable during the model check window -> shouldDispatch cancels before any translate call!
      await controller.setEnabled(false);
      releaseModelCheck.complete();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(translateEntered, isEmpty);
      expect(detectedSers, equals([2]));
    });
  });

  group('R3 cross-await source ownership regression', () {
    test('R3-1. rerecognizeBubble without explicit sourceId never transfers confirmation to fallback unconfirmed paid source B when source A is deleted during OCR await', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_reocr');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final secrets = InMemorySecretStore();
      await secrets.write('custom:paid-a', 'sk-a');
      await secrets.write('custom:paid-b', 'sk-b');

      var paidBCalls = 0;
      final httpClient = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          if (options.uri.host == 'paid-b.example') {
            paidBCalls++;
          }
          final msg =
              ((options.data as Map<Object?, Object?>)['messages']
                          as List<Object?>)
                      .cast<Map<Object?, Object?>>()[1]['content']!
                  as String;
          final map = jsonDecode(msg) as Map<String, Object?>;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      for (final k in map.keys) k: '已译:$k',
                    }),
                  },
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final paidA = TranslateSourceConfig(
        id: 'custom:paid-a',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Paid A',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://paid-a.example/v1'),
        model: 'm-a',
        secretRef: 'custom:paid-a',
        priceCnyPer1kTokens: 0.01,
        confirmBeforeTranslate: true,
      );
      final paidB = TranslateSourceConfig(
        id: 'custom:paid-b',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Paid B',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://paid-b.example/v1'),
        model: 'm-b',
        secretRef: 'custom:paid-b',
        priceCnyPer1kTokens: 0.02,
        confirmBeforeTranslate: true,
      );

      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          customSources: [paidA, paidB],
          sourceOrder: const ['custom:paid-b', 'custom:paid-a', 'google'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      var ocrCount = 0;
      final secondOcrEntered = Completer<void>();
      final releaseSecondOcr = Completer<void>();
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _GatedOcr((_) async {
          ocrCount++;
          if (ocrCount == 1) {
            return '初回文本';
          }
          if (!secondOcrEntered.isCompleted) {
            secondOcrEntered.complete();
          }
          await releaseSecondOcr.future;
          return '重识新文本';
        }),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r3-reocr-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (_) => const [1],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:r3reocr001',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: secrets,
          httpClient: httpClient,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);

      // Confirm and translate with Paid A.
      await controller.setEnabled(
        true,
        sourceId: 'custom:paid-a',
        confirmed: true,
      );
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(1).value.phase != PageTranslatePhase.ready &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final layer = await repo.getLayer('eh:r3reocr001');
      expect(layer, isNotNull);
      final bubbleId = layer!.bubbles.first.id;

      // Start rerecognizeBubble without explicit sourceId (authorized for Paid A).
      final reocrFuture = controller.rerecognizeBubble(1, bubbleId);
      await secondOcrEntered.future.timeout(const Duration(seconds: 3));

      // While OCR is in flight, delete Paid A -> controller falls back to unconfirmed Paid B.
      settings.value = settings.value.copyWith(
        customSources: [paidB],
        sourceOrder: const ['custom:paid-b', 'google'],
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // Release OCR -> must NOT call Paid B and must NOT authorize Paid B!
      releaseSecondOcr.complete();
      await reocrFuture;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(paidBCalls, 0);
      // Verify Paid B is still NOT in _confirmedPaidSourceIds.
      await controller.setEnabled(true, sourceId: 'custom:paid-b');
      expect(paidBCalls, 0);
      expect(
        controller.snapshot.value.notice,
        isA<ConfirmPaidTranslate>().having(
          (n) => n.sourceId,
          'sourceId',
          'custom:paid-b',
        ),
      );
    });

    test('R3-2. retranslatePage(sourceId: B) deleted during saveGalleryPref await never dispatches unconfirmed paid fallback C', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_ret_pref');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      final savePrefEntered = Completer<void>();
      final releaseSavePref = Completer<void>();
      final repo = _GatedSavePrefRepository(
        onSavePref: () async {
          if (!savePrefEntered.isCompleted) {
            savePrefEntered.complete();
            await releaseSavePref.future;
          }
        },
      );
      final patchStore = PatchStore('${tempDir.path}/patches');
      final secrets = InMemorySecretStore();
      await secrets.write('custom:paid-b', 'sk-b');
      await secrets.write('custom:paid-c', 'sk-c');

      var paidCCalls = 0;
      final httpClient = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          if (options.uri.host == 'paid-c.example') {
            paidCCalls++;
          }
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '{"b0":"译"}'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final paidB = TranslateSourceConfig(
        id: 'custom:paid-b',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Paid B',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://paid-b.example/v1'),
        model: 'm-b',
        secretRef: 'custom:paid-b',
        confirmBeforeTranslate: false,
      );
      final paidC = TranslateSourceConfig(
        id: 'custom:paid-c',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Paid C',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://paid-c.example/v1'),
        model: 'm-c',
        secretRef: 'custom:paid-c',
        priceCnyPer1kTokens: 0.03,
        confirmBeforeTranslate: true,
      );

      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          customSources: [paidB, paidC],
          sourceOrder: const ['custom:paid-c', 'google', 'custom:paid-b'],
        ),
      );
      addTearDown(settings.dispose);
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      addTearDown(modelState.dispose);

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('テスト'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r3-ret-pref-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (_) => const [1],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:r3retpref1',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async {
          settings.value = fn(settings.value);
        },
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: secrets,
          httpClient: httpClient,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Call retranslatePage switching to Paid B while disabled (starts saveGalleryPref).
      final retransFuture = controller.retranslatePage(
        1,
        sourceId: 'custom:paid-b',
      );
      await savePrefEntered.future.timeout(const Duration(seconds: 3));

      // Delete Paid B during saveGalleryPref -> _onSettingsChanged falls back to unconfirmed Paid C.
      settings.value = settings.value.copyWith(
        customSources: [paidC],
        sourceOrder: const ['custom:paid-c', 'google'],
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // Resume saveGalleryPref -> must abort without dispatching Paid C!
      releaseSavePref.complete();
      await retransFuture;
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(paidCCalls, 0);
      expect(controller.snapshot.value.activeSourceId, 'custom:paid-c');
    });

    test('R3-3. setEnabled(true, sourceId: B) and switchSource(B) deleted during saveGalleryPref await never dispatch unconfirmed paid fallback C', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_en_sw_pref');
      addTearDown(() => tempDir.delete(recursive: true));

      final png = _samplePagePng();
      for (final mode in ['setEnabled', 'switchSource']) {
        var saveGateArmed = false;
        final savePrefEntered = Completer<void>();
        final releaseSavePref = Completer<void>();
        final repo = _GatedSavePrefRepository(
          onSavePref: () async {
            if (saveGateArmed && !savePrefEntered.isCompleted) {
              savePrefEntered.complete();
              await releaseSavePref.future;
            }
          },
        );
        final patchStore = PatchStore('${tempDir.path}/patches_$mode');
        final secrets = InMemorySecretStore();
        await secrets.write('custom:paid-b', 'sk-b');
        await secrets.write('custom:paid-c', 'sk-c');

        var paidCCalls = 0;
        final httpClient = dio.Dio()
          ..httpClientAdapter = _RecordingAdapter((options) async {
            if (options.uri.host == 'paid-c.example') {
              paidCCalls++;
            }
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': '{"b0":"译"}'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          });

        final paidB = TranslateSourceConfig(
          id: 'custom:paid-b',
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'Paid B',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.parse('https://paid-b.example/v1'),
          model: 'm-b',
          secretRef: 'custom:paid-b',
          confirmBeforeTranslate: false,
        );
        final paidC = TranslateSourceConfig(
          id: 'custom:paid-c',
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'Paid C',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.parse('https://paid-c.example/v1'),
          model: 'm-c',
          secretRef: 'custom:paid-c',
          priceCnyPer1kTokens: 0.03,
          confirmBeforeTranslate: true,
        );

        final settings = ValueNotifier(
          ImageTranslateSettings(
            longPressDiscovered: true,
            customSources: [paidB, paidC],
            sourceOrder: const ['custom:paid-c', 'google', 'custom:paid-b'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final scheduler = TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(
            onDetect: (_) async => const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ],
          ),
          ocr: _FixedOcr('テスト'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r3-$mode-gid',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 1,
              groupFn: (_) => const [1],
              resolveFn: (ser, {cancel}) async => TranslateImageRef(
                ser: ser,
                imageKey: 'eh:r3${mode}1',
                loadBytes: () async => png,
              ),
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async {
            settings.value = fn(settings.value);
          },
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: secrets,
            httpClient: httpClient,
            googleProvider: GoogleProvider(
              translateFn: (text, {required from, required to}) async => '免',
            ),
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );

        try {
          if (mode == 'switchSource') {
            await controller.setEnabled(true, sourceId: 'google');
            final d = DateTime.now().add(const Duration(seconds: 3));
            while (controller.page(1).value.phase != PageTranslatePhase.ready &&
                DateTime.now().isBefore(d)) {
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
          }
          saveGateArmed = true;
          final actionFuture = mode == 'setEnabled'
              ? controller.setEnabled(true, sourceId: 'custom:paid-b')
              : controller.switchSource('custom:paid-b');
          await savePrefEntered.future.timeout(const Duration(seconds: 3));

          // Delete Paid B during saveGalleryPref -> falls back to unconfirmed Paid C and disables.
          settings.value = settings.value.copyWith(
            customSources: [paidC],
            sourceOrder: const ['custom:paid-c', 'google'],
          );
          await Future<void>.delayed(const Duration(milliseconds: 30));

          releaseSavePref.complete();
          await actionFuture;
          await Future<void>.delayed(const Duration(milliseconds: 80));

          expect(paidCCalls, 0, reason: 'mode=$mode must never bill C');
          expect(controller.snapshot.value.enabled, isFalse);
          expect(controller.snapshot.value.activeSourceId, 'custom:paid-c');
          expect(
            controller.snapshot.value.notice,
            isA<ConfirmPaidTranslate>().having(
              (n) => n.sourceId,
              'sourceId',
              'custom:paid-c',
            ),
          );
        } finally {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        }
      }
    });
  });

  group('Part 4.5: cached spread switchSource / prefetch / mixed-cache order', () {
    test('cached spread [2, 3] switchSource skips redundant fallback renderLayer, does not jump left page, and dispatches ser 2 before ser 3 even when resolve(3) finishes first', () async {
      final tempDir = await Directory.systemTemp.createTemp('p45_switch_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png2 = _samplePagePng();
      final img3 = img.Image(width: 320, height: 320);
      img.fill(img3, color: img.ColorRgba8(250, 250, 250, 255));
      final png3 = Uint8List.fromList(img.encodePng(img3));
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final secrets = InMemorySecretStore()..write('custom:src-b', 'sk-b-test');

      final dispatchOrderB = <int>[];
      final ser2Dispatched = Completer<void>();
      final ser2HttpReached = Completer<void>();
      final ser3HttpReached = Completer<void>();
      final releaseB = Completer<void>();
      var ser3EnteredFallbackBeforeSer2Dispatch = false;
      var ser3RenderedFallbackBeforeSer2Dispatch = false;
      var delayResolveSer2 = false;
      final releaseResolveSer2 = Completer<void>();

      final sourceB = TranslateSourceConfig(
        id: 'custom:src-b',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'Source B',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.parse('https://src-b.example/v1'),
        model: 'm-b',
        secretRef: 'custom:src-b',
        confirmBeforeTranslate: false,
      );

      final httpClient = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          final body = options.data! as Map<String, Object?>;
          final messages = body['messages']! as List<Object?>;
          final userContent =
              (messages.last! as Map<Object?, Object?>)['content']! as String;
          final ser = userContent.contains('PAGE2') ? 2 : 3;
          dispatchOrderB.add(ser);
          if (ser == 2 && !ser2HttpReached.isCompleted) {
            ser2HttpReached.complete();
          }
          if (ser == 3 && !ser3HttpReached.isCompleted) {
            ser3HttpReached.complete();
          }
          await releaseB.future;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '{"b0":"B译:$ser"}'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final renderCalls = <(String, String)>[];
      final scheduler = _ObservingTranslateScheduler(
        onRender: (imageKey, resultKey) {
          renderCalls.add((imageKey, resultKey));
          if (delayResolveSer2 &&
              imageKey == 'eh:s3' &&
              !ser2Dispatched.isCompleted) {
            ser3RenderedFallbackBeforeSer2Dispatch = true;
          }
        },
        onRequestDispatchedHook: (imageKey) {
          if (delayResolveSer2 &&
              imageKey == 'eh:s2' &&
              !ser2Dispatched.isCompleted) {
            ser2Dispatched.complete();
          }
        },
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _DynamicOcr((crop) => crop.width <= 100 ? 'PAGE2' : 'PAGE3'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          customSources: [sourceB],
          sourceOrder: const ['google', 'custom:src-b'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'p45-switch-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async {
              if (delayResolveSer2 && ser == 2) {
                await releaseResolveSer2.future;
              }
              return TranslateImageRef(
                ser: ser,
                imageKey: 'eh:s$ser',
                loadBytes: () async => ser == 2 ? png2 : png3,
              );
            },
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: secrets,
          httpClient: httpClient,
          googleProvider: GoogleProvider(
            translateFn: (text, {required from, required to}) async =>
                'A译:$text',
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      // 1. Translate spread [2, 3] with source A ('google') until both ready.
      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true, sourceId: 'google');
      final deadlineA = DateTime.now().add(const Duration(seconds: 5));
      while ((controller.page(2).value.phase != PageTranslatePhase.ready ||
              controller.page(3).value.phase != PageTranslatePhase.ready) &&
          DateTime.now().isBefore(deadlineA)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.page(2).value.phase, PageTranslatePhase.ready);
      expect(controller.page(3).value.phase, PageTranslatePhase.ready);
      expect(controller.page(2).value.bubbles, isNotEmpty);
      expect(controller.page(3).value.bubbles, isNotEmpty);

      // Track if ser 2 or ser 3 ever flash empty bubbles during switchSource.
      var ser2FlashedEmpty = false;
      var ser3FlashedEmpty = false;
      void watchSer2() {
        if (controller.page(2).value.bubbles.isEmpty) {
          ser2FlashedEmpty = true;
        }
      }

      void watchSer3() {
        final st = controller.page(3).value;
        if (st.bubbles.isEmpty) {
          ser3FlashedEmpty = true;
        }
        if (!ser2Dispatched.isCompleted &&
            (st.showingFallbackSource ||
                st.phase == PageTranslatePhase.translating)) {
          ser3EnteredFallbackBeforeSer2Dispatch = true;
        }
      }

      controller.page(2).addListener(watchSer2);
      controller.page(3).addListener(watchSer3);
      addTearDown(() {
        controller.page(2).removeListener(watchSer2);
        controller.page(3).removeListener(watchSer3);
      });

      renderCalls.clear();
      delayResolveSer2 = true;

      // 2. Switch to Source B while resolve(3) returns immediately and
      // resolve(2) is intentionally delayed.
      await controller.switchSource('custom:src-b');
      await Future<void>.delayed(const Duration(milliseconds: 60));

      // While ser 2 hasn't resolved/dispatched yet, ser 3 must NOT jump ahead.
      expect(dispatchOrderB, isEmpty);
      expect(ser3EnteredFallbackBeforeSer2Dispatch, isFalse);
      expect(ser3RenderedFallbackBeforeSer2Dispatch, isFalse);

      // Release resolve(2) -> ser 2 dispatches first, then ser 3 dispatches in parallel.
      releaseResolveSer2.complete();
      await ser2Dispatched.future.timeout(const Duration(seconds: 3));
      await ser2HttpReached.future.timeout(const Duration(seconds: 3));
      await ser3HttpReached.future.timeout(const Duration(seconds: 3));

      expect(dispatchOrderB, equals([2, 3]));
      expect(ser3EnteredFallbackBeforeSer2Dispatch, isFalse);
      expect(ser3RenderedFallbackBeforeSer2Dispatch, isFalse);
      expect(ser2FlashedEmpty, isFalse);
      expect(ser3FlashedEmpty, isFalse);
      // Redundant fallback renderLayer for already-rendered google result was skipped!
      expect(renderCalls.where((c) => c.$2.startsWith('google:')), isEmpty);

      releaseB.complete();
      final deadlineB = DateTime.now().add(const Duration(seconds: 5));
      while ((controller.page(2).value.phase != PageTranslatePhase.ready ||
              controller.page(3).value.phase != PageTranslatePhase.ready) &&
          DateTime.now().isBefore(deadlineB)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.page(2).value.resultKey, startsWith('custom:src-b:'));
      expect(controller.page(3).value.resultKey, startsWith('custom:src-b:'));
    });

    test('_schedulePrefetch dispatches ser 4 before ser 5 for cached next spread [4, 5] even when resolve(5) is faster', () async {
      final tempDir = await Directory.systemTemp.createTemp('p45_prefetch_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      // Seed existing OCR/detection layers for pages 4 and 5 (translated by another source).
      for (final ser in [4, 5]) {
        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:pf$ser',
            gid: 'p45-pf-gid',
            ser: ser,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: 'PF$ser',
                ocrRevision: 1,
              ),
            ],
            results: {
              'system:v1:-:zh-Hans': TranslationSourceResult(
                resultKey: 'system:v1:-:zh-Hans',
                sourceId: 'system',
                versions: [
                  TranslationVersion(
                    texts: const {'b0': '旧译'},
                    createdAt: DateTime.now().toUtc(),
                    ocrRevisions: const {'b0': 1},
                  ),
                ],
                current: 0,
              ),
            },
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      }

      final prefetchOrder = <int>[];
      final ser4Prefetched = Completer<void>();
      final ser5Prefetched = Completer<void>();
      final releaseResolveSer4 = Completer<void>();
      final ser5Resolved = Completer<void>();

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          sourceOrder: ['google', 'system'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('CUR'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'p45-pf-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 5,
            groupFn: (ser) {
              if (ser == 1) {
                return const [1];
              }
              if (ser <= 3) {
                return const [2, 3];
              }
              return const [4, 5];
            },
            resolveFn: (ser, {cancel}) async {
              if (ser == 4) {
                await releaseResolveSer4.future;
              } else if (ser == 5 && !ser5Resolved.isCompleted) {
                ser5Resolved.complete();
              }
              return TranslateImageRef(
                ser: ser,
                imageKey: 'eh:pf$ser',
                loadBytes: () async => png,
              );
            },
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          googleProvider: GoogleProvider(
            translateFn: (text, {required from, required to}) async {
              if (text.contains('PF4')) {
                prefetchOrder.add(4);
                if (!ser4Prefetched.isCompleted) {
                  ser4Prefetched.complete();
                }
              } else if (text.contains('PF5')) {
                prefetchOrder.add(5);
                if (!ser5Prefetched.isCompleted) {
                  ser5Prefetched.complete();
                }
              }
              return 'G:$text';
            },
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true, sourceId: 'google');

      // Wait until ser 5 has resolved while ser 4 is still blocked resolving.
      await ser5Resolved.future.timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(
        prefetchOrder,
        isEmpty,
        reason: 'ser 5 prefetch must wait for ser 4 dispatch handoff',
      );

      releaseResolveSer4.complete();
      await ser4Prefetched.future.timeout(const Duration(seconds: 3));
      await ser5Prefetched.future.timeout(const Duration(seconds: 3));
      expect(prefetchOrder, equals([4, 5]));
    });

    test('mixed-cache spread (ser 2 cached, ser 3 uncached) keeps ser 2 priority strictly higher than ser 3 and dispatches ser 2 first', () async {
      final tempDir = await Directory.systemTemp.createTemp('p45_mixed_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      // Only ser 2 has a prior cached layer from another source ('system');
      // ser 3 has no cache at all.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:mx2',
          gid: 'p45-mixed-gid',
          ser: 2,
          imageWidth: 240,
          imageHeight: 320,
          detectorId: 'recording-det',
          ocrId: 'fixed-ocr',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          sourceLang: 'ja',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              bubbleBox: Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
              textBox: Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
              orientation: TextOrientation.vertical,
              sourceText: 'MX2',
              ocrRevision: 1,
            ),
          ],
          results: {
            'system:v1:-:zh-Hans': TranslationSourceResult(
              resultKey: 'system:v1:-:zh-Hans',
              sourceId: 'system',
              versions: [
                TranslationVersion(
                  texts: const {'b0': '系统旧译'},
                  createdAt: DateTime.now().toUtc(),
                  ocrRevisions: const {'b0': 1},
                ),
              ],
              current: 0,
            ),
          },
          updatedAt: DateTime.now().toUtc(),
        ),
      );

      final translatePriorities = <String, int>{};
      final dispatchOrder = <String>[];
      final scheduler = _ObservingTranslateScheduler(
        onTranslate: (imageKey, priority) {
          translatePriorities[imageKey] = priority;
        },
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('MX3'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          sourceOrder: ['google', 'system'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'p45-mixed-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:mx$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          googleProvider: GoogleProvider(
            translateFn: (text, {required from, required to}) async {
              dispatchOrder.add(text);
              return 'G:$text';
            },
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true, sourceId: 'google');

      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while ((controller.page(2).value.phase != PageTranslatePhase.ready ||
              controller.page(3).value.phase != PageTranslatePhase.ready) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect(dispatchOrder, equals(['MX2', 'MX3']));
      expect(translatePriorities['eh:mx2'], isNotNull);
      expect(translatePriorities['eh:mx3'], isNotNull);
      expect(
        translatePriorities['eh:mx2']!,
        lessThan(translatePriorities['eh:mx3']!),
        reason: 'primary cached page priority must strictly outrank secondary uncached page',
      );
    });

    test('R1-#3 jump:true and onForeground(false) cancel waiting secondary prefetch before OCR or network dispatch', () async {
      for (final trigger in ['jump', 'background']) {
        final tempDir = await Directory.systemTemp.createTemp('r1_pf_cancel_');
        addTearDown(() => tempDir.delete(recursive: true));
        final png = _samplePagePng();
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');

        final ser4ResolveBlocked = Completer<void>();
        final releaseSer4Resolve = Completer<void>();
        final ser5Resolved = Completer<void>();
        final ser5OcrOrNetworkCalled = <String>[];
        var detectCountOnSer5 = 0;

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            sourceOrder: ['google', 'system'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final img5 = img.Image(width: 340, height: 320);
        img.fill(img5, color: img.ColorRgba8(250, 250, 250, 255));
        final png5 = Uint8List.fromList(img.encodePng(img5));

        final scheduler = TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(
            onDetect: (input) async {
              if (input.width == 340) {
                detectCountOnSer5++;
              }
              return const [
                DetectedBox(
                  Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                  DetectedClass.bubble,
                  0.92,
                ),
                DetectedBox(
                  Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                  DetectedClass.textBubble,
                  0.95,
                ),
              ];
            },
          ),
          ocr: _DynamicOcr((crop) {
            if (crop.width > 110) {
              ser5OcrOrNetworkCalled.add('ocr:5');
              return 'PF5';
            }
            return 'OTHER';
          }),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r1-pf-$trigger',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 9,
              groupFn: (ser) {
                if (ser == 1) {
                  return const [1];
                }
                if (ser <= 3) {
                  return const [2, 3];
                }
                if (ser <= 5) {
                  return const [4, 5];
                }
                if (ser <= 7) {
                  return const [6, 7];
                }
                return const [8, 9];
              },
              resolveFn: (ser, {cancel}) async {
                if (ser == 4) {
                  if (!ser4ResolveBlocked.isCompleted) {
                    ser4ResolveBlocked.complete();
                  }
                  await releaseSer4Resolve.future;
                } else if (ser == 5 && !ser5Resolved.isCompleted) {
                  ser5Resolved.complete();
                }
                return TranslateImageRef(
                  ser: ser,
                  imageKey: 'eh:pfc$ser',
                  loadBytes: () async => ser == 5 ? png5 : png,
                );
              },
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            googleProvider: GoogleProvider(
              translateFn: (text, {required from, required to}) async {
                if (text.contains('PF5')) {
                  ser5OcrOrNetworkCalled.add('net:5');
                }
                return 'G:$text';
              },
            ),
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        // Visible spread [2, 3] triggers prefetch for [4, 5]; ser 5 resolves
        // immediately and parks on waitForPreviousDispatch(ser 4).
        controller.onVisibleGroupChanged(const [2, 3], jump: false);
        await controller.setEnabled(true, sourceId: 'google');
        await ser4ResolveBlocked.future.timeout(const Duration(seconds: 3));
        await ser5Resolved.future.timeout(const Duration(seconds: 3));
        await Future<void>.delayed(const Duration(milliseconds: 40));

        if (trigger == 'jump') {
          controller.onVisibleGroupChanged(const [8, 9], jump: true);
        } else {
          controller.onForeground(false);
        }

        // Release ser 4 so its handoff completes; ser 5 must already be
        // cancelled and perform 0 detection, 0 OCR, and 0 network calls.
        releaseSer4Resolve.complete();
        await Future<void>.delayed(const Duration(milliseconds: 120));

        expect(
          detectCountOnSer5,
          0,
          reason:
              'trigger=$trigger must cancel waiting prefetch ser 5 before detect',
        );
        expect(
          ser5OcrOrNetworkCalled,
          isEmpty,
          reason:
              'trigger=$trigger must cancel waiting prefetch ser 5 before OCR/network',
        );
      }
    });

    test('R2-#1 dispatched prefetch is reused across onForeground(false)->onForeground(true) without duplicate HTTP, and skips renderLayer when finishing in background', () async {
      for (final returnToForeground in [true, false]) {
        final tempDir = await Directory.systemTemp.createTemp('r2_fg_reuse_');
        addTearDown(() => tempDir.delete(recursive: true));
        final png = _samplePagePng();
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');

        final pf1RenderDone = Completer<void>();
        final pf2Started = Completer<void>();
        final releasePf2 = Completer<void>();
        final pf2TranslateDone = Completer<void>();
        final pf2RenderDone = Completer<void>();
        var pf2TranslateCalls = 0;
        var pf2RenderCalls = 0;

        final scheduler = _ObservingTranslateScheduler(
          onRender: (imageKey, _) {
            if (imageKey == 'eh:fg2') {
              pf2RenderCalls++;
            }
          },
          onRenderComplete: (imageKey, _) {
            if (imageKey == 'eh:fg1' && !pf1RenderDone.isCompleted) {
              pf1RenderDone.complete();
            }
            if (imageKey == 'eh:fg2' && !pf2RenderDone.isCompleted) {
              pf2RenderDone.complete();
            }
          },
          onTranslateDone: (imageKey) {
            if (imageKey == 'eh:fg2' && !pf2TranslateDone.isCompleted) {
              pf2TranslateDone.complete();
            }
          },
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(
            onDetect: (_) async => const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ],
          ),
          ocr: _DynamicOcr((crop) => crop.width > 110 ? 'PF2' : 'CUR1'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final img2 = img.Image(width: 340, height: 320);
        img.fill(img2, color: img.ColorRgba8(250, 250, 250, 255));
        final png2 = Uint8List.fromList(img.encodePng(img2));

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            sourceOrder: ['google', 'system'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r2-fg-$returnToForeground',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 2,
              groupFn: (ser) => [ser],
              resolveFn: (ser, {cancel}) async => TranslateImageRef(
                ser: ser,
                imageKey: 'eh:fg$ser',
                loadBytes: () async => ser == 2 ? png2 : png,
              ),
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            googleProvider: GoogleProvider(
              translateFn: (text, {required from, required to}) async {
                if (text.contains('PF2')) {
                  pf2TranslateCalls++;
                  if (!pf2Started.isCompleted) {
                    pf2Started.complete();
                  }
                  await releasePf2.future;
                }
                return 'G:$text';
              },
            ),
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        await controller.setEnabled(true, sourceId: 'google');
        await pf1RenderDone.future.timeout(const Duration(seconds: 3));
        await pf2Started.future.timeout(const Duration(seconds: 3));

        controller.onForeground(false);
        if (returnToForeground) {
          controller.onForeground(true);
        }

        releasePf2.complete();
        await pf2TranslateDone.future.timeout(const Duration(seconds: 3));
        if (returnToForeground) {
          await pf2RenderDone.future.timeout(const Duration(seconds: 3));
          expect(pf2TranslateCalls, 1);
          expect(pf2RenderCalls, 1);
        } else {
          // Pump microtask queue deterministically without fixed sleeps.
          await Future<void>.delayed(Duration.zero);
          await Future<void>.delayed(Duration.zero);
          expect(pf2TranslateCalls, 1);
          expect(
            pf2RenderCalls,
            0,
            reason:
                'Background prefetch must persist cache but skip renderLayer',
          );
        }
        final cached = await repo.getLayer('eh:fg2');
        expect(cached?.results.containsKey('google:v1:-:zh-Hans'), isTrue);
      }
    });

    test('R2-#2 cached fast-path cancellation across resolve, getLayer, renderLayer, and predecode gates blocks render/publish/PageRevealed while preserving spread handoff', () async {
      for (final window in [
        'resolve',
        'getLayer',
        'renderLayer',
        'predecode',
      ]) {
        final tempDir = await Directory.systemTemp.createTemp('r2_fp_$window');
        addTearDown(() => tempDir.delete(recursive: true));
        final png = _samplePagePng();
        final getLayerEntered = Completer<void>();
        final releaseGetLayer = Completer<void>();
        final repo = _GatedGetLayerRepository(
          onGetLayer: (imageKey) async {
            if (window == 'getLayer' && imageKey == 'eh:fp2') {
              if (!getLayerEntered.isCompleted) {
                getLayerEntered.complete();
              }
              await releaseGetLayer.future;
            }
          },
        );
        final predecodeEntered = Completer<void>();
        final releasePredecode = Completer<void>();
        final patchStore = _GatedPatchStore(
          '${tempDir.path}/patches',
          onReadPatch: () async {
            if (window == 'predecode') {
              if (!predecodeEntered.isCompleted) {
                predecodeEntered.complete();
              }
              await releasePredecode.future;
            }
          },
        );

        // Seed cached target result for ser 2 (and for predecode window, also
        // seed an actual patch file so _predecodePatches reads bytes).
        String? patchFile;
        if (window == 'predecode') {
          patchFile = await patchStore.savePatch(
            gid: 'r2-fp-$window',
            imageKey: 'eh:fp2',
            bubbleId: 'b0',
            pngBytes: png,
          );
        }
        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:fp2',
            gid: 'r2-fp-$window',
            ser: 2,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: 'FP2',
                ocrRevision: 1,
                patchFile: patchFile,
                patchRect: patchFile == null
                    ? null
                    : const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
              ),
            ],
            results: {
              'google:v1:-:zh-Hans': TranslationSourceResult(
                resultKey: 'google:v1:-:zh-Hans',
                sourceId: 'google',
                versions: [
                  TranslationVersion(
                    texts: const {'b0': '已缓存译文'},
                    createdAt: DateTime.now().toUtc(),
                    ocrRevisions: const {'b0': 1},
                  ),
                ],
                current: 0,
              ),
            },
            updatedAt: DateTime.now().toUtc(),
          ),
        );

        final resolveEntered = Completer<void>();
        final releaseResolve = Completer<void>();
        final renderEntered = Completer<void>();
        final releaseRender = Completer<void>();
        final renderDone = Completer<void>();
        final ser3Dispatched = Completer<void>();
        var ser2RenderCalls = 0;

        final scheduler = _ObservingTranslateScheduler(
          onRender: (imageKey, _) {
            if (imageKey == 'eh:fp2') {
              ser2RenderCalls++;
            }
          },
          onRenderGate: (imageKey, _) async {
            if (window == 'renderLayer' && imageKey == 'eh:fp2') {
              if (!renderEntered.isCompleted) {
                renderEntered.complete();
              }
              await releaseRender.future;
            }
          },
          onRenderComplete: (imageKey, _) {
            if (imageKey == 'eh:fp2' && !renderDone.isCompleted) {
              renderDone.complete();
            }
          },
          onOutboundDispatchedHook: (imageKey) {
            if (imageKey == 'eh:fp3' && !ser3Dispatched.isCompleted) {
              ser3Dispatched.complete();
            }
          },
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(
            onDetect: (_) async => const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ],
          ),
          ocr: _FixedOcr('FP3'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            sourceOrder: ['google', 'system'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final isVisibleWindow = window == 'predecode';
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r2-fp-$window',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 5,
              groupFn: (ser) {
                if (isVisibleWindow) {
                  return ser == 1 ? const [1] : const [2, 3];
                }
                return ser == 1 ? const [1] : (ser <= 3 ? const [2, 3] : [ser]);
              },
              resolveFn: (ser, {cancel}) async {
                if (window == 'resolve' && ser == 2) {
                  if (!resolveEntered.isCompleted) {
                    resolveEntered.complete();
                  }
                  await releaseResolve.future;
                }
                return TranslateImageRef(
                  ser: ser,
                  imageKey: 'eh:fp$ser',
                  loadBytes: () async => png,
                );
              },
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            googleProvider: GoogleProvider(
              translateFn: (text, {required from, required to}) async =>
                  'G:$text',
            ),
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        final revealed = <int>[];
        final sub = controller.events.listen((e) {
          if (e is PageRevealed) {
            revealed.add(e.ser);
          }
        });
        addTearDown(sub.cancel);

        if (isVisibleWindow) {
          controller.onVisibleGroupChanged(const [2, 3], jump: false);
        }
        await controller.setEnabled(true, sourceId: 'google');

        if (window == 'resolve') {
          await resolveEntered.future.timeout(const Duration(seconds: 3));
          controller.onVisibleGroupChanged(const [5], jump: true);
          releaseResolve.complete();
          await controller
              .waitForPageFlightsForTest(2)
              .timeout(const Duration(seconds: 3));
          expect(ser2RenderCalls, 0);
        } else if (window == 'getLayer') {
          await getLayerEntered.future.timeout(const Duration(seconds: 3));
          controller.onForeground(false);
          releaseGetLayer.complete();
          await controller
              .waitForPageFlightsForTest(2)
              .timeout(const Duration(seconds: 3));
          expect(ser2RenderCalls, 0);
        } else if (window == 'renderLayer') {
          await renderEntered.future.timeout(const Duration(seconds: 3));
          // Fast path called completeHandoff() before renderLayer, so secondary
          // spread prefetch page 3 (eh:fp3) was unblocked to dispatch outbound!
          await ser3Dispatched.future.timeout(const Duration(seconds: 3));
          controller.onForeground(false);
          releaseRender.complete();
          await renderDone.future.timeout(const Duration(seconds: 3));
          await controller
              .waitForPageFlightsForTest(2)
              .timeout(const Duration(seconds: 3));
          expect(ser2RenderCalls, 1);
        } else {
          // predecode window on visible spread [2, 3]: ser 2 handoff released ser 3;
          // disable while ser 2 is predecoding -> deterministic barrier waits for
          // actual decode + controller continuation to exit before asserting.
          await predecodeEntered.future.timeout(const Duration(seconds: 3));
          await ser3Dispatched.future.timeout(const Duration(seconds: 3));
          await controller.setEnabled(false);
          releasePredecode.complete();
          await controller
              .waitForPageFlightsForTest(2)
              .timeout(const Duration(seconds: 3));
        }

        expect(
          controller.page(2).value.phase,
          PageTranslatePhase.idle,
          reason: 'window=$window must not publish ready state after cancel',
        );
        expect(
          revealed.contains(2),
          isFalse,
          reason: 'window=$window must not emit PageRevealed(2) after cancel',
        );
      }
    });

    test('R2-#3 setEnabled(false), switchSource(A->B), and bili 9B->35B keep dispatched prefetch caching in its own resultKey, block waiting prefetch, and A->B->A cancels stale A1', () async {
      final tempDir = await Directory.systemTemp.createTemp('r2_dispatched_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      for (final ser in [1, 2, 3]) {
        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:d$ser',
            gid: 'r2-disp-gid',
            ser: ser,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: 'PAGE$ser',
                ocrRevision: 1,
              ),
            ],
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      }

      final bili9bSer2Started = Completer<void>();
      final releaseBili9bSer2 = Completer<void>();
      final ser3ResolveEntered = Completer<void>();
      final releaseSer3Resolve = Completer<void>();
      final bili35bSer2Done = Completer<void>();
      var bili9bSer3Calls = 0;

      final biliAdapter = _RecordingAdapter((options) async {
        final body = options.data! as Map<String, Object?>;
        final model = body['model']! as String;
        final msg =
            ((body['messages']! as List<Object?>).single!
                    as Map<Object?, Object?>)['content']!
                as String;
        if (model == BiliIndexProvider.defaultModel && msg.contains('PAGE2')) {
          if (!bili9bSer2Started.isCompleted) {
            bili9bSer2Started.complete();
          }
          await releaseBili9bSer2.future;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '9B预取译文'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        if (model == BiliIndexProvider.defaultModel && msg.contains('PAGE3')) {
          bili9bSer3Calls++;
        }
        if (model == BiliIndexProvider.largeModel && msg.contains('PAGE2')) {
          if (!bili35bSer2Done.isCompleted) {
            bili35bSer2Done.complete();
          }
        }
        return dio.ResponseBody.fromString(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '$model:$msg'},
              },
            ],
          }),
          200,
          headers: {
            dio.Headers.contentTypeHeader: ['application/json'],
          },
        );
      });
      final biliHttp = dio.Dio()..httpClientAdapter = biliAdapter;

      final a1Ser1Started = Completer<void>();
      final releaseA1Ser1 = Completer<void>();
      final googleSer2PrefetchStarted = Completer<void>();
      final releaseGoogleSer2Prefetch = Completer<void>();
      var googleCallCountOnSer1 = 0;
      var holdSer3Resolve = true;

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          sourceOrder: ['bili', 'google', 'system'],
          biliModel: BiliIndexProvider.defaultModel,
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(onDetect: (_) async => const []),
        ocr: _FixedOcr('X'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r2-disp-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async {
              if (holdSer3Resolve && ser == 3) {
                if (!ser3ResolveEntered.isCompleted) {
                  ser3ResolveEntered.complete();
                }
                await releaseSer3Resolve.future;
              }
              return TranslateImageRef(
                ser: ser,
                imageKey: 'eh:d$ser',
                loadBytes: () async => png,
              );
            },
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: biliHttp,
          googleProvider: GoogleProvider(
            translateFn: (text, {required from, required to}) async {
              if (text.contains('PAGE1')) {
                final n = ++googleCallCountOnSer1;
                if (n == 1) {
                  if (!a1Ser1Started.isCompleted) {
                    a1Ser1Started.complete();
                  }
                  await releaseA1Ser1.future;
                  return 'STALE_A1';
                }
                return 'FRESH_A2';
              }
              if (text.contains('PAGE2')) {
                if (!googleSer2PrefetchStarted.isCompleted) {
                  googleSer2PrefetchStarted.complete();
                }
                await releaseGoogleSer2Prefetch.future;
                return 'G_PF2_CACHED';
              }
              return 'G:$text';
            },
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      // 1. Bili 9B -> 35B: ser 2 already dispatched, ser 3 waiting in resolve.
      await controller.setEnabled(true, sourceId: 'bili');
      await bili9bSer2Started.future.timeout(const Duration(seconds: 3));
      await ser3ResolveEntered.future.timeout(const Duration(seconds: 3));

      settings.value = settings.value.copyWith(
        biliModel: BiliIndexProvider.largeModel,
      );
      holdSer3Resolve = false;
      releaseSer3Resolve.complete();
      releaseBili9bSer2.complete();
      await bili35bSer2Done.future.timeout(const Duration(seconds: 3));

      final key9b = BiliIndexProvider(model: BiliIndexProvider.defaultModel)
          .resultKeyFor('zh-Hans');
      final key35b = BiliIndexProvider(model: BiliIndexProvider.largeModel)
          .resultKeyFor('zh-Hans');
      final deadline9b = DateTime.now().add(const Duration(seconds: 3));
      while (DateTime.now().isBefore(deadline9b)) {
        final l2 = await repo.getLayer('eh:d2');
        if (l2 != null &&
            l2.results.containsKey(key9b) &&
            l2.results.containsKey(key35b)) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      final layer2AfterModelSwitch = await repo.getLayer('eh:d2');
      expect(
        layer2AfterModelSwitch?.results[key9b]?.currentVersion.texts['b0'],
        '9B预取译文',
      );
      expect(layer2AfterModelSwitch?.results.containsKey(key35b), isTrue);
      expect(
        bili9bSer3Calls,
        0,
        reason: 'Waiting 9B ser 3 prefetch must be blocked on 9B->35B switch',
      );

      // 2. A -> B -> A on ser 1 + dispatched google ser 2 prefetch survives
      //    setEnabled(false) and caches into google slot without polluting UI.
      await controller.switchSource('google');
      await a1Ser1Started.future.timeout(const Duration(seconds: 3));
      await controller.switchSource('bili');
      await controller.switchSource('google');

      final deadlineA2 = DateTime.now().add(const Duration(seconds: 3));
      while (controller.page(1).value.resultKey != 'google:v1:-:zh-Hans' &&
          DateTime.now().isBefore(deadlineA2)) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      releaseA1Ser1.complete();
      await googleSer2PrefetchStarted.future.timeout(
        const Duration(seconds: 3),
      );

      // Disable translation while google ser 2 prefetch is already dispatched.
      await controller.setEnabled(false);
      releaseGoogleSer2Prefetch.complete();

      final deadlinePf2 = DateTime.now().add(const Duration(seconds: 3));
      while (DateTime.now().isBefore(deadlinePf2)) {
        final l2 = await repo.getLayer('eh:d2');
        if (l2 != null && l2.results.containsKey('google:v1:-:zh-Hans')) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }

      final layer1 = await repo.getLayer('eh:d1');
      expect(
        layer1?.results['google:v1:-:zh-Hans']?.currentVersion.texts['b0'],
        'FRESH_A2',
        reason: 'Stale A1 must be cancelled and never overwrite A2',
      );
      final layer2AfterDisable = await repo.getLayer('eh:d2');
      expect(
        layer2AfterDisable
            ?.results['google:v1:-:zh-Hans']
            ?.currentVersion
            .texts['b0'],
        'G_PF2_CACHED',
        reason: 'Already-dispatched prefetch must finish writing into cache after setEnabled(false)',
      );
      expect(controller.snapshot.value.enabled, isFalse);
    });

    test('R3-#2 expanding single-page cached refresh [2] to spread [2, 3] reuses primary flight and preserves priority floor (secondary >= primary + 1)', () async {
      final tempDir = await Directory.systemTemp.createTemp('r3_reuse_prio_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      // Seed only ser 2 with a prior source cache so ser 2 runs at
      // revisitRefreshPriority (5), while ser 3 has no cache.
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:r3p2',
          gid: 'r3-reuse-prio-gid',
          ser: 2,
          imageWidth: 240,
          imageHeight: 320,
          detectorId: 'recording-det',
          ocrId: 'fixed-ocr',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          sourceLang: 'ja',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              bubbleBox: Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
              textBox: Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
              orientation: TextOrientation.vertical,
              sourceText: 'R3P2',
              ocrRevision: 1,
            ),
          ],
          results: {
            'system:v1:-:zh-Hans': TranslationSourceResult(
              resultKey: 'system:v1:-:zh-Hans',
              sourceId: 'system',
              versions: [
                TranslationVersion(
                  texts: const {'b0': '旧系统译'},
                  createdAt: DateTime.now().toUtc(),
                  ocrRevisions: const {'b0': 1},
                ),
              ],
              current: 0,
            ),
          },
          updatedAt: DateTime.now().toUtc(),
        ),
      );

      final ser2Dispatched = Completer<void>();
      final releaseSer2 = Completer<void>();
      var ser2Calls = 0;
      final translatePriorities = <String, int>{};

      final scheduler = _ObservingTranslateScheduler(
        onTranslate: (imageKey, priority) {
          translatePriorities[imageKey] = priority;
        },
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('R3P3'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          sourceOrder: ['google', 'system'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r3-reuse-prio-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:r3p$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          googleProvider: GoogleProvider(
            translateFn: (text, {required from, required to}) async {
              if (text.contains('R3P2')) {
                ser2Calls++;
                if (!ser2Dispatched.isCompleted) {
                  ser2Dispatched.complete();
                }
                await releaseSer2.future;
              }
              return 'G:$text';
            },
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      // 1. Start in single-page view [2] -> ser 2 launches with revisitRefreshPriority (5).
      controller.onVisibleGroupChanged(const [2], jump: false);
      await controller.setEnabled(true, sourceId: 'google');
      await ser2Dispatched.future.timeout(const Duration(seconds: 3));
      expect(
        translatePriorities['eh:r3p2'],
        TranslateScheduler.priorityRevisitRefresh,
      );

      // 2. Expand to double-page spread [2, 3] while ser 2 is still in flight ->
      //    ser 2 flight is reused, and ser 3 inherits floor >= 5 + 1 = 6 (not 1).
      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      releaseSer2.complete();

      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while ((controller.page(2).value.phase != PageTranslatePhase.ready ||
              controller.page(3).value.phase != PageTranslatePhase.ready) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect(controller.page(2).value.phase, PageTranslatePhase.ready);
      expect(controller.page(3).value.phase, PageTranslatePhase.ready);
      expect(
        ser2Calls,
        1,
        reason: 'Primary ser 2 flight must be reused without duplicate request',
      );
      expect(
        translatePriorities['eh:r3p2'],
        TranslateScheduler.priorityRevisitRefresh,
      );
      expect(
        translatePriorities['eh:r3p3'],
        greaterThanOrEqualTo(TranslateScheduler.priorityRevisitRefresh + 1),
        reason: 'Uncached secondary ser 3 must respect reused primary priority floor (6, not 1)',
      );
    });

    test('R4-#1 zero-outbound error (unsupported system pair) and whitespace-only OCR never mark outbound dispatched while still releasing spread handoff', () async {
      for (final mode in ['unsupportedSystem', 'whitespaceBili']) {
        final tempDir = await Directory.systemTemp.createTemp('r4_zero_$mode');
        addTearDown(() => tempDir.delete(recursive: true));
        final png = _samplePagePng();
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');

        for (final ser in [2, 3]) {
          await repo.saveLayer(
            TranslationLayer(
              imageKey: 'eh:z$ser',
              gid: 'r4-zero-$mode',
              ser: ser,
              imageWidth: 240,
              imageHeight: 320,
              detectorId: 'recording-det',
              ocrId: 'fixed-ocr',
              pipelineVersion: TranslationLayer.currentPipelineVersion,
              freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
              sourceLang: 'ja',
              bubbles: [
                TranslationBubble(
                  id: 'b0',
                  order: 0,
                  kind: BubbleKind.dialogue,
                  bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                  textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                  orientation: TextOrientation.vertical,
                  sourceText: mode == 'whitespaceBili' && ser == 2
                      ? '   '
                      : 'TXT$ser',
                  ocrRevision: 1,
                ),
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
        }

        final outboundKeys = <String>[];
        final ser3Entered = Completer<void>();
        var biliHttpCallsOnSer2 = 0;

        final biliHttp = dio.Dio()
          ..httpClientAdapter = _RecordingAdapter((options) async {
            final body = options.data! as Map<String, Object?>;
            final content =
                ((body['messages']! as List<Object?>).single!
                        as Map<Object?, Object?>)['content']!
                    as String;
            if (content.contains('TXT3')) {
              if (!ser3Entered.isCompleted) {
                ser3Entered.complete();
              }
            } else {
              biliHttpCallsOnSer2++;
            }
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': '译:$content'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          });

        final scheduler = _ObservingTranslateScheduler(
          onTranslate: (imageKey, _) {
            if (imageKey == 'eh:z3' && !ser3Entered.isCompleted) {
              ser3Entered.complete();
            }
          },
          onOutboundDispatchedHook: outboundKeys.add,
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr('X'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            sourceOrder: ['system', 'bili', 'google'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r4-zero-$mode',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 3,
              groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
              resolveFn: (ser, {cancel}) async => TranslateImageRef(
                ser: ser,
                imageKey: 'eh:z$ser',
                loadBytes: () async => png,
              ),
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            httpClient: biliHttp,
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        controller.onVisibleGroupChanged(const [2, 3], jump: false);
        await controller.setEnabled(
          true,
          sourceId: mode == 'unsupportedSystem' ? 'system' : 'bili',
        );

        // Secondary page 3 must still be unblocked by ser 2's handoff!
        await ser3Entered.future.timeout(const Duration(seconds: 3));
        expect(
          outboundKeys.contains('eh:z2'),
          isFalse,
          reason:
              'mode=$mode must never mark zero-outbound ser 2 as dispatched',
        );
        if (mode == 'whitespaceBili') {
          expect(biliHttpCallsOnSer2, 0);
        }
      }
    });

    test('R4-#2 setEnabled(false)->setEnabled(true) reuses dispatched multi-bubble Bili prefetch and refreshes enableGeneration so per-bubble fallback succeeds', () async {
      final tempDir = await Directory.systemTemp.createTemp('r4_reenable_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      // Page 1 cached for bili so prefetch immediately launches page 2.
      final biliKey = BiliIndexProvider().resultKeyFor('zh-Hans');
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:re1',
          gid: 'r4-re-gid',
          ser: 1,
          imageWidth: 240,
          imageHeight: 320,
          detectorId: 'recording-det',
          ocrId: 'fixed-ocr',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          sourceLang: 'ja',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              bubbleBox: Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
              textBox: Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
              orientation: TextOrientation.vertical,
              sourceText: 'P1',
              ocrRevision: 1,
            ),
          ],
          results: {
            biliKey: TranslationSourceResult(
              resultKey: biliKey,
              sourceId: 'bili',
              versions: [
                TranslationVersion(
                  texts: const {'b0': '页1译'},
                  createdAt: DateTime.now().toUtc(),
                  ocrRevisions: const {'b0': 1},
                ),
              ],
              current: 0,
            ),
          },
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:re2',
          gid: 'r4-re-gid',
          ser: 2,
          imageWidth: 240,
          imageHeight: 320,
          detectorId: 'recording-det',
          ocrId: 'fixed-ocr',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          sourceLang: 'ja',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              bubbleBox: Rect.fromLTRB(0.1, 0.1, 0.45, 0.45),
              textBox: Rect.fromLTRB(0.15, 0.15, 0.40, 0.40),
              orientation: TextOrientation.vertical,
              sourceText: 'BUB0',
              ocrRevision: 1,
            ),
            TranslationBubble(
              id: 'b1',
              order: 1,
              kind: BubbleKind.dialogue,
              bubbleBox: Rect.fromLTRB(0.55, 0.1, 0.90, 0.45),
              textBox: Rect.fromLTRB(0.60, 0.15, 0.85, 0.40),
              orientation: TextOrientation.vertical,
              sourceText: 'BUB1',
              ocrRevision: 1,
            ),
          ],
          updatedAt: DateTime.now().toUtc(),
        ),
      );

      final batchStarted = Completer<void>();
      final releaseBatch = Completer<void>();
      final pf2TranslateDone = Completer<void>();
      var pf2Calls = 0;

      final biliHttp = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          final n = ++pf2Calls;
          if (n == 1) {
            if (!batchStarted.isCompleted) {
              batchStarted.complete();
            }
            await releaseBatch.future;
            // Malformed batch (missing [1]) triggers per-bubble fallback!
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': '[0] 残缺'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          }
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': n == 2 ? '补全0' : '补全1'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final scheduler = _ObservingTranslateScheduler(
        onTranslateDone: (imageKey) {
          if (imageKey == 'eh:re2' && !pf2TranslateDone.isCompleted) {
            pf2TranslateDone.complete();
          }
        },
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(onDetect: (_) async => const []),
        ocr: _FixedOcr('X'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          sourceOrder: ['bili', 'google'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r4-re-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 2,
            groupFn: (ser) => [ser],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:re$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: biliHttp,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      await controller.setEnabled(true, sourceId: 'bili');
      await batchStarted.future.timeout(const Duration(seconds: 3));

      // Disable then re-enable with the same source: dispatched prefetch is
      // reused with refreshed enableGeneration so fallback bubbles succeed!
      await controller.setEnabled(false);
      await controller.setEnabled(true, sourceId: 'bili');
      releaseBatch.complete();

      await pf2TranslateDone.future.timeout(const Duration(seconds: 3));
      expect(pf2Calls, 3, reason: '1 reused batch + 2 per-bubble fallbacks');
      final cached = await repo.getLayer('eh:re2');
      expect(
        cached?.results[biliKey]?.currentVersion.texts,
        equals({'b0': '补全0', 'b1': '补全1'}),
      );
    });

    test('R4-#3 dispatched prefetch failing with 429/network after setEnabled(false) (both askToSwitch and autoNextFree) or disabled mid-render never emits notice, auto-switches source, or emits PageRevealed', () async {
      for (final policy in [
        SourceErrorPolicy.askToSwitch,
        SourceErrorPolicy.autoNextFree,
      ]) {
        final tempDir = await Directory.systemTemp.createTemp('r4_err_$policy');
        addTearDown(() => tempDir.delete(recursive: true));
        final png = _samplePagePng();
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');
        final biliKey = BiliIndexProvider().resultKeyFor('zh-Hans');

        // Page 1 cached so page 2 prefetch starts immediately.
        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:e1',
            gid: 'r4-err-$policy',
            ser: 1,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: const [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: 'E1',
                ocrRevision: 1,
              ),
            ],
            results: {
              biliKey: TranslationSourceResult(
                resultKey: biliKey,
                sourceId: 'bili',
                versions: [
                  TranslationVersion(
                    texts: const {'b0': '已译'},
                    createdAt: DateTime.now().toUtc(),
                    ocrRevisions: const {'b0': 1},
                  ),
                ],
                current: 0,
              ),
            },
            updatedAt: DateTime.now().toUtc(),
          ),
        );
        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:e2',
            gid: 'r4-err-$policy',
            ser: 2,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: const [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: 'E2',
                ocrRevision: 1,
              ),
            ],
            updatedAt: DateTime.now().toUtc(),
          ),
        );

        final pf2Started = Completer<void>();
        final releasePf2 = Completer<void>();
        final pf2Done = Completer<void>();

        final biliHttp = dio.Dio()
          ..httpClientAdapter = _RecordingAdapter((options) async {
            if (!pf2Started.isCompleted) {
              pf2Started.complete();
            }
            await releasePf2.future;
            return dio.ResponseBody.fromString('rate limited', 429);
          });

        final scheduler = _ObservingTranslateScheduler(
          onTranslateDone: (imageKey) {
            if (imageKey == 'eh:e2' && !pf2Done.isCompleted) {
              pf2Done.complete();
            }
          },
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr('X'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final settings = ValueNotifier(
          ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            onSourceError: policy,
            sourceOrder: const ['bili', 'google'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r4-err-$policy',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 2,
              groupFn: (ser) => [ser],
              resolveFn: (ser, {cancel}) async => TranslateImageRef(
                ser: ser,
                imageKey: 'eh:e$ser',
                loadBytes: () async => png,
              ),
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            httpClient: biliHttp,
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        final revealed = <int>[];
        final sub = controller.events.listen((e) {
          if (e is PageRevealed) {
            revealed.add(e.ser);
          }
        });
        addTearDown(sub.cancel);

        await controller.setEnabled(true, sourceId: 'bili');
        await pf2Started.future.timeout(const Duration(seconds: 3));
        await controller.setEnabled(false);

        releasePf2.complete();
        await pf2Done.future.timeout(const Duration(seconds: 3));
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);

        expect(
          controller.snapshot.value.notice,
          isNull,
          reason: 'policy=$policy must not show notice after disable',
        );
        expect(
          controller.snapshot.value.activeSourceId,
          'bili',
          reason: 'policy=$policy must not auto-switch source after disable',
        );
        expect(revealed.contains(2), isFalse);
        expect(
          controller.page(2).value.phase,
          isNot(PageTranslatePhase.failed),
        );
        expect(controller.page(2).value.phase, isNot(PageTranslatePhase.ready));
        expect(controller.page(2).value.failure, isNull);
      }

      // Also test disabling mid-renderLayer await on visible page 1 -> no PageRevealed.
      final tempDir = await Directory.systemTemp.createTemp('r4_midrender_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final renderEntered = Completer<void>();
      final releaseRender = Completer<void>();
      final renderDone = Completer<void>();

      final scheduler = _ObservingTranslateScheduler(
        onRenderGate: (imageKey, _) async {
          if (imageKey == 'eh:mr1') {
            if (!renderEntered.isCompleted) {
              renderEntered.complete();
            }
            await releaseRender.future;
          }
        },
        onRenderComplete: (imageKey, _) {
          if (imageKey == 'eh:mr1' && !renderDone.isCompleted) {
            renderDone.complete();
          }
        },
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('MR1'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );
      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          sourceOrder: ['google', 'system'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r4-mr-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (ser) => [ser],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:mr$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          googleProvider: GoogleProvider(
            translateFn: (text, {required from, required to}) async =>
                'G:$text',
          ),
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      final revealed = <int>[];
      final sub = controller.events.listen((e) {
        if (e is PageRevealed) {
          revealed.add(e.ser);
        }
      });
      addTearDown(sub.cancel);

      await controller.setEnabled(true, sourceId: 'google');
      await renderEntered.future.timeout(const Duration(seconds: 3));
      await controller.setEnabled(false);
      releaseRender.complete();
      await renderDone.future.timeout(const Duration(seconds: 3));
      await Future<void>.delayed(Duration.zero);

      expect(revealed, isEmpty);
      expect(controller.page(1).value.phase, isNot(PageTranslatePhase.ready));
    });

    test('R4-#4 bili 9B->35B->9B cancels stale 9B1 and freeText/layoutPolicy changes cancel stale same-key flights', () async {
      final tempDir = await Directory.systemTemp.createTemp('r4_samekey_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:sk1',
          gid: 'r4-sk-gid',
          ser: 1,
          imageWidth: 240,
          imageHeight: 320,
          detectorId: 'recording-det',
          ocrId: 'fixed-ocr',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          sourceLang: 'ja',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              bubbleBox: Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
              textBox: Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
              orientation: TextOrientation.vertical,
              sourceText: 'SK1',
              ocrRevision: 1,
            ),
            TranslationBubble(
              id: 'b1',
              order: 1,
              kind: BubbleKind.narration,
              isFreeText: true,
              isLikelySfx: true,
              bubbleBox: Rect.fromLTRB(0.1, 0.7, 0.4, 0.9),
              textBox: Rect.fromLTRB(0.12, 0.72, 0.38, 0.88),
              orientation: TextOrientation.horizontal,
              sourceText: 'SFX1',
              ocrRevision: 1,
            ),
          ],
          updatedAt: DateTime.now().toUtc(),
        ),
      );

      final first9bStarted = Completer<void>();
      final releaseFirst9b = Completer<void>();
      final firstLayoutStarted = Completer<void>();
      final releaseFirstLayout = Completer<void>();
      var calls9b = 0;
      var calls35b = 0;

      final biliHttp = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          final body = options.data! as Map<String, Object?>;
          final model = body['model']! as String;
          if (model == BiliIndexProvider.defaultModel) {
            final n = ++calls9b;
            if (n == 1) {
              if (!first9bStarted.isCompleted) {
                first9bStarted.complete();
              }
              await releaseFirst9b.future;
              return dio.ResponseBody.fromString(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': 'STALE_9B1'},
                    },
                  ],
                }),
                200,
                headers: {
                  dio.Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'FRESH_9B2'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          }
          calls35b++;
          if (calls35b == 2) {
            if (!firstLayoutStarted.isCompleted) {
              firstLayoutStarted.complete();
            }
            await releaseFirstLayout.future;
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'STALE_LAYOUT_35B'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          }
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'FRESH_35B_$calls35b'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('SK1'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          sourceOrder: ['bili', 'google'],
          biliModel: BiliIndexProvider.defaultModel,
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r4-sk-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (ser) => [ser],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:sk$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: biliHttp,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      // 1. 9B -> 35B -> 9B: stale 9B1 must be cancelled and never overwrite 9B2.
      final key9b = BiliIndexProvider(model: BiliIndexProvider.defaultModel)
          .resultKeyFor('zh-Hans');
      await controller.setEnabled(true, sourceId: 'bili');
      await first9bStarted.future.timeout(const Duration(seconds: 3));

      settings.value = settings.value.copyWith(
        biliModel: BiliIndexProvider.largeModel,
      );
      settings.value = settings.value.copyWith(
        biliModel: BiliIndexProvider.defaultModel,
      );

      final deadline9b2 = DateTime.now().add(const Duration(seconds: 3));
      while ((controller.page(1).value.phase != PageTranslatePhase.ready ||
              controller.page(1).value.resultKey != key9b) &&
          DateTime.now().isBefore(deadline9b2)) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      releaseFirst9b.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final layerAfter9b = await repo.getLayer('eh:sk1');
      expect(
        layerAfter9b?.results[key9b]?.currentVersion.texts['b0'],
        'FRESH_9B2',
      );
      expect(controller.page(1).value.bubbles.first.text, 'FRESH_9B2');

      // 2. freeText / layout policy change cancels stale same-key flight.
      settings.value = settings.value.copyWith(
        biliModel: BiliIndexProvider.largeModel,
      );
      final key35b = BiliIndexProvider(model: BiliIndexProvider.largeModel)
          .resultKeyFor('zh-Hans');
      final deadline35b = DateTime.now().add(const Duration(seconds: 3));
      while ((controller.page(1).value.phase != PageTranslatePhase.ready ||
              controller.page(1).value.resultKey != key35b) &&
          DateTime.now().isBefore(deadline35b)) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }

      // Switch freeText to `all` (exposes b1 -> triggers new 35B request #2),
      // then change fontSize mid-flight so stale #2 is cancelled and replaced by #3.
      settings.value = settings.value.copyWith(freeText: FreeTextPolicy.all);
      await firstLayoutStarted.future.timeout(const Duration(seconds: 3));
      settings.value = settings.value.copyWith(
        fontSize: FontSizePolicy.unifyPage,
      );

      final deadlineLayout = DateTime.now().add(const Duration(seconds: 3));
      while ((controller.page(1).value.phase != PageTranslatePhase.ready ||
              controller
                      .page(1)
                      .value
                      .bubbles
                      .where((b) => b.bubbleId == 'b1')
                      .map((b) => b.text)
                      .firstOrNull !=
                  'FRESH_35B_3') &&
          DateTime.now().isBefore(deadlineLayout)) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      releaseFirstLayout.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final layerAfterLayout = await repo.getLayer('eh:sk1');
      expect(
        layerAfterLayout?.results[key35b]?.currentVersion.texts['b1'],
        'FRESH_35B_3',
      );
      expect(
        controller
            .page(1)
            .value
            .bubbles
            .firstWhere((b) => b.bubbleId == 'b1')
            .text,
        'FRESH_35B_3',
      );
    });

    test('R5-#1 reusing dispatched visible flight across setEnabled(false)->setEnabled(true) refreshes enableGeneration, avoids duplicate HTTP, caches, and reaches ready + PageRevealed', () async {
      final tempDir = await Directory.systemTemp.createTemp('r5_vis_reuse_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:vis1',
          gid: 'r5-vis-gid',
          ser: 1,
          imageWidth: 240,
          imageHeight: 320,
          detectorId: 'recording-det',
          ocrId: 'fixed-ocr',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          sourceLang: 'ja',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              bubbleBox: Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
              textBox: Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
              orientation: TextOrientation.vertical,
              sourceText: 'VIS1',
              ocrRevision: 1,
            ),
          ],
          updatedAt: DateTime.now().toUtc(),
        ),
      );

      final requestDispatched = Completer<void>();
      final releaseResponse = Completer<void>();
      var httpCalls = 0;

      final biliHttp = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          httpCalls++;
          if (!requestDispatched.isCompleted) {
            requestDispatched.complete();
          }
          await releaseResponse.future;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'REUSED_VISIBLE_OK'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(
          onDetect: (_) async => const [
            DetectedBox(
              Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
              DetectedClass.bubble,
              0.92,
            ),
            DetectedBox(
              Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
              DetectedClass.textBubble,
              0.95,
            ),
          ],
        ),
        ocr: _FixedOcr('VIS1'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          sourceOrder: ['bili', 'google'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r5-vis-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 1,
            groupFn: (ser) => [ser],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:vis$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: biliHttp,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      final revealed = <int>[];
      final sub = controller.events.listen((e) {
        if (e is PageRevealed) {
          revealed.add(e.ser);
        }
      });
      addTearDown(sub.cancel);

      await controller.setEnabled(true, sourceId: 'bili');
      await requestDispatched.future.timeout(const Duration(seconds: 3));
      expect(httpCalls, 1);

      // Disable then re-enable same source while visible request is in-flight:
      // controller must reuse the dispatched flight and refresh enableGeneration.
      await controller.setEnabled(false);
      await controller.setEnabled(true, sourceId: 'bili');

      releaseResponse.complete();
      await controller
          .waitForPageFlightsForTest(1)
          .timeout(const Duration(seconds: 3));

      expect(httpCalls, 1);
      final keyBili = BiliIndexProvider().resultKeyFor('zh-Hans');
      final cached = await repo.getLayer('eh:vis1');
      expect(
        cached?.results[keyBili]?.currentVersion.texts['b0'],
        'REUSED_VISIBLE_OK',
      );
      expect(controller.page(1).value.phase, PageTranslatePhase.ready);
      expect(controller.page(1).value.bubbles.first.text, 'REUSED_VISIBLE_OK');
      expect(revealed, contains(1));
    });

    test('R6-#1 spread [2, 3] translates in parallel while strictly revealing right-before-left (ser 2 before ser 3)', () async {
      final tempDir = await Directory.systemTemp.createTemp('r6_order_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      for (final (ser, text) in const [(2, 'RIGHT2'), (3, 'LEFT3')]) {
        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:ord$ser',
            gid: 'r6-ord-gid',
            ser: ser,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: text,
                ocrRevision: 1,
              ),
            ],
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      }

      final ser2HttpStarted = Completer<void>();
      final ser3HttpStarted = Completer<void>();
      final releaseSer2 = Completer<void>();
      final releaseSer3 = Completer<void>();
      final ser3RenderDone = Completer<void>();

      final biliHttp = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          final body = jsonEncode(options.data);
          if (body.contains('LEFT3')) {
            if (!ser3HttpStarted.isCompleted) {
              ser3HttpStarted.complete();
            }
            await releaseSer3.future;
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'T_LEFT3'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          }
          if (!ser2HttpStarted.isCompleted) {
            ser2HttpStarted.complete();
          }
          await releaseSer2.future;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'T_RIGHT2'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final scheduler = _ObservingTranslateScheduler(
        onRenderComplete: (imageKey, _) {
          if (imageKey == 'eh:ord3' && !ser3RenderDone.isCompleted) {
            ser3RenderDone.complete();
          }
        },
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(onDetect: (_) async => const []),
        ocr: _FixedOcr('UNUSED'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          sourceOrder: ['bili', 'google'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r6-ord-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:ord$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: biliHttp,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      final revealed = <int>[];
      final bubbleRevealed = <int>[];
      final ser3RevealWaitEntered = Completer<int>();
      controller.onRevealWaitEnteredForTest = (ser, jobId) {
        if (ser == 3 && !ser3RevealWaitEntered.isCompleted) {
          ser3RevealWaitEntered.complete(jobId);
        }
      };
      final sub = controller.events.listen((e) {
        if (e is PageRevealed) {
          revealed.add(e.ser);
        } else if (e is BubbleRevealed) {
          bubbleRevealed.add(e.ser);
        }
      });
      addTearDown(sub.cancel);

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true, sourceId: 'bili');

      // Primary page 2 dispatches first, then secondary page 3 dispatches in
      // parallel BEFORE page 2 finishes its HTTP response.
      await ser2HttpStarted.future.timeout(const Duration(seconds: 3));
      await ser3HttpStarted.future.timeout(const Duration(seconds: 3));

      // Release left page 3 first: it must persist cache, finish renderLayer +
      // predecode, and explicitly enter the reveal gate behind page 2.
      releaseSer3.complete();
      await ser3RenderDone.future.timeout(const Duration(seconds: 3));
      final ser3JobId = await ser3RevealWaitEntered.future.timeout(
        const Duration(seconds: 3),
      );
      expect(ser3JobId, greaterThan(0));
      final keyBili = BiliIndexProvider().resultKeyFor('zh-Hans');
      final layer3 = await repo.getLayer('eh:ord3');
      expect(layer3?.results[keyBili]?.currentVersion.texts['b0'], 'T_LEFT3');
      expect(controller.page(3).value.phase, isNot(PageTranslatePhase.ready));
      expect(revealed, isEmpty);
      expect(bubbleRevealed, isNot(contains(3)));

      // Now release right page 2: PageRevealed(2) strictly precedes PageRevealed(3).
      releaseSer2.complete();
      await controller
          .waitForPageFlightsForTest(2)
          .timeout(const Duration(seconds: 3));
      await controller
          .waitForPageFlightsForTest(3)
          .timeout(const Duration(seconds: 3));

      expect(revealed, [2, 3]);
      expect(controller.page(2).value.phase, PageTranslatePhase.ready);
      expect(controller.page(3).value.phase, PageTranslatePhase.ready);
      expect(controller.page(2).value.bubbles.first.text, 'T_RIGHT2');
      expect(controller.page(3).value.bubbles.first.text, 'T_LEFT3');
    });

    test('R6-#2 primary page failure or null resolve never deadlocks secondary page waiting on reveal', () async {
      for (final mode in const ['providerFailure', 'nullResolve']) {
        final tempDir = await Directory.systemTemp.createTemp('r6_nodl_$mode');
        addTearDown(() => tempDir.delete(recursive: true));
        final png = _samplePagePng();
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');

        for (final (ser, text) in const [(2, 'FAIL2'), (3, 'OK3')]) {
          await repo.saveLayer(
            TranslationLayer(
              imageKey: 'eh:nd$ser',
              gid: 'r6-nd-$mode',
              ser: ser,
              imageWidth: 240,
              imageHeight: 320,
              detectorId: 'recording-det',
              ocrId: 'fixed-ocr',
              pipelineVersion: TranslationLayer.currentPipelineVersion,
              freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
              sourceLang: 'ja',
              bubbles: [
                TranslationBubble(
                  id: 'b0',
                  order: 0,
                  kind: BubbleKind.dialogue,
                  bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                  textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                  orientation: TextOrientation.vertical,
                  sourceText: text,
                  ocrRevision: 1,
                ),
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
        }

        final ser2HttpStarted = Completer<void>();
        final releaseSer2 = Completer<void>();
        final ser3RenderDone = Completer<void>();

        final biliHttp = dio.Dio()
          ..httpClientAdapter = _RecordingAdapter((options) async {
            final body = jsonEncode(options.data);
            if (body.contains('OK3')) {
              return dio.ResponseBody.fromString(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': 'T_OK3'},
                    },
                  ],
                }),
                200,
                headers: {
                  dio.Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            if (!ser2HttpStarted.isCompleted) {
              ser2HttpStarted.complete();
            }
            await releaseSer2.future;
            return dio.ResponseBody.fromString(
              jsonEncode({'error': 'server_error'}),
              500,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          });

        final scheduler = _ObservingTranslateScheduler(
          onRenderComplete: (imageKey, _) {
            if (imageKey == 'eh:nd3' && !ser3RenderDone.isCompleted) {
              ser3RenderDone.complete();
            }
          },
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr('UNUSED'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            sourceOrder: ['bili', 'google'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r6-nd-$mode',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 3,
              groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
              resolveFn: (ser, {cancel}) async {
                if (mode == 'nullResolve' && ser == 2) {
                  return null;
                }
                return TranslateImageRef(
                  ser: ser,
                  imageKey: 'eh:nd$ser',
                  loadBytes: () async => png,
                );
              },
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            httpClient: biliHttp,
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        final revealed = <int>[];
        final ser3RevealWaitEntered = Completer<int>();
        controller.onRevealWaitEnteredForTest = (ser, jobId) {
          if (ser == 3 && !ser3RevealWaitEntered.isCompleted) {
            ser3RevealWaitEntered.complete(jobId);
          }
        };
        final sub = controller.events.listen((e) {
          if (e is PageRevealed) {
            revealed.add(e.ser);
          }
        });
        addTearDown(sub.cancel);

        controller.onVisibleGroupChanged(const [2, 3], jump: false);
        await controller.setEnabled(true, sourceId: 'bili');

        if (mode == 'providerFailure') {
          await ser2HttpStarted.future.timeout(const Duration(seconds: 3));
          await ser3RenderDone.future.timeout(const Duration(seconds: 3));
          final ser3JobId = await ser3RevealWaitEntered.future.timeout(
            const Duration(seconds: 3),
          );
          expect(ser3JobId, greaterThan(0));
          expect(
            revealed,
            isEmpty,
            reason: 'ser 3 waits while ser 2 is still in-flight',
          );
          releaseSer2.complete();
        }

        await controller
            .waitForPageFlightsForTest(2)
            .timeout(const Duration(seconds: 3));
        await controller
            .waitForPageFlightsForTest(3)
            .timeout(const Duration(seconds: 3));

        expect(controller.page(3).value.phase, PageTranslatePhase.ready);
        expect(controller.page(3).value.bubbles.first.text, 'T_OK3');
        expect(revealed, [3]);
      }
    });

    test('R6-#3 cached fast-path secondary page waits for uncached primary page before revealing', () async {
      final tempDir = await Directory.systemTemp.createTemp('r6_fast_gate_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');
      final keyBili = BiliIndexProvider().resultKeyFor('zh-Hans');

      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:fg2',
          gid: 'r6-fg-gid',
          ser: 2,
          imageWidth: 240,
          imageHeight: 320,
          detectorId: 'recording-det',
          ocrId: 'fixed-ocr',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          sourceLang: 'ja',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              bubbleBox: Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
              textBox: Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
              orientation: TextOrientation.vertical,
              sourceText: 'UNCACHED2',
              ocrRevision: 1,
            ),
          ],
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      await repo.saveLayer(
        TranslationLayer(
          imageKey: 'eh:fg3',
          gid: 'r6-fg-gid',
          ser: 3,
          imageWidth: 240,
          imageHeight: 320,
          detectorId: 'recording-det',
          ocrId: 'fixed-ocr',
          pipelineVersion: TranslationLayer.currentPipelineVersion,
          freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
          sourceLang: 'ja',
          bubbles: const [
            TranslationBubble(
              id: 'b0',
              order: 0,
              kind: BubbleKind.dialogue,
              bubbleBox: Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
              textBox: Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
              orientation: TextOrientation.vertical,
              sourceText: 'CACHED3',
              ocrRevision: 1,
            ),
          ],
          results: {
            keyBili: TranslationSourceResult(
              resultKey: keyBili,
              sourceId: 'bili',
              versions: [
                TranslationVersion(
                  texts: const {'b0': 'CACHED_LEFT3'},
                  createdAt: DateTime.now().toUtc(),
                  ocrRevisions: const {'b0': 1},
                ),
              ],
              current: 0,
            ),
          },
          updatedAt: DateTime.now().toUtc(),
        ),
      );

      final ser2HttpStarted = Completer<void>();
      final releaseSer2 = Completer<void>();
      final ser3RenderDone = Completer<void>();

      final biliHttp = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          if (!ser2HttpStarted.isCompleted) {
            ser2HttpStarted.complete();
          }
          await releaseSer2.future;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'ONLINE_RIGHT2'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final scheduler = _ObservingTranslateScheduler(
        onRenderComplete: (imageKey, _) {
          if (imageKey == 'eh:fg3' && !ser3RenderDone.isCompleted) {
            ser3RenderDone.complete();
          }
        },
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(onDetect: (_) async => const []),
        ocr: _FixedOcr('UNUSED'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          sourceOrder: ['bili', 'google'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r6-fg-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:fg$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: biliHttp,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      final revealed = <int>[];
      final ser3RevealWaitEntered = Completer<int>();
      controller.onRevealWaitEnteredForTest = (ser, jobId) {
        if (ser == 3 && !ser3RevealWaitEntered.isCompleted) {
          ser3RevealWaitEntered.complete(jobId);
        }
      };
      final sub = controller.events.listen((e) {
        if (e is PageRevealed) {
          revealed.add(e.ser);
        }
      });
      addTearDown(sub.cancel);

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true, sourceId: 'bili');

      await ser2HttpStarted.future.timeout(const Duration(seconds: 3));
      await ser3RenderDone.future.timeout(const Duration(seconds: 3));
      final ser3JobId = await ser3RevealWaitEntered.future.timeout(
        const Duration(seconds: 3),
      );
      expect(ser3JobId, greaterThan(0));
      expect(controller.page(3).value.phase, isNot(PageTranslatePhase.ready));
      expect(revealed, isEmpty);

      releaseSer2.complete();
      await controller
          .waitForPageFlightsForTest(2)
          .timeout(const Duration(seconds: 3));
      await controller
          .waitForPageFlightsForTest(3)
          .timeout(const Duration(seconds: 3));

      expect(revealed, [2, 3]);
      expect(controller.page(2).value.phase, PageTranslatePhase.ready);
      expect(controller.page(3).value.phase, PageTranslatePhase.ready);
    });

    test('R6-#4 setEnabled(false) immediately wakes secondary page awaiting reveal and re-enabling preserves single primary HTTP and ordered reveal', () async {
      final tempDir = await Directory.systemTemp.createTemp('r6_wake_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      for (final (ser, text) in const [(2, 'WAKE2'), (3, 'WAKE3')]) {
        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:wake$ser',
            gid: 'r6-wake-gid',
            ser: ser,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: text,
                ocrRevision: 1,
              ),
            ],
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      }

      final ser2HttpStarted = Completer<void>();
      final releaseSer2 = Completer<void>();
      final ser3FirstRenderDone = Completer<void>();
      final ser3SecondRenderDone = Completer<void>();
      var ser2HttpCalls = 0;
      var ser3HttpCalls = 0;
      var ser3RenderCount = 0;

      final biliHttp = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          final body = jsonEncode(options.data);
          if (body.contains('WAKE3')) {
            ser3HttpCalls++;
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'T_WAKE3'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          }
          ser2HttpCalls++;
          if (!ser2HttpStarted.isCompleted) {
            ser2HttpStarted.complete();
          }
          await releaseSer2.future;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'T_WAKE2'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final scheduler = _ObservingTranslateScheduler(
        onRenderComplete: (imageKey, _) {
          if (imageKey == 'eh:wake3') {
            ser3RenderCount++;
            if (ser3RenderCount == 1 && !ser3FirstRenderDone.isCompleted) {
              ser3FirstRenderDone.complete();
            } else if (ser3RenderCount >= 2 &&
                !ser3SecondRenderDone.isCompleted) {
              ser3SecondRenderDone.complete();
            }
          }
        },
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(onDetect: (_) async => const []),
        ocr: _FixedOcr('UNUSED'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          sourceOrder: ['bili', 'google'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r6-wake-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:wake$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: biliHttp,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      final revealed = <int>[];
      final ser3FirstWaitEntered = Completer<int>();
      final ser3SecondWaitEntered = Completer<int>();
      controller.onRevealWaitEnteredForTest = (ser, jobId) {
        if (ser == 3) {
          if (!ser3FirstWaitEntered.isCompleted) {
            ser3FirstWaitEntered.complete(jobId);
          } else if (!ser3SecondWaitEntered.isCompleted) {
            ser3SecondWaitEntered.complete(jobId);
          }
        }
      };
      final sub = controller.events.listen((e) {
        if (e is PageRevealed) {
          revealed.add(e.ser);
        }
      });
      addTearDown(sub.cancel);

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true, sourceId: 'bili');

      await ser2HttpStarted.future.timeout(const Duration(seconds: 3));
      await ser3FirstRenderDone.future.timeout(const Duration(seconds: 3));
      final firstJobId = await ser3FirstWaitEntered.future.timeout(
        const Duration(seconds: 3),
      );
      expect(firstJobId, greaterThan(0));
      expect(revealed, isEmpty);

      // Disable while ser 3 is explicitly blocked at the reveal gate: ser 3
      // must wake and finish its flight immediately WITHOUT waiting for ser 2.
      await controller.setEnabled(false);
      await controller
          .waitForPageFlightsForTest(3)
          .timeout(const Duration(seconds: 3));
      final keyBili = BiliIndexProvider().resultKeyFor('zh-Hans');
      final cached3 = await repo.getLayer('eh:wake3');
      expect(cached3?.results[keyBili]?.currentVersion.texts['b0'], 'T_WAKE3');
      expect(revealed, isEmpty);
      expect(ser2HttpCalls, 1);
      expect(ser3HttpCalls, 1);

      // Re-enable same source: ser 2 reuses single in-flight HTTP, ser 3 takes
      // cached fast-path and explicitly enters reveal wait with a new jobId.
      await controller.setEnabled(true, sourceId: 'bili');
      await ser3SecondRenderDone.future.timeout(const Duration(seconds: 3));
      final secondJobId = await ser3SecondWaitEntered.future.timeout(
        const Duration(seconds: 3),
      );
      expect(secondJobId, greaterThan(firstJobId));
      expect(ser2HttpCalls, 1);
      expect(ser3HttpCalls, 1);
      expect(revealed, isEmpty);

      releaseSer2.complete();
      await controller
          .waitForPageFlightsForTest(2)
          .timeout(const Duration(seconds: 3));
      await controller
          .waitForPageFlightsForTest(3)
          .timeout(const Duration(seconds: 3));

      expect(ser2HttpCalls, 1);
      expect(ser3HttpCalls, 1);
      expect(revealed, [2, 3]);
      expect(controller.page(2).value.phase, PageTranslatePhase.ready);
      expect(controller.page(3).value.phase, PageTranslatePhase.ready);
    });

    test('R6-#5 initial single [3] expanding to spread [2, 3] supersedes undispatched ser 3 and gates already-dispatched ser 3', () async {
      // Sub-case A: ser 3 not yet dispatched -> superseded so ser 2 detects and
      // dispatches first, followed by ser 3, and reveals [2, 3].
      {
        final tempDir = await Directory.systemTemp.createTemp('r6_race_a_');
        addTearDown(() => tempDir.delete(recursive: true));
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');

        final ser3ResolveEntered = Completer<void>();
        final releaseSer3Resolve = Completer<void>();
        final dispatchOrder = <String>[];
        var ser3ResolveCount = 0;

        final biliHttp = dio.Dio()
          ..httpClientAdapter = _RecordingAdapter((options) async {
            final body = jsonEncode(options.data);
            final text = body.contains('RACEA2') ? 'T_RACEA2' : 'T_RACEA3';
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': text},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          });

        final img2 = img.Image(width: 240, height: 320);
        img.fill(img2, color: img.ColorRgba8(250, 250, 250, 255));
        final png2 = Uint8List.fromList(img.encodePng(img2));
        final img3 = img.Image(width: 340, height: 320);
        img.fill(img3, color: img.ColorRgba8(250, 250, 250, 255));
        final png3 = Uint8List.fromList(img.encodePng(img3));

        final scheduler = _ObservingTranslateScheduler(
          onOutboundDispatchedHook: (imageKey) {
            if (imageKey == 'eh:racea2' || imageKey == 'eh:racea3') {
              dispatchOrder.add(imageKey);
            }
          },
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(
            onDetect: (_) async => const [
              DetectedBox(
                Rect.fromLTRB(0.25, 0.25, 0.75, 0.65),
                DetectedClass.bubble,
                0.92,
              ),
              DetectedBox(
                Rect.fromLTRB(0.32, 0.30, 0.68, 0.60),
                DetectedClass.textBubble,
                0.95,
              ),
            ],
          ),
          ocr: _DynamicOcr((crop) => crop.width > 110 ? 'RACEA3' : 'RACEA2'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            sourceOrder: ['bili', 'google'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r6-race-a',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 3,
              groupFn: (ser) => [ser],
              resolveFn: (ser, {cancel}) async {
                if (ser == 3 && ++ser3ResolveCount == 1) {
                  if (!ser3ResolveEntered.isCompleted) {
                    ser3ResolveEntered.complete();
                  }
                  await releaseSer3Resolve.future;
                }
                return TranslateImageRef(
                  ser: ser,
                  imageKey: 'eh:racea$ser',
                  loadBytes: () async => ser == 3 ? png3 : png2,
                );
              },
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            httpClient: biliHttp,
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        final revealed = <int>[];
        final sub = controller.events.listen((e) {
          if (e is PageRevealed && (e.ser == 2 || e.ser == 3)) {
            revealed.add(e.ser);
          }
        });
        addTearDown(sub.cancel);

        // Start on single left page [3], pause before dispatch, then expand to [2, 3].
        controller.onVisibleGroupChanged(const [3], jump: false);
        await controller.setEnabled(true, sourceId: 'bili');
        await ser3ResolveEntered.future.timeout(const Duration(seconds: 3));

        controller.onVisibleGroupChanged(const [2, 3], jump: false);
        releaseSer3Resolve.complete();

        await controller
            .waitForPageFlightsForTest(2)
            .timeout(const Duration(seconds: 3));
        await controller
            .waitForPageFlightsForTest(3)
            .timeout(const Duration(seconds: 3));

        expect(dispatchOrder, ['eh:racea2', 'eh:racea3']);
        expect(revealed, [2, 3]);
        expect(controller.page(2).value.phase, PageTranslatePhase.ready);
        expect(controller.page(3).value.phase, PageTranslatePhase.ready);
      }

      // Sub-case B: ser 3 already dispatched -> reused without duplicate HTTP,
      // and revealDependency gates ser 3 behind ser 2 even if ser 3 returns first.
      {
        final tempDir = await Directory.systemTemp.createTemp('r6_race_b_');
        addTearDown(() => tempDir.delete(recursive: true));
        final png = _samplePagePng();
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');

        for (final (ser, text) in const [(2, 'RACEB2'), (3, 'RACEB3')]) {
          await repo.saveLayer(
            TranslationLayer(
              imageKey: 'eh:raceb$ser',
              gid: 'r6-race-b',
              ser: ser,
              imageWidth: 240,
              imageHeight: 320,
              detectorId: 'recording-det',
              ocrId: 'fixed-ocr',
              pipelineVersion: TranslationLayer.currentPipelineVersion,
              freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
              sourceLang: 'ja',
              bubbles: [
                TranslationBubble(
                  id: 'b0',
                  order: 0,
                  kind: BubbleKind.dialogue,
                  bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                  textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                  orientation: TextOrientation.vertical,
                  sourceText: text,
                  ocrRevision: 1,
                ),
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
        }

        final ser2HttpStarted = Completer<void>();
        final ser3HttpStarted = Completer<void>();
        final releaseSer2 = Completer<void>();
        final releaseSer3 = Completer<void>();
        final ser3RenderDone = Completer<void>();
        var ser2HttpCalls = 0;
        var ser3HttpCalls = 0;

        final biliHttp = dio.Dio()
          ..httpClientAdapter = _RecordingAdapter((options) async {
            final body = jsonEncode(options.data);
            if (body.contains('RACEB3')) {
              ser3HttpCalls++;
              if (!ser3HttpStarted.isCompleted) {
                ser3HttpStarted.complete();
              }
              await releaseSer3.future;
              return dio.ResponseBody.fromString(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': 'T_RACEB3'},
                    },
                  ],
                }),
                200,
                headers: {
                  dio.Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            ser2HttpCalls++;
            if (!ser2HttpStarted.isCompleted) {
              ser2HttpStarted.complete();
            }
            await releaseSer2.future;
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'T_RACEB2'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          });

        final scheduler = _ObservingTranslateScheduler(
          onRenderComplete: (imageKey, _) {
            if (imageKey == 'eh:raceb3' && !ser3RenderDone.isCompleted) {
              ser3RenderDone.complete();
            }
          },
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr('UNUSED'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            sourceOrder: ['bili', 'google'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r6-race-b',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 3,
              groupFn: (ser) => [ser],
              resolveFn: (ser, {cancel}) async => TranslateImageRef(
                ser: ser,
                imageKey: 'eh:raceb$ser',
                loadBytes: () async => png,
              ),
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            httpClient: biliHttp,
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        final revealed = <int>[];
        final ser3RevealWaitEntered = Completer<int>();
        controller.onRevealWaitEnteredForTest = (ser, jobId) {
          if (ser == 3 && !ser3RevealWaitEntered.isCompleted) {
            ser3RevealWaitEntered.complete(jobId);
          }
        };
        final sub = controller.events.listen((e) {
          if (e is PageRevealed && (e.ser == 2 || e.ser == 3)) {
            revealed.add(e.ser);
          }
        });
        addTearDown(sub.cancel);

        // Start on single left page [3] and wait until HTTP is already dispatched.
        controller.onVisibleGroupChanged(const [3], jump: false);
        await controller.setEnabled(true, sourceId: 'bili');
        await ser3HttpStarted.future.timeout(const Duration(seconds: 3));
        expect(ser3HttpCalls, 1);

        // Expand to [2, 3]: ser 3 is reused (no duplicate HTTP) and gated on ser 2.
        controller.onVisibleGroupChanged(const [2, 3], jump: false);
        await ser2HttpStarted.future.timeout(const Duration(seconds: 3));

        releaseSer3.complete();
        await ser3RenderDone.future.timeout(const Duration(seconds: 3));
        final ser3JobId = await ser3RevealWaitEntered.future.timeout(
          const Duration(seconds: 3),
        );
        expect(ser3JobId, greaterThan(0));
        expect(ser3HttpCalls, 1);
        expect(revealed, isEmpty);

        releaseSer2.complete();
        await controller
            .waitForPageFlightsForTest(2)
            .timeout(const Duration(seconds: 3));
        await controller
            .waitForPageFlightsForTest(3)
            .timeout(const Duration(seconds: 3));

        expect(ser2HttpCalls, 1);
        expect(ser3HttpCalls, 1);
        expect(revealed, [2, 3]);
        expect(controller.page(2).value.phase, PageTranslatePhase.ready);
        expect(controller.page(3).value.phase, PageTranslatePhase.ready);
      }
    });

    test('R6-#4b same-tick setEnabled(false) immediately followed by setEnabled(true) keeps ser 3 gated behind ser 2 with ordered reveal', () async {
      final tempDir = await Directory.systemTemp.createTemp('r6_sametick_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      for (final (ser, text) in const [(2, 'TICK2'), (3, 'TICK3')]) {
        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:tick$ser',
            gid: 'r6-tick-gid',
            ser: ser,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: text,
                ocrRevision: 1,
              ),
            ],
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      }

      final ser2HttpStarted = Completer<void>();
      final releaseSer2 = Completer<void>();
      var ser2HttpCalls = 0;
      var ser3HttpCalls = 0;

      final biliHttp = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          final body = jsonEncode(options.data);
          if (body.contains('TICK3')) {
            ser3HttpCalls++;
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'T_TICK3'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          }
          ser2HttpCalls++;
          if (!ser2HttpStarted.isCompleted) {
            ser2HttpStarted.complete();
          }
          await releaseSer2.future;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'T_TICK2'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(onDetect: (_) async => const []),
        ocr: _FixedOcr('UNUSED'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          sourceOrder: ['bili', 'google'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r6-tick-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:tick$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: biliHttp,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      final revealed = <int>[];
      final wait1 = Completer<int>();
      final wait2 = Completer<int>();
      controller.onRevealWaitEnteredForTest = (ser, jobId) {
        if (ser == 3) {
          if (!wait1.isCompleted) {
            wait1.complete(jobId);
          } else if (!wait2.isCompleted) {
            wait2.complete(jobId);
          }
        }
      };
      final sub = controller.events.listen((e) {
        if (e is PageRevealed) {
          revealed.add(e.ser);
        }
      });
      addTearDown(sub.cancel);

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true, sourceId: 'bili');

      await ser2HttpStarted.future.timeout(const Duration(seconds: 3));
      await wait1.future.timeout(const Duration(seconds: 3));
      expect(revealed, isEmpty);

      // Same-tick disable immediately followed by re-enable while ser 3 is waiting.
      unawaited(controller.setEnabled(false));
      await controller.setEnabled(true, sourceId: 'bili');
      await wait2.future.timeout(const Duration(seconds: 3));
      expect(revealed, isEmpty);
      expect(ser2HttpCalls, 1);
      expect(ser3HttpCalls, 1);

      releaseSer2.complete();
      await controller
          .waitForPageFlightsForTest(2)
          .timeout(const Duration(seconds: 3));
      await controller
          .waitForPageFlightsForTest(3)
          .timeout(const Duration(seconds: 3));

      expect(ser2HttpCalls, 1);
      expect(ser3HttpCalls, 1);
      expect(revealed, [2, 3]);
      expect(controller.page(2).value.phase, PageTranslatePhase.ready);
      expect(controller.page(3).value.phase, PageTranslatePhase.ready);
    });

    test('R6-#6 shrinking spread [2, 3] to single [3] clears stale revealDependency and reveals ser 3 immediately while ser 2 stays blocked', () async {
      final tempDir = await Directory.systemTemp.createTemp('r6_shrink_');
      addTearDown(() => tempDir.delete(recursive: true));
      final png = _samplePagePng();
      final repo = InMemoryLayerRepository();
      final patchStore = PatchStore('${tempDir.path}/patches');

      for (final (ser, text) in const [(2, 'SHK2'), (3, 'SHK3')]) {
        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:shk$ser',
            gid: 'r6-shk-gid',
            ser: ser,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: text,
                ocrRevision: 1,
              ),
            ],
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      }

      final ser2HttpStarted = Completer<void>();
      final neverReleaseSer2 = Completer<void>();
      addTearDown(() {
        if (!neverReleaseSer2.isCompleted) {
          neverReleaseSer2.complete();
        }
      });

      final biliHttp = dio.Dio()
        ..httpClientAdapter = _RecordingAdapter((options) async {
          final body = jsonEncode(options.data);
          if (body.contains('SHK3')) {
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'T_SHK3'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          }
          if (!ser2HttpStarted.isCompleted) {
            ser2HttpStarted.complete();
          }
          await neverReleaseSer2.future;
          return dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'T_SHK2'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final scheduler = TranslateScheduler(
        lanes: TranslateLanePool(),
        repository: repo,
        patchStore: patchStore,
        detector: _RecordingDetector(onDetect: (_) async => const []),
        ocr: _FixedOcr('UNUSED'),
        layoutRunner: const LayoutIsolateRunner(useIsolate: false),
      );

      final settings = ValueNotifier(
        const ImageTranslateSettings(
          longPressDiscovered: true,
          prefetch: PrefetchPolicy.p1,
          sourceOrder: ['bili', 'google'],
        ),
      );
      final modelState = ValueNotifier(
        const ModelDownloadState(ModelPhase.ready),
      );
      final controller = ReaderTranslateControllerImpl(
        session: ReaderTranslateSession(
          gid: 'r6-shk-gid',
          galleryLanguage: 'japanese',
          images: _CustomSourceImageSource(
            fileCount: 3,
            groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
            resolveFn: (ser, {cancel}) async => TranslateImageRef(
              ser: ser,
              imageKey: 'eh:shk$ser',
              loadBytes: () async => png,
            ),
          ),
        ),
        settingsListenable: settings,
        updateSettings: (fn) async => settings.value = fn(settings.value),
        modelStateListenable: modelState,
        registry: ProviderRegistry(
          nativeBridge: _StubNativeBridge(),
          secretStore: InMemorySecretStore(),
          httpClient: biliHttp,
          isWindowsOverride: false,
        ),
        repository: repo,
        patchStore: patchStore,
        scheduler: scheduler,
        deviceCondition: _StubProbe(),
        shouldShowButton: true,
        modelExpectedBytes: 0,
        requireModelsReadyOnDevice: false,
      );
      addTearDown(() async {
        await controller.dispose();
        settings.dispose();
        modelState.dispose();
      });

      final revealed = <int>[];
      final ser3WaitEntered = Completer<int>();
      controller.onRevealWaitEnteredForTest = (ser, jobId) {
        if (ser == 3 && !ser3WaitEntered.isCompleted) {
          ser3WaitEntered.complete(jobId);
        }
      };
      final sub = controller.events.listen((e) {
        if (e is PageRevealed) {
          revealed.add(e.ser);
        }
      });
      addTearDown(sub.cancel);

      controller.onVisibleGroupChanged(const [2, 3], jump: false);
      await controller.setEnabled(true, sourceId: 'bili');

      await ser2HttpStarted.future.timeout(const Duration(seconds: 3));
      await ser3WaitEntered.future.timeout(const Duration(seconds: 3));
      expect(revealed, isEmpty);

      // Shrink spread [2, 3] -> single [3] while ser 2 stays blocked forever:
      // ser 3 must clear revealDependency and reveal immediately!
      controller.onVisibleGroupChanged(const [3], jump: false);
      await controller
          .waitForPageFlightsForTest(3)
          .timeout(const Duration(seconds: 3));

      expect(controller.page(3).value.phase, PageTranslatePhase.ready);
      expect(controller.page(3).value.bubbles.first.text, 'T_SHK3');
      expect(revealed, [3]);
    });

    test('R6-#7 navigating off-screen [2, 3] -> [4, 5] (jump false & true) immediately wakes gated ser 3, keeps cache, and skips PageRevealed(3)', () async {
      for (final jump in const [false, true]) {
        final tempDir = await Directory.systemTemp.createTemp('r6_off_$jump');
        addTearDown(() => tempDir.delete(recursive: true));
        final png = _samplePagePng();
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');

        for (final (ser, text) in const [
          (2, 'OFF2'),
          (3, 'OFF3'),
          (4, 'OFF4'),
          (5, 'OFF5'),
        ]) {
          await repo.saveLayer(
            TranslationLayer(
              imageKey: 'eh:off$ser',
              gid: 'r6-off-$jump',
              ser: ser,
              imageWidth: 240,
              imageHeight: 320,
              detectorId: 'recording-det',
              ocrId: 'fixed-ocr',
              pipelineVersion: TranslationLayer.currentPipelineVersion,
              freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
              sourceLang: 'ja',
              bubbles: [
                TranslationBubble(
                  id: 'b0',
                  order: 0,
                  kind: BubbleKind.dialogue,
                  bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                  textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                  orientation: TextOrientation.vertical,
                  sourceText: text,
                  ocrRevision: 1,
                ),
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
        }

        final ser2HttpStarted = Completer<void>();
        final neverReleaseSer2 = Completer<void>();
        addTearDown(() {
          if (!neverReleaseSer2.isCompleted) {
            neverReleaseSer2.complete();
          }
        });

        final biliHttp = dio.Dio()
          ..httpClientAdapter = _RecordingAdapter((options) async {
            final body = jsonEncode(options.data);
            if (body.contains('OFF5')) {
              return dio.ResponseBody.fromString(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': 'T_OFF5'},
                    },
                  ],
                }),
                200,
                headers: {
                  dio.Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            if (body.contains('OFF4')) {
              return dio.ResponseBody.fromString(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': 'T_OFF4'},
                    },
                  ],
                }),
                200,
                headers: {
                  dio.Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            if (body.contains('OFF3')) {
              return dio.ResponseBody.fromString(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': 'T_OFF3'},
                    },
                  ],
                }),
                200,
                headers: {
                  dio.Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            if (!ser2HttpStarted.isCompleted) {
              ser2HttpStarted.complete();
            }
            await neverReleaseSer2.future;
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'T_OFF2'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          });

        final scheduler = TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr('UNUSED'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            sourceOrder: ['bili', 'google'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r6-off-$jump',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 5,
              groupFn: (ser) => ser == 1
                  ? const [1]
                  : (ser <= 3 ? const [2, 3] : const [4, 5]),
              resolveFn: (ser, {cancel}) async => TranslateImageRef(
                ser: ser,
                imageKey: 'eh:off$ser',
                loadBytes: () async => png,
              ),
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            httpClient: biliHttp,
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        final revealed = <int>[];
        final ser3WaitEntered = Completer<int>();
        controller.onRevealWaitEnteredForTest = (ser, jobId) {
          if (ser == 3 && !ser3WaitEntered.isCompleted) {
            ser3WaitEntered.complete(jobId);
          }
        };
        final sub = controller.events.listen((e) {
          if (e is PageRevealed) {
            revealed.add(e.ser);
          }
        });
        addTearDown(sub.cancel);

        controller.onVisibleGroupChanged(const [2, 3], jump: false);
        await controller.setEnabled(true, sourceId: 'bili');

        await ser2HttpStarted.future.timeout(const Duration(seconds: 3));
        await ser3WaitEntered.future.timeout(const Duration(seconds: 3));
        expect(revealed, isNot(contains(3)));

        // Turn away to [4, 5] while ser 2 stays blocked: ser 3 wakes and exits
        // immediately without emitting PageRevealed(3), keeping cached text.
        controller.onVisibleGroupChanged(const [4, 5], jump: jump);
        await controller
            .waitForPageFlightsForTest(3)
            .timeout(const Duration(seconds: 3));
        await controller
            .waitForPageFlightsForTest(4)
            .timeout(const Duration(seconds: 3));
        await controller
            .waitForPageFlightsForTest(5)
            .timeout(const Duration(seconds: 3));

        final keyBili = BiliIndexProvider().resultKeyFor('zh-Hans');
        final cached3 = await repo.getLayer('eh:off3');
        expect(cached3?.results[keyBili]?.currentVersion.texts['b0'], 'T_OFF3');
        expect(revealed, isNot(contains(3)));
        expect(controller.page(3).value.phase, isNot(PageTranslatePhase.ready));
      }
    });

    test('R6-#8 setEnabled(true, sourceId: B) and retranslatePage(2, sourceId: B) immediately wake gated old-source ser 3 while old ser 2 stays blocked', () async {
      for (final action in const ['setEnabledSwitch', 'retranslateSwitch']) {
        final tempDir = await Directory.systemTemp.createTemp('r6_sw_$action');
        addTearDown(() => tempDir.delete(recursive: true));
        final png = _samplePagePng();
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');

        for (final (ser, text) in const [(2, 'SW2'), (3, 'SW3')]) {
          await repo.saveLayer(
            TranslationLayer(
              imageKey: 'eh:sw$ser',
              gid: 'r6-sw-$action',
              ser: ser,
              imageWidth: 240,
              imageHeight: 320,
              detectorId: 'recording-det',
              ocrId: 'fixed-ocr',
              pipelineVersion: TranslationLayer.currentPipelineVersion,
              freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
              sourceLang: 'ja',
              bubbles: [
                TranslationBubble(
                  id: 'b0',
                  order: 0,
                  kind: BubbleKind.dialogue,
                  bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                  textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                  orientation: TextOrientation.vertical,
                  sourceText: text,
                  ocrRevision: 1,
                ),
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
        }

        final ser2HttpStarted = Completer<void>();
        final neverReleaseSer2 = Completer<void>();
        addTearDown(() {
          if (!neverReleaseSer2.isCompleted) {
            neverReleaseSer2.complete();
          }
        });

        final biliHttp = dio.Dio()
          ..httpClientAdapter = _RecordingAdapter((options) async {
            final body = jsonEncode(options.data);
            if (body.contains('SW3')) {
              return dio.ResponseBody.fromString(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': 'BILI_SW3'},
                    },
                  ],
                }),
                200,
                headers: {
                  dio.Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            if (!ser2HttpStarted.isCompleted) {
              ser2HttpStarted.complete();
            }
            await neverReleaseSer2.future;
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'BILI_SW2'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          });

        final scheduler = TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr('UNUSED'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            sourceOrder: ['bili', 'google'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r6-sw-$action',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 3,
              groupFn: (ser) => ser == 1 ? const [1] : const [2, 3],
              resolveFn: (ser, {cancel}) async => TranslateImageRef(
                ser: ser,
                imageKey: 'eh:sw$ser',
                loadBytes: () async => png,
              ),
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            httpClient: biliHttp,
            googleProvider: GoogleProvider(
              translateFn: (text, {required from, required to}) async =>
                  'GOOG:$text',
            ),
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        final keyBili = BiliIndexProvider().resultKeyFor('zh-Hans');
        final biliRevealedSers = <int>[];
        final ser3WaitEntered = Completer<int>();
        controller.onRevealWaitEnteredForTest = (ser, jobId) {
          if (ser == 3 && !ser3WaitEntered.isCompleted) {
            ser3WaitEntered.complete(jobId);
          }
        };
        final sub = controller.events.listen((e) {
          if (e is PageRevealed &&
              controller.page(e.ser).value.resultKey == keyBili) {
            biliRevealedSers.add(e.ser);
          }
        });
        addTearDown(sub.cancel);

        controller.onVisibleGroupChanged(const [2, 3], jump: false);
        await controller.setEnabled(true, sourceId: 'bili');

        await ser2HttpStarted.future.timeout(const Duration(seconds: 3));
        await ser3WaitEntered.future.timeout(const Duration(seconds: 3));

        // Switch source to google while old bili ser 2 stays blocked:
        // gated old-source ser 3 must wake and exit immediately!
        if (action == 'setEnabledSwitch') {
          await controller.setEnabled(true, sourceId: 'google');
        } else {
          await controller.retranslatePage(2, sourceId: 'google');
        }

        await controller
            .waitForPageFlightsForTest(3)
            .timeout(const Duration(seconds: 3));
        final cached3 = await repo.getLayer('eh:sw3');
        expect(
          cached3?.results[keyBili]?.currentVersion.texts['b0'],
          'BILI_SW3',
        );
        expect(biliRevealedSers, isEmpty);
        expect(controller.page(3).value.phase, PageTranslatePhase.ready);
        expect(controller.page(3).value.bubbles.first.text, 'GOOG:SW3');
      }
    });

    test('R6-#9 zero-microtask publish guard after predecode verifies 0 extra awaits and blocks stale reveal on expand or disable in fast and slow paths', () async {
      for (final mode in const [
        'zeroMicrotaskFast',
        'zeroMicrotaskSlow',
        'fastExpand',
        'slowExpand',
        'fastDisable',
      ]) {
        final isSlowMode = mode == 'slowExpand' || mode == 'zeroMicrotaskSlow';
        final isZeroMicrotaskMode =
            mode == 'zeroMicrotaskFast' || mode == 'zeroMicrotaskSlow';
        final tempDir = await Directory.systemTemp.createTemp('r6_zmt_$mode');
        addTearDown(() => tempDir.delete(recursive: true));
        final png = _samplePagePng();
        final repo = InMemoryLayerRepository();
        final keyBili = BiliIndexProvider().resultKeyFor('zh-Hans');

        final predecodeEntered = Completer<void>();
        final releasePredecode = Completer<void>();
        final patchStore = _GatedPatchStore(
          '${tempDir.path}/patches',
          returnNullAfterGate: isZeroMicrotaskMode,
          onReadPatch: () async {
            if (!predecodeEntered.isCompleted) {
              predecodeEntered.complete();
              await releasePredecode.future;
            }
          },
        );

        String? cachedPatchFile;
        if (!isSlowMode) {
          cachedPatchFile = await patchStore.savePatch(
            gid: 'r6-zmt-$mode',
            imageKey: 'eh:zmt3',
            bubbleId: 'b0',
            pngBytes: png,
          );
        }

        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:zmt2',
            gid: 'r6-zmt-$mode',
            ser: 2,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: const [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: 'ZMT2',
                ocrRevision: 1,
              ),
            ],
            updatedAt: DateTime.now().toUtc(),
          ),
        );
        await repo.saveLayer(
          TranslationLayer(
            imageKey: 'eh:zmt3',
            gid: 'r6-zmt-$mode',
            ser: 3,
            imageWidth: 240,
            imageHeight: 320,
            detectorId: 'recording-det',
            ocrId: 'fixed-ocr',
            pipelineVersion: TranslationLayer.currentPipelineVersion,
            freeTextPolicy: FreeTextPolicy.dialogueOnly.name,
            sourceLang: 'ja',
            bubbles: [
              TranslationBubble(
                id: 'b0',
                order: 0,
                kind: BubbleKind.dialogue,
                bubbleBox: const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
                textBox: const Rect.fromLTRB(0.25, 0.25, 0.65, 0.55),
                orientation: TextOrientation.vertical,
                sourceText: 'ZMT3',
                ocrRevision: 1,
                patchFile: cachedPatchFile,
                patchRect: cachedPatchFile == null
                    ? null
                    : const Rect.fromLTRB(0.2, 0.2, 0.7, 0.6),
              ),
            ],
            results: isSlowMode
                ? const {}
                : {
                    keyBili: TranslationSourceResult(
                      resultKey: keyBili,
                      sourceId: 'bili',
                      versions: [
                        TranslationVersion(
                          texts: const {'b0': 'CACHED_ZMT3'},
                          createdAt: DateTime.now().toUtc(),
                          ocrRevisions: const {'b0': 1},
                        ),
                      ],
                      current: 0,
                    ),
                  },
            updatedAt: DateTime.now().toUtc(),
          ),
        );

        final ser2HttpStarted = Completer<void>();
        final releaseSer2 = Completer<void>();
        var ser3HttpCalls = 0;
        final biliHttp = dio.Dio()
          ..httpClientAdapter = _RecordingAdapter((options) async {
            final body = jsonEncode(options.data);
            if (body.contains('ZMT3')) {
              ser3HttpCalls++;
              return dio.ResponseBody.fromString(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': 'ONLINE_ZMT3'},
                    },
                  ],
                }),
                200,
                headers: {
                  dio.Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            if (!ser2HttpStarted.isCompleted) {
              ser2HttpStarted.complete();
            }
            await releaseSer2.future;
            return dio.ResponseBody.fromString(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'ONLINE_ZMT2'},
                  },
                ],
              }),
              200,
              headers: {
                dio.Headers.contentTypeHeader: ['application/json'],
              },
            );
          });

        final scheduler = TranslateScheduler(
          lanes: TranslateLanePool(),
          repository: repo,
          patchStore: patchStore,
          detector: _RecordingDetector(onDetect: (_) async => const []),
          ocr: _FixedOcr('UNUSED'),
          layoutRunner: const LayoutIsolateRunner(useIsolate: false),
        );

        final settings = ValueNotifier(
          const ImageTranslateSettings(
            longPressDiscovered: true,
            prefetch: PrefetchPolicy.p1,
            sourceOrder: ['bili', 'google'],
          ),
        );
        final modelState = ValueNotifier(
          const ModelDownloadState(ModelPhase.ready),
        );
        final controller = ReaderTranslateControllerImpl(
          session: ReaderTranslateSession(
            gid: 'r6-zmt-$mode',
            galleryLanguage: 'japanese',
            images: _CustomSourceImageSource(
              fileCount: 3,
              groupFn: (ser) => [ser],
              resolveFn: (ser, {cancel}) async => TranslateImageRef(
                ser: ser,
                imageKey: 'eh:zmt$ser',
                loadBytes: () async => png,
              ),
            ),
          ),
          settingsListenable: settings,
          updateSettings: (fn) async => settings.value = fn(settings.value),
          modelStateListenable: modelState,
          registry: ProviderRegistry(
            nativeBridge: _StubNativeBridge(),
            secretStore: InMemorySecretStore(),
            httpClient: biliHttp,
            isWindowsOverride: false,
          ),
          repository: repo,
          patchStore: patchStore,
          scheduler: scheduler,
          deviceCondition: _StubProbe(),
          shouldShowButton: true,
          modelExpectedBytes: 0,
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await controller.dispose();
          settings.dispose();
          modelState.dispose();
        });

        final revealed = <int>[];
        final ser3WaitEntered = Completer<int>();
        controller.onRevealWaitEnteredForTest = (ser, jobId) {
          if (ser == 3 && !ser3WaitEntered.isCompleted) {
            ser3WaitEntered.complete(jobId);
          }
        };
        final sub = controller.events.listen((e) {
          if (e is PageRevealed && (e.ser == 2 || e.ser == 3)) {
            revealed.add(e.ser);
          }
        });
        addTearDown(sub.cancel);

        // Start on single [3] and pause right inside _predecodePatches.
        controller.onVisibleGroupChanged(const [3], jump: false);
        await controller.setEnabled(true, sourceId: 'bili');
        await predecodeEntered.future.timeout(const Duration(seconds: 3));
        final initialJobId = controller.activePageJobIdForTest(3)!;
        expect(initialJobId, greaterThan(0));
        expect(revealed, isEmpty);

        if (isZeroMicrotaskMode) {
          // Mirror the exact microtask chain from releasePredecode ->
          // readPatchBytes -> getOrLoad -> .then -> .catchError -> Future.wait
          // -> _predecodePatches -> _runPagePipeline resume.
          // Because this reference chain is attached right after
          // releasePredecode already has the production continuation queued,
          // refPredecode().then runs in the exact same microtask turn right
          // AFTER _runPagePipeline resumes from `await _predecodePatches`:
          // - With 0 extra awaits (inline `while (true)`), ready + PageRevealed
          //   are already published synchronously before refDone runs.
          // - With ANY extra await (e.g. `await awaitPreviousReveal()`),
          //   refDone runs BEFORE publish and preemptively disables it -> FAIL.
          Future<void> refReadPatchBytes() async {
            await releasePredecode.future;
          }

          Future<void> refGetOrLoad() async {
            await refReadPatchBytes();
          }

          Future<void> refPredecode() async {
            await Future.wait<void>([
              refGetOrLoad().then((_) {}).catchError((Object _) {}),
            ]);
          }

          var readyAtZeroExtraAwait = false;
          final probeDone = Completer<void>();
          unawaited(
            refPredecode().then((_) {
              readyAtZeroExtraAwait =
                  controller.page(3).value.phase == PageTranslatePhase.ready;
              // Preemptively disable right at the post-predecode microtask
              // boundary: an extra await would be cancelled before reaching
              // _setPageState(ready) / _emit(PageRevealed(3)).
              unawaited(controller.setEnabled(false));
              probeDone.complete();
            }),
          );

          releasePredecode.complete();
          await probeDone.future.timeout(const Duration(seconds: 3));
          await controller
              .waitForPageFlightsForTest(3)
              .timeout(const Duration(seconds: 3));

          expect(
            readyAtZeroExtraAwait,
            isTrue,
            reason:
                '$mode must publish ready synchronously on _predecodePatches resume with 0 extra awaits',
          );
          expect(
            revealed,
            [3],
            reason:
                '$mode must already have queued PageRevealed(3) before the post-predecode disable microtask',
          );
        } else if (mode == 'fastDisable') {
          await controller.setEnabled(false);
          releasePredecode.complete();
          await controller
              .waitForPageFlightsForTest(3)
              .timeout(const Duration(seconds: 3));
          expect(revealed, isEmpty);
          expect(
            controller.page(3).value.phase,
            isNot(PageTranslatePhase.ready),
          );
        } else {
          // Expand [3] -> [2, 3] while ser 3 is still inside _predecodePatches.
          if (mode == 'slowExpand') {
            expect(ser3HttpCalls, 1);
          }
          controller.onVisibleGroupChanged(const [2, 3], jump: false);
          await ser2HttpStarted.future.timeout(const Duration(seconds: 3));

          // Release predecode:
          // - fastExpand: undispatched cached flight (initialJobId) was
          //   superseded & cancelled; replacement flight (waitJobId != initialJobId)
          //   enters the reveal gate behind ser 2 without leaking initialJobId.
          // - slowExpand: dispatched flight (initialJobId) is reused (still 1
          //   HTTP) and the exact same initialJobId enters the reveal gate!
          releasePredecode.complete();
          final waitJobId = await ser3WaitEntered.future.timeout(
            const Duration(seconds: 3),
          );
          if (mode == 'fastExpand') {
            expect(
              waitJobId,
              isNot(initialJobId),
              reason: 'fastExpand must supersede undispatched initialJobId with a newer gated flight',
            );
            expect(waitJobId, greaterThan(initialJobId));
          } else {
            expect(
              waitJobId,
              initialJobId,
              reason: 'slowExpand must reuse the exact same dispatched initialJobId',
            );
            expect(ser3HttpCalls, 1);
          }
          expect(revealed, isEmpty);
          expect(
            controller.page(3).value.phase,
            isNot(PageTranslatePhase.ready),
          );

          releaseSer2.complete();
          await controller
              .waitForPageFlightsForTest(2)
              .timeout(const Duration(seconds: 3));
          await controller
              .waitForPageFlightsForTest(3)
              .timeout(const Duration(seconds: 3));
          if (mode == 'slowExpand') {
            expect(ser3HttpCalls, 1);
          }
          expect(revealed, [2, 3]);
          expect(controller.page(2).value.phase, PageTranslatePhase.ready);
          expect(controller.page(3).value.phase, PageTranslatePhase.ready);
        }
      }
    });
  });
}

class _GatedOcr implements MangaOcrEngine {
  _GatedOcr(this._recognize);

  final Future<String> Function(OcrCrop crop) _recognize;

  @override
  String get id => 'gated-ocr';

  @override
  bool get loaded => true;

  @override
  Future<void> load() async {}

  @override
  Future<void> unload() async {}

  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) async* {
    for (final crop in crops) {
      final text = await _recognize(crop);
      yield OcrLine(crop.bubbleId, text, 0.95, decoderSteps: 4);
    }
  }
}

class _GatedSavePrefRepository extends InMemoryLayerRepository {
  _GatedSavePrefRepository({required this.onSavePref});

  final Future<void> Function() onSavePref;

  @override
  Future<void> saveGalleryPref(GalleryTranslatePref pref) async {
    await onSavePref();
    await super.saveGalleryPref(pref);
  }
}

class _SlowEstimateProvider extends GoogleProvider {
  _SlowEstimateProvider({required this.onEstimate, required this.onTranslate});

  final Future<void> Function() onEstimate;
  final void Function() onTranslate;

  @override
  Future<double?> estimateCostCny(TranslatePageRequest req) async {
    await onEstimate();
    return 0.0;
  }

  @override
  Stream<TranslateChunk> translatePage(
    TranslatePageRequest req, {
    CancelToken? cancel,
  }) async* {
    onTranslate();
    req.onRequestDispatched?.call();
    for (final seg in req.segments) {
      yield TranslateChunk(seg.bubbleId, '慢估:${seg.text}');
    }
  }
}

class _RapidReorderHost extends FakeImageTranslateHost {
  _RapidReorderHost({
    required super.initialSettings,
    required this.firstReorderGate,
    required this.secondReorderGate,
  });

  final Completer<void> firstReorderGate;
  final Completer<void> secondReorderGate;
  int _reorderCalls = 0;

  @override
  Future<void> reorderSources(List<String> ids) async {
    final call = ++_reorderCalls;
    if (call == 1) {
      await firstReorderGate.future;
      await super.reorderSources(ids);
      return;
    }
    if (call == 2) {
      await secondReorderGate.future;
      await super.reorderSources(ids);
      return;
    }
    await super.reorderSources(ids);
  }
}

class _DelayedModelCheckBridge implements NativeTranslateBridge {
  _DelayedModelCheckBridge({
    required this.onModelCheck,
    required this.onTranslate,
  });

  final Future<void> Function() onModelCheck;
  final List<String> Function(List<String> texts) onTranslate;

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
    await onModelCheck();
    if (shouldDispatch?.call() == false) {
      throw const TranslateCancelled();
    }
    onRequestDispatched?.call();
    return onTranslate(texts);
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _GatedParallelProvider extends GoogleProvider {
  _GatedParallelProvider({required this.onTranslateEnter});

  final Future<void> Function(int ser) onTranslateEnter;

  @override
  Stream<TranslateChunk> translatePage(
    TranslatePageRequest req, {
    CancelToken? cancel,
  }) async* {
    req.onRequestDispatched?.call();
    await onTranslateEnter(req.ser);
    for (final seg in req.segments) {
      yield TranslateChunk(seg.bubbleId, '并行译:${req.ser}:${seg.text}');
    }
  }
}

class _SlowSecretStore implements SecretStore {
  _SlowSecretStore(this._values, {required this.onFirstRead});

  final Map<String, String> _values;
  final Future<void> Function() onFirstRead;
  var _firstDone = false;

  @override
  Future<String?> read(String key) async {
    if (!_firstDone) {
      _firstDone = true;
      await onFirstRead();
    }
    return _values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

class _RecordingSecretStore implements SecretStore {
  final Map<String, String> _values = {};
  final List<String> readKeys = [];

  @override
  Future<String?> read(String key) async {
    readKeys.add(key);
    return _values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

class _DynamicOcr implements MangaOcrEngine {
  _DynamicOcr(this._textFor);

  final String Function(OcrCrop crop) _textFor;

  @override
  String get id => 'dynamic-ocr';

  @override
  bool get loaded => true;

  @override
  Future<void> load() async {}

  @override
  Future<void> unload() async {}

  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) async* {
    for (final crop in crops) {
      yield OcrLine(crop.bubbleId, _textFor(crop), 0.95, decoderSteps: 4);
    }
  }
}

class _ToggleFailSettingsStore implements SettingsStore {
  ImageTranslateSettings _value = const ImageTranslateSettings();
  bool failNextSave = false;

  @override
  Future<ImageTranslateSettings> load() async => _value;

  @override
  Future<void> save(ImageTranslateSettings settings) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('disk-full');
    }
    _value = settings;
  }
}

class _RacingReorderHost extends FakeImageTranslateHost {
  _RacingReorderHost({required this.staleListCompleter});

  final Completer<void> staleListCompleter;
  bool holdNextListSources = false;
  bool failNextReorder = false;

  @override
  Future<List<SourceMenuEntry>> listSources() async {
    final snapshot = await super.listSources();
    if (holdNextListSources) {
      holdNextListSources = false;
      await staleListCompleter.future;
    }
    return snapshot;
  }

  @override
  Future<void> reorderSources(List<String> ids) async {
    if (failNextReorder) {
      failNextReorder = false;
      throw StateError('persist-failed');
    }
    await super.reorderSources(ids);
  }
}

class _ObservingTranslateScheduler extends TranslateScheduler {
  _ObservingTranslateScheduler({
    this.onRender,
    this.onRenderGate,
    this.onRenderComplete,
    this.onTranslate,
    this.onTranslateDone,
    this.onRequestDispatchedHook,
    this.onOutboundDispatchedHook,
    required super.lanes,
    required super.repository,
    required super.patchStore,
    required super.detector,
    required super.ocr,
    required super.layoutRunner,
  });

  final void Function(String imageKey, String resultKey)? onRender;
  final Future<void> Function(String imageKey, String resultKey)? onRenderGate;
  final void Function(String imageKey, String resultKey)? onRenderComplete;
  final void Function(String imageKey, int priority)? onTranslate;
  final void Function(String imageKey)? onTranslateDone;
  final void Function(String imageKey)? onRequestDispatchedHook;
  final void Function(String imageKey)? onOutboundDispatchedHook;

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
    onTranslate?.call(layer.imageKey, priority);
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
            onRequestDispatchedHook?.call(layer.imageKey);
            onRequestDispatched?.call();
          },
          onOutboundDispatched: () {
            onOutboundDispatchedHook?.call(layer.imageKey);
            onOutboundDispatched?.call();
          },
          onChunk: onChunk,
        )
        .whenComplete(() => onTranslateDone?.call(layer.imageKey));
  }

  @override
  Future<({bool committed, TranslationLayer layer, List<BubbleRender> renders})>
  renderLayer({
    required TranslationLayer layer,
    required ResultKey resultKey,
    required ImageTranslateSettings settings,
    required int priority,
    required String tag,
    bool isPrefetch = false,
    Uint8List? imageBytes,
    Uint8List? decodedRgba,
    Future<Uint8List> Function()? loadBytesIfNeeded,
  }) async {
    onRender?.call(layer.imageKey, resultKey);
    if (onRenderGate != null) {
      await onRenderGate!(layer.imageKey, resultKey);
    }
    try {
      return await super.renderLayer(
        layer: layer,
        resultKey: resultKey,
        settings: settings,
        priority: priority,
        tag: tag,
        isPrefetch: isPrefetch,
        imageBytes: imageBytes,
        decodedRgba: decodedRgba,
        loadBytesIfNeeded: loadBytesIfNeeded,
      );
    } finally {
      onRenderComplete?.call(layer.imageKey, resultKey);
    }
  }
}

class _GatedGetLayerRepository extends InMemoryLayerRepository {
  _GatedGetLayerRepository({required this.onGetLayer});

  final Future<void> Function(ImageKey imageKey) onGetLayer;

  @override
  Future<TranslationLayer?> getLayer(ImageKey imageKey) async {
    await onGetLayer(imageKey);
    return super.getLayer(imageKey);
  }
}

class _GatedPatchStore extends PatchStore {
  _GatedPatchStore(
    super.baseDir, {
    required this.onReadPatch,
    this.returnNullAfterGate = false,
  });

  final Future<void> Function() onReadPatch;
  final bool returnNullAfterGate;

  @override
  Future<Uint8List?> readPatchBytes(String patchFile) async {
    await onReadPatch();
    if (returnNullAfterGate) {
      return null;
    }
    return super.readPatchBytes(patchFile);
  }
}
