import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' as dio;
import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/image_view/controller/view_state.dart';
import 'package:eros_fe/pages/image_view/reader_pagination.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_bridge.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_button.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_status_overlay.dart';
import 'package:eros_fe/pages/image_view/view/reader_chrome.dart';
import 'package:eros_fe/pages/image_view/view/reader_desktop.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/pages/setting/setting_items/selector_Item.dart';
import 'package:eros_fe/translate/engine/model_assets.dart';
import 'package:eros_fe/translate/layout/chamfer_field.dart';
import 'package:eros_fe/translate/layout/contour_typesetter.dart';
import 'package:eros_fe/translate/layout/layout_isolate.dart';
import 'package:eros_fe/translate/layout/layout_models.dart';
import 'package:eros_fe/translate/native/device_condition_probe.dart';
import 'package:eros_fe/translate/native/native_translate_bridge.dart';
import 'package:eros_fe/translate/providers/deepl_provider.dart';
import 'package:eros_fe/translate/providers/google_provider.dart';
import 'package:eros_fe/translate/providers/openai_compatible_provider.dart';
import 'package:eros_fe/translate/providers/provider_registry.dart';
import 'package:eros_fe/translate/scheduler/lane_pool.dart';
import 'package:eros_fe/translate/scheduler/translate_scheduler.dart';
import 'package:eros_fe/translate/service/image_translate_service.dart';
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

final Uint8List _kSamplePngBytes = () {
  final image = img.Image(width: 240, height: 320, numChannels: 4);
  img.fill(image, color: img.ColorRgba8(245, 245, 245, 255));
  return Uint8List.fromList(img.encodePng(image));
}();

class _RecordingDetector implements BubbleDetector {
  int detectCalls = 0;

  @override
  String get id => 'stub-det';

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
    return const DetectionResult(
      [
        DetectedBox(
          Rect.fromLTRB(0.18, 0.15, 0.82, 0.65),
          DetectedClass.bubble,
          0.95,
        ),
        DetectedBox(
          Rect.fromLTRB(0.24, 0.22, 0.76, 0.58),
          DetectedClass.textBubble,
          0.96,
        ),
      ],
      Duration(milliseconds: 2),
    );
  }
}

class _RecordingOcr implements MangaOcrEngine {
  int recognizeCalls = 0;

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
    recognizeCalls++;
    for (final crop in crops) {
      yield OcrLine(crop.bubbleId, '今日はいい天気ですね', 0.98);
    }
  }
}

class _RecordingBridge implements NativeTranslateBridge {
  final List<(String from, String to, List<String> texts)> calls = [];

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
    calls.add((from, to, List<String>.of(texts)));
    return [for (final t in texts) '[$to]$t'];
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _StubImages implements ReaderImageSource {
  _StubImages({this.gid = '46'});

  final String gid;

  @override
  int get fileCount => 3;

  @override
  List<int> groupOf(int ser) => [ser];

  @override
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel}) async =>
      TranslateImageRef(
        ser: ser,
        imageKey: 'eh:${gid.padLeft(5, '0')}${ser.toString().padLeft(5, '0')}',
        loadBytes: () async => _kSamplePngBytes,
        width: 240,
        height: 320,
      );
}

class _MockDioAdapter implements dio.HttpClientAdapter {
  _MockDioAdapter(this.handler);

  final dio.ResponseBody Function(dio.RequestOptions options) handler;
  final List<dio.RequestOptions> requests = [];

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _TestReader extends ViewExtController {
  _TestReader(ViewExtState state) : super(state: state);

  @override
  Future<void> initFuture(int ser) async {}

  @override
  Future<GalleryImage?> fetchImage(
    int ser, {
    bool changeSource = false,
    bool refresh = false,
  }) async => null;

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

class _TestSettings extends EhSettingService {
  _TestSettings() {
    viewMode.value = ViewMode.rightToLeft;
    liquidGlass = true;
    preloadImage.value = 3;
  }

  @override
  bool get liquidGlassMaterial => false;

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _TestState extends Fake implements ViewExtState {
  _TestState(this.ehSettingService);

  @override
  final EhSettingService ehSettingService;
  @override
  final int fileCount = 8;
  @override
  String? gid = '4601';
  @override
  GalleryPageState? pageState;
  @override
  Map<int, GalleryImage>? get imageMap => const <int, GalleryImage>{};
  @override
  LoadFrom loadFrom = LoadFrom.gallery;
  @override
  ViewColumnMode columnMode = ViewColumnMode.single;
  @override
  bool showThumbList = false;
  @override
  bool showBar = true;
  @override
  bool autoRead = false;
  @override
  int currentItemIndex = 0;
  @override
  double sliderValue = 0;
  @override
  ViewMode get viewMode => ehSettingService.viewMode.value;
  @override
  ReaderPagination get pagination =>
      ReaderPagination(mode: columnMode, imageCount: fileCount);
}

({
  ImageTranslateService service,
  _RecordingDetector detector,
  _RecordingOcr ocr,
  _RecordingBridge bridge,
  InMemoryLayerRepository repo,
  Directory tempDir,
})
_createServiceSync({
  ImageTranslateSettings initialSettings = const ImageTranslateSettings(),
  bool requireModelsReadyOnDevice = false,
}) {
  final tempDir = Directory.systemTemp.createTempSync('issue46_test_');
  final repo = InMemoryLayerRepository();
  final patchStore = PatchStore('${tempDir.path}/patches');
  final secrets = InMemorySecretStore();
  final condition = FakeDeviceConditionProbe();
  final detector = _RecordingDetector();
  final ocr = _RecordingOcr();
  final bridge = _RecordingBridge();
  final modelAssets = ModelAssetsManager(
    modelsDir: '${tempDir.path}/models',
    specs: const [],
  );
  final registry = ProviderRegistry(
    nativeBridge: bridge,
    secretStore: secrets,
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
    settingsStore: InMemorySettingsStore(initialSettings),
    secretStore: secrets,
    repository: repo,
    patchStore: patchStore,
    modelAssets: modelAssets,
    nativeBridge: bridge,
    deviceCondition: condition,
    registry: registry,
    scheduler: scheduler,
    initialSettings: initialSettings,
    requireModelsReadyOnDevice: requireModelsReadyOnDevice,
  );
  addTearDown(() async {
    await service.dispose();
    condition.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });
  return (
    service: service,
    detector: detector,
    ocr: ocr,
    bridge: bridge,
    repo: repo,
    tempDir: tempDir,
  );
}

Future<
  ({
    ImageTranslateService service,
    _RecordingDetector detector,
    _RecordingOcr ocr,
    _RecordingBridge bridge,
    InMemoryLayerRepository repo,
    Directory tempDir,
  })
>
_createService({
  ImageTranslateSettings initialSettings = const ImageTranslateSettings(),
  bool requireModelsReadyOnDevice = false,
}) async => _createServiceSync(
  initialSettings: initialSettings,
  requireModelsReadyOnDevice: requireModelsReadyOnDevice,
);

Widget _wrapWidget(
  Widget child, {
  Size size = const Size(412, 874),
  Locale locale = const Locale('zh', 'CN'),
}) {
  return GetCupertinoApp(
    locale: locale,
    supportedLocales: L10n.delegate.supportedLocales,
    localizationsDelegates: const [
      L10n.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    home: MediaQuery(
      data: MediaQueryData(size: size),
      child: AdaptiveEnvironmentScope(
        snapshot: AdaptiveEnvironmentSnapshot(size: size),
        child: CupertinoPageScaffold(
          child: Align(alignment: Alignment.bottomCenter, child: child),
        ),
      ),
    ),
  );
}

void main() {
  tearDown(() {
    PlatformCapabilities.debugHostPlatformOverride = null;
    Get.reset();
  });

  group('Issue #46 Part 1: showButton == false visibility & full-chain guards', () {
    test(
      'shouldShowButton strictly returns false when showButton is false for every gallery language',
      () async {
        final env = await _createService(
          initialSettings: const ImageTranslateSettings(
            showButton: false,
            targetLang: 'zh-Hans',
          ),
        );

        for (final lang in const <String?>[
          null,
          '',
          'japanese',
          'english',
          'korean',
          'language:korean',
          'chinese',
          'zh-Hans',
        ]) {
          expect(
            env.service.shouldShowButton(galleryLanguage: lang),
            isFalse,
            reason: 'showButton=false must hide button for galleryLanguage=$lang',
          );
        }

        await env.service.updateSettings((s) => s.copyWith(targetLang: 'ko'));
        expect(
          env.service.shouldShowButton(galleryLanguage: 'japanese'),
          isFalse,
        );

        await env.service.updateSettings((s) => s.copyWith(showButton: true));
        expect(
          env.service.shouldShowButton(galleryLanguage: 'japanese'),
          isTrue,
        );
        expect(
          env.service.shouldShowButton(galleryLanguage: 'korean'),
          isTrue,
        );
      },
    );

    test(
      'showButton == false blocks prewarmGallery, autoWhenNotChinese, remembered gallery pref, model download prompt, and manual triggers',
      () async {
        final env = await _createService(
          initialSettings: const ImageTranslateSettings(
            showButton: false,
            onOpen: OpenGalleryBehavior.autoWhenNotChinese,
            targetLang: 'zh-Hans',
          ),
          requireModelsReadyOnDevice: true,
        );

        // Seed remembered enabled pref to verify showButton=false overrides it too.
        await env.repo.saveGalleryPref(
          GalleryTranslatePref(
            gid: '460',
            enabled: true,
            sourceId: 'system',
            updatedAt: DateTime.now().toUtc(),
          ),
        );

        // 1. Prewarm must be a complete no-op.
        await env.service.prewarmGallery(
          GalleryPrewarmRequest(
            gid: '460',
            galleryLanguage: 'japanese',
            firstImage: TranslateImageRef(
              ser: 1,
              imageKey: 'eh:4600000001',
              loadBytes: () async => _kSamplePngBytes,
            ),
          ),
        );
        expect(env.detector.detectCalls, 0);
        expect(env.ocr.recognizeCalls, 0);
        expect(env.bridge.calls, isEmpty);

        // 2. Opening reader must keep available=false, enabled=false, notice=null.
        final controller = env.service.createReaderController(
          ReaderTranslateSession(
            gid: '460',
            galleryLanguage: 'japanese',
            images: _StubImages(gid: '460'),
          ),
        );
        addTearDown(controller.dispose);
        await Future<void>.delayed(const Duration(milliseconds: 60));

        expect(controller.snapshot.value.available, isFalse);
        expect(controller.snapshot.value.enabled, isFalse);
        expect(controller.snapshot.value.notice, isNull);
        expect(env.detector.detectCalls, 0);
        expect(env.bridge.calls, isEmpty);

        // 3. Manual triggers (toggle, setEnabled, retranslatePage/Gallery) are blocked.
        await controller.toggle();
        await controller.setEnabled(true);
        await controller.retranslatePage(1);
        await controller.retranslateGallery(confirmed: true);
        await Future<void>.delayed(const Duration(milliseconds: 40));

        expect(controller.snapshot.value.enabled, isFalse);
        expect(controller.snapshot.value.notice, isNull);
        expect(env.detector.detectCalls, 0);
        expect(env.bridge.calls, isEmpty);
      },
    );

    test(
      'toggling showButton dynamically at runtime updates snapshot.available, disables active translation, and blocks shortcut',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final env = await _createService(
          initialSettings: const ImageTranslateSettings(
            showButton: true,
            onOpen: OpenGalleryBehavior.alwaysOriginal,
          ),
          requireModelsReadyOnDevice: false,
        );

        final controller = env.service.createReaderController(
          ReaderTranslateSession(
            gid: '461',
            galleryLanguage: 'japanese',
            images: _StubImages(gid: '461'),
          ),
        );
        final bridge = ReaderTranslateBridge(
          host: env.service,
          controller: controller,
        );
        addTearDown(bridge.dispose);

        final events = <ReaderTranslateEvent>[];
        final sub = controller.events.listen(events.add);
        addTearDown(sub.cancel);

        expect(controller.snapshot.value.available, isTrue);

        // Enable via shortcut -> runs translation.
        await bridge.toggleFromShortcut();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(controller.snapshot.value.enabled, isTrue);

        // Disable showButton in settings while reader is open.
        await env.service.updateSettings((s) => s.copyWith(showButton: false));
        await Future<void>.delayed(Duration.zero);
        expect(controller.snapshot.value.available, isFalse);
        expect(controller.snapshot.value.enabled, isFalse);
        expect(controller.snapshot.value.notice, isNull);
        expect(
          events.whereType<TranslateToggled>().last.enabled,
          isFalse,
        );

        // Shortcut must do nothing while showButton == false.
        await bridge.toggleFromShortcut();
        expect(controller.snapshot.value.enabled, isFalse);

        // Re-enabling showButton makes the button and shortcut available again.
        await env.service.updateSettings((s) => s.copyWith(showButton: true));
        expect(controller.snapshot.value.available, isTrue);

        await bridge.toggleFromShortcut();
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(controller.snapshot.value.enabled, isTrue);
      },
    );

    testWidgets(
      'ReaderDock, ReaderGlassBottomBar, ReaderDesktopBottomBar, and ReaderTranslateStatusOverlay react live to showButton changes',
      (tester) async {
        final env = _createServiceSync(
          initialSettings: const ImageTranslateSettings(
            showButton: false,
            onOpen: OpenGalleryBehavior.autoWhenNotChinese,
          ),
          requireModelsReadyOnDevice: false,
        );

        Get.testMode = true;
        Get.put<LocaleService>(LocaleService());
        final settings = Get.put<EhSettingService>(_TestSettings());
        Get.put<ImageTranslateHost>(env.service);
        final reader = _TestReader(_TestState(settings));
        Get.put<ViewExtController>(reader);
        reader.initImageTranslate();
        addTearDown(() {
          reader.translateBridge?.dispose();
          reader.translateBridge = null;
        });

        // 1. iOS ReaderDock with showButton=false: button hidden immediately.
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        await tester.pumpWidget(
          _wrapWidget(
            const Stack(
              children: [
                Align(alignment: Alignment.bottomCenter, child: ReaderDock()),
                ReaderTranslateStatusOverlay(),
              ],
            ),
            size: const Size(800, 900),
          ),
        );
        await tester.pump();
        expect(find.byType(ReaderTranslateButton), findsNothing);

        // Toggle showButton -> true at runtime: button appears immediately!
        await env.service.updateSettings((s) => s.copyWith(showButton: true));
        await tester.pump();
        expect(find.byType(ReaderTranslateButton), findsOneWidget);

        // Toggle showButton -> false again: button disappears immediately!
        await env.service.updateSettings((s) => s.copyWith(showButton: false));
        await tester.pump();
        expect(find.byType(ReaderTranslateButton), findsNothing);

        // 2. Android ReaderGlassBottomBar reacts to showButton too.
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.android;
        await tester.pumpWidget(
          _wrapWidget(
            const ReaderGlassBottomBar(),
            size: const Size(412, 914),
          ),
        );
        await tester.pump();
        expect(find.byType(ReaderTranslateButton), findsNothing);

        await env.service.updateSettings((s) => s.copyWith(showButton: true));
        await tester.pump();
        expect(find.byType(ReaderTranslateButton), findsOneWidget);

        // 3. Desktop ReaderDesktopBottomBar reacts to showButton too.
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.macOS;
        await tester.pumpWidget(
          _wrapWidget(
            const SizedBox(
              width: 720,
              child: ReaderDesktopBottomBar(glass: true),
            ),
            size: const Size(1280, 800),
          ),
        );
        await tester.pump();
        expect(find.byType(ReaderTranslateButton), findsOneWidget);

        await env.service.updateSettings((s) => s.copyWith(showButton: false));
        await tester.pump();
        expect(find.byType(ReaderTranslateButton), findsNothing);
      },
    );
  });

  group('Issue #46 Part 2: Korean (ko / 한국어) end-to-end support', () {
    test('normalizeTranslateLanguageTag and matchesTranslateTargetLanguage handle Korean variants', () {
      for (final raw in const <String>[
        'ko',
        'KO',
        'ko-KR',
        'ko_KR',
        'kr',
        'kor',
        'korean',
        'Korean',
        'Korean TR',
        'language:korean',
        'language:ko',
        '한국어',
        '韩语',
        '韓語',
        '韩文',
        '韓文',
      ]) {
        expect(
          normalizeTranslateLanguageTag(raw),
          'ko',
          reason: 'Expected "$raw" to normalize to "ko"',
        );
        expect(
          matchesTranslateTargetLanguage(raw, 'ko'),
          isTrue,
          reason: 'Expected "$raw" to match targetLang "ko"',
        );
      }

      for (final nonKorean in const <String?>[
        null,
        '',
        'N/A',
        'japanese',
        'ja',
        'english',
        'en',
        'chinese',
        'zh-Hans',
        'zh-Hant',
        'language:japanese',
      ]) {
        expect(
          matchesTranslateTargetLanguage(nonKorean, 'ko'),
          isFalse,
          reason: 'Expected "$nonKorean" NOT to match targetLang "ko"',
        );
      }
    });

    test(
      'autoWhenNotChinese and prewarmGallery respect targetLang == ko (skip Korean galleries, translate Japanese/English/Chinese)',
      () async {
        final env = await _createService(
          initialSettings: const ImageTranslateSettings(
            showButton: true,
            targetLang: 'ko',
            onOpen: OpenGalleryBehavior.autoWhenNotChinese,
          ),
          requireModelsReadyOnDevice: false,
        );

        // 1. Korean gallery must NOT prewarm or auto-translate when targetLang == ko.
        await env.service.prewarmGallery(
          GalleryPrewarmRequest(
            gid: 'ko-1',
            galleryLanguage: 'language:korean',
            firstImage: TranslateImageRef(
              ser: 1,
              imageKey: 'eh:000000ko01',
              loadBytes: () async => _kSamplePngBytes,
            ),
          ),
        );
        expect(env.detector.detectCalls, 0);
        expect(env.bridge.calls, isEmpty);

        final koController = env.service.createReaderController(
          ReaderTranslateSession(
            gid: 'ko-1',
            galleryLanguage: 'ko-KR',
            images: _StubImages(gid: 'ko1'),
          ),
        );
        addTearDown(koController.dispose);
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(koController.snapshot.value.enabled, isFalse);
        expect(env.bridge.calls, isEmpty);

        // 2. Chinese gallery MUST auto-translate into Korean when targetLang == ko!
        final zhController = env.service.createReaderController(
          ReaderTranslateSession(
            gid: 'zh-to-ko',
            galleryLanguage: 'chinese',
            images: _StubImages(gid: 'zh1'),
          ),
        );
        addTearDown(zhController.dispose);
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(zhController.snapshot.value.enabled, isTrue);
        expect(env.bridge.calls, isNotEmpty);
        expect(env.bridge.calls.last.$2, 'ko');

        // 3. Japanese gallery prewarm translates into 'ko'.
        await env.service.prewarmGallery(
          GalleryPrewarmRequest(
            gid: 'ja-to-ko',
            galleryLanguage: 'japanese',
            firstImage: TranslateImageRef(
              ser: 1,
              imageKey: 'eh:000000ja01',
              loadBytes: () async => _kSamplePngBytes,
            ),
          ),
        );
        expect(
          env.bridge.calls.any((c) => c.$1 == 'ja' && c.$2 == 'ko'),
          isTrue,
        );
      },
    );

    test(
      'all providers (Apple NativeBridge, Google, DeepL, BiliIndex, OpenAI-compatible) support targetLang == ko',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();

        // 1. PlatformNativeTranslateBridge (Apple channel) forwards normalized 'ko'.
        final nativeCalls = <MethodCall>[];
        const channel = MethodChannel(PlatformNativeTranslateBridge.channelName);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              nativeCalls.add(call);
              return switch (call.method) {
                'isSupported' => true,
                'availability' => <String, Object?>{'status': 'ready'},
                'requestLanguagePack' => true,
                'translateBatch' => <String>['안녕하세요'],
                _ => null,
              };
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final appleBridge = PlatformNativeTranslateBridge(
          isAndroidOverride: false,
          isAppleOverride: true,
          isWindowsOverride: false,
        );
        final avail = await appleBridge.availability('ja', 'ko-KR');
        expect(avail.status, TranslateAvailabilityStatus.ready);
        await appleBridge.requestLanguagePack('ja', 'ko');
        final translated = await appleBridge.translateBatch('ja', 'ko', const [
          'こんにちは',
        ]);
        expect(translated, const ['안녕하세요']);
        for (final call in nativeCalls) {
          final args = call.arguments as Map<Object?, Object?>;
          expect(args['from'], 'ja');
          expect(args['to'], 'ko');
        }

        // 2. GoogleProvider maps 'ko' / 'ko-KR' / 'korean' -> 'ko'.
        expect(GoogleProvider.mapGoogleCode('ko', allowAuto: false), 'ko');
        expect(GoogleProvider.mapGoogleCode('ko-KR', allowAuto: false), 'ko');
        expect(GoogleProvider.mapGoogleCode('korean', allowAuto: true), 'ko');
        String? googleTo;
        final google = GoogleProvider(
          translateFn: (text, {required from, required to}) async {
            googleTo = to;
            return '오늘 날씨 좋네요';
          },
        );
        final googleChunks = await google
            .translatePage(
              const TranslatePageRequest(
                gid: '1',
                ser: 1,
                from: 'ja',
                to: 'ko',
                segments: [SourceSegment('b0', '今日はいい天気', BubbleKind.dialogue)],
              ),
            )
            .toList();
        expect(googleTo, 'ko');
        expect(googleChunks.single.text, '오늘 날씨 좋네요');

        // 3. DeepLProvider maps 'ko' & 'ko-KR' -> 'KO' (never 'KO-KR').
        final secrets = InMemorySecretStore();
        await secrets.write('k:dl', 'deepl-secret');
        final deeplAdapter = _MockDioAdapter(
          (_) => dio.ResponseBody.fromString(
            jsonEncode({
              'translations': [
                {'text': '안녕하세요'},
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );
        final deepl = DeepLProvider(
          config: TranslateSourceConfig(
            id: 'custom:dl',
            kind: TranslateSourceKind.deepl,
            displayName: 'DeepL',
            builtin: false,
            cost: TranslateCostTier.paid,
            endpoint: Uri.https('api-free.deepl.com'),
            secretRef: 'k:dl',
          ),
          secretStore: secrets,
          httpClient: dio.Dio()..httpClientAdapter = deeplAdapter,
        );
        await deepl
            .translatePage(
              const TranslatePageRequest(
                gid: '1',
                ser: 1,
                from: 'ja',
                to: 'ko-KR',
                segments: [SourceSegment('b0', 'こんにちは', BubbleKind.dialogue)],
              ),
            )
            .toList();
        final deeplBody =
            deeplAdapter.requests.single.data as Map<String, Object?>;
        expect(deeplBody['source_lang'], 'JA');
        expect(deeplBody['target_lang'], 'KO');

        // 4. BiliIndexProvider maps 'ko' -> '韩语' in prompts & resultKey.
        expect(BiliIndexProvider.languageDisplayName('ko'), '韩语');
        expect(BiliIndexProvider.languageDisplayName('ko-KR'), '韩语');
        final biliBatch = BiliIndexProvider.buildBatchPrompt(
          segments: const [
            SourceSegment('b0', 'おはよう', BubbleKind.dialogue),
            SourceSegment('b1', 'またね', BubbleKind.dialogue),
          ],
          from: 'ja',
          to: 'ko',
        );
        expect(biliBatch, contains('翻译成韩语'));
        final biliSingle = BiliIndexProvider.buildSinglePrompt(
          text: 'おはよう',
          from: 'ja',
          to: 'ko',
        );
        expect(biliSingle, contains('翻译成韩语'));
        expect(BiliIndexProvider().resultKeyFor('ko'), endsWith(':ko'));

        // 5. OpenAiCompatibleProvider explicitly names Korean (ko) in system prompt.
        expect(
          OpenAiCompatibleProvider.describeLanguageForPrompt('ko'),
          'Korean (ko)',
        );
        final sysPrompt = OpenAiCompatibleProvider.buildSystemPrompt(
          from: 'ja',
          to: 'ko',
          context: const [],
        );
        expect(sysPrompt, contains('Japanese (ja)'));
        expect(sysPrompt, contains('Korean (ko)'));
        expect(sysPrompt, isNot(contains('Chinese')));
        expect(sysPrompt, isNot(contains('English')));

        await secrets.write('k:oa', 'sk-test');
        final oaAdapter = _MockDioAdapter(
          (_) => dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '{"b0": "안녕하세요"}'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );
        final oa = OpenAiCompatibleProvider(
          config: TranslateSourceConfig(
            id: 'custom:oa',
            kind: TranslateSourceKind.openAiCompatible,
            displayName: 'OpenAI',
            builtin: false,
            cost: TranslateCostTier.paid,
            endpoint: Uri.https('api.example.test', '/v1'),
            model: 'gpt-4o-mini',
            secretRef: 'k:oa',
          ),
          secretStore: secrets,
          httpClient: dio.Dio()..httpClientAdapter = oaAdapter,
        );
        final oaChunks = await oa
            .translatePage(
              const TranslatePageRequest(
                gid: '1',
                ser: 1,
                from: 'ja',
                to: 'ko',
                segments: [SourceSegment('b0', 'こんにちは', BubbleKind.dialogue)],
              ),
            )
            .toList();
        expect(oaChunks.single.text, '안녕하세요');
        final oaData = oaAdapter.requests.single.data as Map<String, Object?>;
        final messages = oaData['messages'] as List<Object?>;
        final sysMsg = messages.first as Map<String, Object?>;
        expect(sysMsg['content'], contains('Korean (ko)'));
      },
    );

    testWidgets(
      'ImageTranslateSettingPage offers ko (한국어), checks ja->ko language pack, and refreshes preview',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        final checkedPacks = <(String, String)>[];
        final host = _TrackingLanguagePackHost(
          onLanguagePack: (from, to) => checkedPacks.add((from, to)),
        );
        addTearDown(host.dispose);

        await tester.pumpWidget(
          _wrapWidget(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pumpAndSettle();

        final selectors = tester
            .widgetList<SelectorCupertinoListTile<String>>(
              find.byType(SelectorCupertinoListTile<String>),
            )
            .toList();
        final targetLangTile = selectors.firstWhere(
          (tile) => tile.actionMap.containsKey('zh-Hans'),
        );
        expect(targetLangTile.actionMap['ko'], '한국어');

        final previewCallsBefore = host.calls
            .where((c) => c.$1 == 'renderPreview')
            .length;
        targetLangTile.onValueChanged?.call('ko');
        await tester.pumpAndSettle();

        expect(host.settings.value.targetLang, 'ko');
        expect(checkedPacks, contains(('ja', 'ko')));

        // Scroll to preview card so it mounts/updates and triggers renderPreview.
        final previewFinder = find.byKey(
          const ValueKey<String>('image-translate-preview-card'),
        );
        await tester.scrollUntilVisible(previewFinder, 200);
        await tester.pumpAndSettle();
        final previewCallsAfter = host.calls
            .where((c) => c.$1 == 'renderPreview')
            .length;
        expect(previewCallsAfter, greaterThan(previewCallsBefore));
      },
    );

    test(
      'ImageTranslateService.renderPreview renders Korean sample text horizontally when targetLang == ko',
      () async {
        final env = await _createService(
          initialSettings: const ImageTranslateSettings(
            targetLang: 'ko',
            horizontal: HorizontalTextPolicy.followSource,
          ),
        );
        final preview = await env.service.renderPreview(
          fontFamily: 'system',
          sourceId: 'google',
        );
        expect(preview.bubbles, hasLength(2));
        expect(preview.bubbles[0].text, contains('오늘'));
        expect(preview.bubbles[0].resultKey, endsWith(':ko'));
        expect(preview.bubbles[0].glyphs, isNotEmpty);

        // First bubble (vertical Japanese source) should lay out horizontally for Korean!
        final yBuckets = preview.bubbles[0].glyphs
            .map((g) => (g.center.dy * 100).round())
            .toSet();
        // Horizontal multi-char rows have far fewer distinct Y buckets than total glyphs.
        expect(yBuckets.length, lessThan(preview.bubbles[0].glyphs.length));
      },
    );

    test(
      'ContourTypesetter defaults Korean to horizontal, preserves punctuation/spaces, wraps cleanly at word boundaries, and never drops characters',
      () {
        const analyzer = BubbleRoiAnalyzer();
        const typesetter = ContourTypesetter();

        // 1. Punctuation & ellipsis normalization for Korean.
        expect(
          ContourTypesetter.normalizeMangaText('잠깐... 오늘, 날씨 좋아?!'),
          '잠깐… 오늘, 날씨 좋아?!',
        );

        // 2. Orientation resolution: Korean defaults to horizontal under followSource,
        //    but respects explicit alwaysVertical.
        expect(
          typesetter.resolveOrientation(
            TextOrientation.vertical,
            HorizontalTextPolicy.followSource,
            translatedText: '오늘 날씨 정말 좋네!',
          ),
          TextOrientation.horizontal,
        );
        expect(
          typesetter.resolveOrientation(
            TextOrientation.vertical,
            HorizontalTextPolicy.alwaysVertical,
            translatedText: '오늘 날씨 정말 좋네!',
          ),
          TextOrientation.vertical,
        );
        // Chinese still follows vertical source under followSource.
        expect(
          typesetter.resolveOrientation(
            TextOrientation.vertical,
            HorizontalTextPolicy.followSource,
            translatedText: '今天天气真不错！',
          ),
          TextOrientation.vertical,
        );

        // 3. LayoutIsolateRunner with vertical source + Korean translation -> horizontal.
        const box = Rect.fromLTRB(0.18, 0.16, 0.82, 0.56);
        const text = '오늘 날씨 정말 좋네! 같이 만화 사러 갈래?';
        final outputs = LayoutIsolateRunner.computePageLayoutSync(
          const PageLayoutInput(
            imageWidth: 800,
            imageHeight: 1200,
            horizontalPolicy: HorizontalTextPolicy.followSource,
            generatePatches: false,
            bubbles: [
              BubbleLayoutInput(
                bubbleId: 'ko-0',
                order: 0,
                kind: BubbleKind.dialogue,
                textBox: box,
                bubbleBox: box,
                orientation: TextOrientation.vertical,
                sourceText: '今日はいい天気だね！一緒に漫画を買いに行かない？',
                translatedText: text,
              ),
            ],
          ),
        );
        expect(outputs, hasLength(1));
        final glyphs = outputs.single.glyphs;
        final expectedNoSpace = text.replaceAll(' ', '');
        expect(glyphs.map((g) => g.char).join(), expectedNoSpace);

        // Group glyphs by row (center.dy).
        final rows = <int, List<GlyphPlacement>>{};
        for (final g in glyphs) {
          final rowKey = (g.center.dy * 1000).round();
          rows.putIfAbsent(rowKey, () => []).add(g);
        }
        final sortedRowKeys = rows.keys.toList()..sort();
        expect(sortedRowKeys.length, greaterThanOrEqualTo(2));

        // Verify every word stays unbroken within a single row and no row starts
        // with forbidden punctuation.
        final rowStrings = <String>[];
        var sawWordGapLargerThanIntraWord = false;
        for (final rk in sortedRowKeys) {
          final row = rows[rk]!
            ..sort((a, b) => a.center.dx.compareTo(b.center.dx));
          expect(
            ContourTypesetter.lineStartForbidden.contains(row.first.char),
            isFalse,
            reason: 'Row must not start with forbidden punctuation',
          );
          final joined = row.map((g) => g.char).join();
          rowStrings.add(joined);

          // Check spacing between consecutive glyphs in multi-word rows.
          if (row.length >= 4) {
            final gaps = <double>[
              for (var i = 1; i < row.length; i++)
                row[i].center.dx - row[i - 1].center.dx,
            ];
            final minGap = gaps.reduce((a, b) => a < b ? a : b);
            final maxGap = gaps.reduce((a, b) => a > b ? a : b);
            if (maxGap > minGap * 1.25) {
              sawWordGapLargerThanIntraWord = true;
            }
          }
        }
        expect(sawWordGapLargerThanIntraWord, isTrue);

        // Every single space-separated word must appear intact in some row!
        for (final word in text.split(' ')) {
          expect(
            rowStrings.any((rowStr) => rowStr.contains(word)),
            isTrue,
            reason:
                'Korean word "$word" was split across rows: ${rowStrings.join(' / ')}',
          );
        }

        // 0 out-of-bounds glyphs.
        final field = analyzer.buildSyntheticContour(
          textBox: box,
          bubbleBox: box,
          imageWidth: 800,
          imageHeight: 1200,
        );
        const aspect = 800 / 1200;
        for (final g in glyphs) {
          final halfW = (g.fontSize / aspect) * 0.48;
          final halfH = g.fontSize * 0.48;
          expect(g.center.dx - halfW, greaterThanOrEqualTo(box.left - 1e-3));
          expect(g.center.dx + halfW, lessThanOrEqualTo(box.right + 1e-3));
          expect(g.center.dy - halfH, greaterThanOrEqualTo(box.top - 1e-3));
          expect(g.center.dy + halfH, lessThanOrEqualTo(box.bottom + 1e-3));
          expect(
            field.distanceAtNorm(g.center.dx, g.center.dy),
            greaterThan(0),
          );
        }

        // 4. Extreme dense Korean text in tiny bubble: zero dropped non-space chars.
        const tinyBox = Rect.fromLTRB(0.42, 0.42, 0.56, 0.54);
        const denseKo =
            '이것은 아주 작은 말풍선 안에서 긴 한국어 대사가 절대 한 글자도 잘리지 않고 모두 들어가는지 확인하는 테스트 문장입니다!';
        final tinyField = analyzer.buildSyntheticContour(
          textBox: tinyBox,
          bubbleBox: tinyBox,
          imageWidth: 800,
          imageHeight: 1200,
        );
        final denseRes = typesetter.typeset(
          text: denseKo,
          textBox: tinyBox,
          bubbleBox: tinyBox,
          field: tinyField,
          orientation: TextOrientation.horizontal,
          imageWidth: 800,
          imageHeight: 1200,
        );
        expect(
          denseRes.glyphs.map((g) => g.char).join(),
          denseKo.replaceAll(' ', ''),
        );
        for (final g in denseRes.glyphs) {
          expect(g.center.dx, greaterThanOrEqualTo(tinyBox.left - 1e-3));
          expect(g.center.dx, lessThanOrEqualTo(tinyBox.right + 1e-3));
          expect(g.center.dy, greaterThanOrEqualTo(tinyBox.top - 1e-3));
          expect(g.center.dy, lessThanOrEqualTo(tinyBox.bottom + 1e-3));
        }
      },
    );

    test(
      'P2-01: mixed Korean + wide Latin (W/M) horizontal spacing avoids overlap',
      () {
        expect(
          ContourTypesetter.horizontalWidthFactorFor('W'),
          greaterThanOrEqualTo(0.90),
        );
        expect(
          ContourTypesetter.horizontalWidthFactorFor('M'),
          greaterThanOrEqualTo(0.90),
        );
        expect(
          ContourTypesetter.horizontalWidthFactorFor('W'),
          greaterThan(ContourTypesetter.horizontalWidthFactorFor('a')),
        );
        expect(
          ContourTypesetter.horizontalWidthFactorFor('a'),
          greaterThan(ContourTypesetter.horizontalWidthFactorFor('i')),
        );

        const analyzer = BubbleRoiAnalyzer();
        const typesetter = ContourTypesetter();
        const box = Rect.fromLTRB(0.15, 0.20, 0.85, 0.65);
        const imageWidth = 800;
        const imageHeight = 1200;
        const aspect = imageWidth / imageHeight;
        final field = analyzer.buildSyntheticContour(
          textBox: box,
          bubbleBox: box,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
        );

        for (final sample in const <String>['WWW', 'MMMM', '와 WWW 대박!']) {
          final res = typesetter.typeset(
            text: sample,
            textBox: box,
            bubbleBox: box,
            field: field,
            orientation: TextOrientation.horizontal,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
          );
          expect(
            res.glyphs.map((g) => g.char).join(),
            sample.replaceAll(' ', ''),
          );

          // Group by row and verify every adjacent W/M pair has >= 0.92 * glyphW gap.
          final rows = <int, List<GlyphPlacement>>{};
          for (final g in res.glyphs) {
            final rk = (g.center.dy * 1000).round();
            rows.putIfAbsent(rk, () => []).add(g);
          }
          for (final row in rows.values) {
            row.sort((a, b) => a.center.dx.compareTo(b.center.dx));
            for (var i = 1; i < row.length; i++) {
              final prev = row[i - 1];
              final curr = row[i];
              final glyphW = curr.fontSize / aspect;
              if ((prev.char == 'W' && curr.char == 'W') ||
                  (prev.char == 'M' && curr.char == 'M')) {
                expect(
                  curr.center.dx - prev.center.dx,
                  greaterThanOrEqualTo(glyphW * 0.92),
                  reason: 'Adjacent wide "${prev.char}${curr.char}" overlapped in "$sample"',
                );
              }
            }
          }
          for (final g in res.glyphs) {
            final halfW = (g.fontSize / aspect) * 0.48;
            final halfH = g.fontSize * 0.48;
            expect(g.center.dx - halfW, greaterThanOrEqualTo(box.left - 1e-3));
            expect(g.center.dx + halfW, lessThanOrEqualTo(box.right + 1e-3));
            expect(g.center.dy - halfH, greaterThanOrEqualTo(box.top - 1e-3));
            expect(g.center.dy + halfH, lessThanOrEqualTo(box.bottom + 1e-3));
          }
        }
      },
    );
  });

  group('Issue #46 Review Fixes: P1-01 & P1-02 async race guards', () {
    test(
      'P1-01: turning off showButton while prewarmGallery awaits getGalleryPref prevents scheduling prewarmPage1',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('issue46_p101_');
        final getPrefEntered = Completer<void>();
        final getPrefGate = Completer<void>();
        final repo = _GatedPrefRepository(
          onGetPref: () async {
            if (!getPrefEntered.isCompleted) {
              getPrefEntered.complete();
            }
            await getPrefGate.future;
          },
        );
        final detector = _RecordingDetector();
        final ocr = _RecordingOcr();
        final bridge = _RecordingBridge();
        final condition = FakeDeviceConditionProbe();
        final service = ImageTranslateService(
          settingsStore: InMemorySettingsStore(
            const ImageTranslateSettings(
              showButton: true,
              onOpen: OpenGalleryBehavior.autoWhenNotChinese,
            ),
          ),
          secretStore: InMemorySecretStore(),
          repository: repo,
          patchStore: PatchStore('${tempDir.path}/patches'),
          modelAssets: ModelAssetsManager(
            modelsDir: '${tempDir.path}/models',
            specs: const [],
          ),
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
            patchStore: PatchStore('${tempDir.path}/patches'),
            detector: detector,
            ocr: ocr,
            layoutRunner: const LayoutIsolateRunner(useIsolate: false),
          ),
          initialSettings: const ImageTranslateSettings(
            showButton: true,
            onOpen: OpenGalleryBehavior.autoWhenNotChinese,
          ),
          requireModelsReadyOnDevice: false,
        );
        addTearDown(() async {
          await service.dispose();
          condition.dispose();
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final prewarmFuture = service.prewarmGallery(
          GalleryPrewarmRequest(
            gid: 'p101',
            galleryLanguage: 'japanese',
            firstImage: TranslateImageRef(
              ser: 1,
              imageKey: 'eh:p101000001',
              loadBytes: () async => _kSamplePngBytes,
            ),
          ),
        );
        await getPrefEntered.future;

        // Disable showButton while prewarmGallery is suspended on getGalleryPref.
        await service.updateSettings((s) => s.copyWith(showButton: false));
        // Even toggling back ON should not revive the invalidated prewarm call.
        await service.updateSettings((s) => s.copyWith(showButton: true));

        getPrefGate.complete();
        await prewarmFuture;

        expect(detector.detectCalls, 0);
        expect(ocr.recognizeCalls, 0);
        expect(bridge.calls, isEmpty);
      },
    );

    test(
      'P1-02a: turning off showButton while switchSource awaits saveGalleryPref prevents dispatching new paid translation requests',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('issue46_p102a_');
        final savePrefEntered = Completer<void>();
        final savePrefGate = Completer<void>();
        var gateSave = false;
        final repo = _GatedPrefRepository(
          onSavePref: () async {
            if (!gateSave) {
              return;
            }
            if (!savePrefEntered.isCompleted) {
              savePrefEntered.complete();
            }
            await savePrefGate.future;
          },
        );
        final paidAdapter = _MockDioAdapter(
          (_) => dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '{"b0": "유료 번역"}'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );
        final paidHttp = dio.Dio()..httpClientAdapter = paidAdapter;
        final secrets = InMemorySecretStore();
        final bridge = _RecordingBridge();
        final detector = _RecordingDetector();
        final ocr = _RecordingOcr();
        final condition = FakeDeviceConditionProbe();
        final patchStore = PatchStore('${tempDir.path}/patches');
        final service = ImageTranslateService(
          settingsStore: InMemorySettingsStore(
            const ImageTranslateSettings(
              showButton: true,
              onOpen: OpenGalleryBehavior.alwaysOriginal,
            ),
          ),
          secretStore: secrets,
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
            secretStore: secrets,
            httpClient: paidHttp,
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
            showButton: true,
            onOpen: OpenGalleryBehavior.alwaysOriginal,
          ),
          requireModelsReadyOnDevice: false,
          httpClient: paidHttp,
        );
        addTearDown(() async {
          await service.dispose();
          condition.dispose();
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final paid = await service.addCustomSource(
          TranslateSourceDraft(
            kind: TranslateSourceKind.openAiCompatible,
            displayName: 'Paid GPT',
            endpoint: Uri.https('api.example.test', '/v1'),
            model: 'gpt-4o-mini',
            confirmBeforeTranslate: false,
          ),
          apiKey: 'sk-p102a',
        );

        final controller = service.createReaderController(
          ReaderTranslateSession(
            gid: 'p102a',
            galleryLanguage: 'japanese',
            images: _StubImages(gid: '102a'),
          ),
        );
        addTearDown(controller.dispose);
        await controller.setEnabled(true);
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(paidAdapter.requests, isEmpty);

        // Gate saveGalleryPref and start switching to the paid source.
        gateSave = true;
        final switchFuture = controller.switchSource(paid.id, confirmed: true);
        await savePrefEntered.future;

        // Turn off showButton while switchSource is suspended on saveGalleryPref.
        await service.updateSettings((s) => s.copyWith(showButton: false));
        expect(controller.snapshot.value.available, isFalse);
        expect(controller.snapshot.value.enabled, isFalse);

        // Release saveGalleryPref; must NOT dispatch any paid translation request.
        savePrefGate.complete();
        await switchFuture;
        await Future<void>.delayed(const Duration(milliseconds: 80));

        expect(paidAdapter.requests, isEmpty);
        expect(controller.snapshot.value.available, isFalse);
        expect(controller.snapshot.value.enabled, isFalse);
      },
    );

    test(
      'P1-02b: turning off showButton while manual retranslatePage awaits recognition/pre-dispatch cancels it without dispatching paid request, while already-dispatched requests still cache cleanly',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('issue46_p102b_');
        final detectEntered = Completer<void>();
        final detectGate = Completer<void>();
        final gatedDetector = _GatedDetector(
          onDetect: () async {
            if (!detectEntered.isCompleted) {
              detectEntered.complete();
            }
            await detectGate.future;
          },
        );
        final paidAdapter = _MockDioAdapter(
          (_) => dio.ResponseBody.fromString(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '{"b0": "유료 재번역"}'},
                },
              ],
            }),
            200,
            headers: {
              dio.Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );
        final paidHttp = dio.Dio()..httpClientAdapter = paidAdapter;
        final secrets = InMemorySecretStore();
        final repo = InMemoryLayerRepository();
        final patchStore = PatchStore('${tempDir.path}/patches');
        final bridge = _RecordingBridge();
        final ocr = _RecordingOcr();
        final condition = FakeDeviceConditionProbe();
        final service = ImageTranslateService(
          settingsStore: InMemorySettingsStore(
            const ImageTranslateSettings(
              showButton: true,
              onOpen: OpenGalleryBehavior.alwaysOriginal,
            ),
          ),
          secretStore: secrets,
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
            secretStore: secrets,
            httpClient: paidHttp,
            isWindowsOverride: false,
          ),
          scheduler: TranslateScheduler(
            lanes: TranslateLanePool(),
            repository: repo,
            patchStore: patchStore,
            detector: gatedDetector,
            ocr: ocr,
            layoutRunner: const LayoutIsolateRunner(useIsolate: false),
          ),
          initialSettings: const ImageTranslateSettings(
            showButton: true,
            onOpen: OpenGalleryBehavior.alwaysOriginal,
          ),
          requireModelsReadyOnDevice: false,
          httpClient: paidHttp,
        );
        addTearDown(() async {
          await service.dispose();
          condition.dispose();
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final paid = await service.addCustomSource(
          TranslateSourceDraft(
            kind: TranslateSourceKind.openAiCompatible,
            displayName: 'Paid GPT',
            endpoint: Uri.https('api.example.test', '/v1'),
            model: 'gpt-4o-mini',
            confirmBeforeTranslate: false,
          ),
          apiKey: 'sk-p102b',
        );
        await service.reorderSources([paid.id, 'system', 'google']);

        final controller = service.createReaderController(
          ReaderTranslateSession(
            gid: 'p102b',
            galleryLanguage: 'japanese',
            images: _StubImages(gid: '102b'),
          ),
        );
        addTearDown(controller.dispose);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(controller.snapshot.value.enabled, isFalse);

        // Start manual retranslatePage (which uses requireEnabled: false!)
        // while translation is OFF; it pauses inside recognition before dispatch.
        final manualFuture = controller.retranslatePage(1, confirmed: true);
        await detectEntered.future;

        // Disable showButton globally before network dispatch occurs.
        await service.updateSettings((s) => s.copyWith(showButton: false));
        expect(controller.snapshot.value.available, isFalse);

        // Release detector; manual flight MUST abort before dispatching paid request!
        detectGate.complete();
        await manualFuture;
        await Future<void>.delayed(const Duration(milliseconds: 80));

        expect(paidAdapter.requests, isEmpty);
        expect(controller.page(1).value.bubbles, isEmpty);

        // Part 2: Verify an ALREADY-dispatched request still finishes writing
        // to cache cleanly when showButton is toggled off mid-flight, while
        // discarding UI publication.
        await service.updateSettings((s) => s.copyWith(showButton: true));
        final outboundDispatched = Completer<void>();
        final outboundRelease = Completer<void>();
        final gatedBridge = _GatedOutboundBridge(
          onDispatched: () {
            if (!outboundDispatched.isCompleted) {
              outboundDispatched.complete();
            }
          },
          gate: () => outboundRelease.future,
        );
        final repo2 = InMemoryLayerRepository();
        final patchStore2 = PatchStore('${tempDir.path}/patches2');
        final service2 = ImageTranslateService(
          settingsStore: InMemorySettingsStore(
            const ImageTranslateSettings(
              showButton: true,
              onOpen: OpenGalleryBehavior.alwaysOriginal,
            ),
          ),
          secretStore: InMemorySecretStore(),
          repository: repo2,
          patchStore: patchStore2,
          modelAssets: ModelAssetsManager(
            modelsDir: '${tempDir.path}/models2',
            specs: const [],
          ),
          nativeBridge: gatedBridge,
          deviceCondition: condition,
          registry: ProviderRegistry(
            nativeBridge: gatedBridge,
            secretStore: InMemorySecretStore(),
            isWindowsOverride: false,
          ),
          scheduler: TranslateScheduler(
            lanes: TranslateLanePool(),
            repository: repo2,
            patchStore: patchStore2,
            detector: _RecordingDetector(),
            ocr: _RecordingOcr(),
            layoutRunner: const LayoutIsolateRunner(useIsolate: false),
          ),
          initialSettings: const ImageTranslateSettings(
            showButton: true,
            onOpen: OpenGalleryBehavior.alwaysOriginal,
          ),
          requireModelsReadyOnDevice: false,
        );
        addTearDown(service2.dispose);

        final ctrl2 = service2.createReaderController(
          ReaderTranslateSession(
            gid: 'p102c',
            galleryLanguage: 'japanese',
            images: _StubImages(gid: '102c'),
          ),
        );
        addTearDown(ctrl2.dispose);
        await ctrl2.setEnabled(true);
        await outboundDispatched.future;

        // Disable showButton AFTER outbound request already dispatched.
        await service2.updateSettings((s) => s.copyWith(showButton: false));
        expect(ctrl2.snapshot.value.available, isFalse);
        expect(ctrl2.snapshot.value.enabled, isFalse);

        // Release in-flight response: cache is populated, UI stays unpublished.
        outboundRelease.complete();
        await Future<void>.delayed(const Duration(milliseconds: 100));

        final cached = await repo2.getLayer('eh:0102c00001');
        expect(cached, isNotNull);
        expect(cached!.results, isNotEmpty);
        expect(ctrl2.page(1).value.bubbles, isEmpty);
      },
    );
  });
}

class _GatedPrefRepository extends InMemoryLayerRepository {
  _GatedPrefRepository({this.onGetPref, this.onSavePref});

  final Future<void> Function()? onGetPref;
  final Future<void> Function()? onSavePref;

  @override
  Future<GalleryTranslatePref?> getGalleryPref(String gid) async {
    await onGetPref?.call();
    return super.getGalleryPref(gid);
  }

  @override
  Future<void> saveGalleryPref(GalleryTranslatePref pref) async {
    await onSavePref?.call();
    return super.saveGalleryPref(pref);
  }
}

class _GatedDetector extends _RecordingDetector {
  _GatedDetector({required this.onDetect});

  final Future<void> Function() onDetect;

  @override
  Future<DetectionResult> detect(DetectorInput input) async {
    await onDetect();
    return super.detect(input);
  }
}

class _GatedOutboundBridge implements NativeTranslateBridge {
  _GatedOutboundBridge({required this.onDispatched, required this.gate});

  final VoidCallback onDispatched;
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
    onDispatched();
    await gate();
    return [for (final t in texts) 'CACHED:$t'];
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _TrackingLanguagePackHost extends FakeImageTranslateHost {
  _TrackingLanguagePackHost({required this.onLanguagePack});

  final void Function(String from, String to) onLanguagePack;

  @override
  Future<TranslateAvailability> languagePack(String from, String to) {
    onLanguagePack(from, to);
    return super.languagePack(from, to);
  }
}
