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
    List<String> texts,
  ) async => texts;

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
        final inactiveCupertinoItem = cupertinoChildren[2] as CupertinoMenuItem;
        expect(inactiveCupertinoItem.leading, isNull);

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
              isSwitch: false,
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
}

class _GatedParallelProvider extends GoogleProvider {
  _GatedParallelProvider({required this.onTranslateEnter});

  final Future<void> Function(int ser) onTranslateEnter;

  @override
  Stream<TranslateChunk> translatePage(
    TranslatePageRequest req, {
    CancelToken? cancel,
  }) async* {
    await onTranslateEnter(req.ser);
    for (final seg in req.segments) {
      yield TranslateChunk(seg.bubbleId, '并行译:${req.ser}:${seg.text}');
    }
  }
}
