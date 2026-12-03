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
import 'package:eros_fe/pages/image_view/translate/reader_translate_button.dart';
import 'package:eros_fe/pages/image_view/view/reader_chrome.dart';
import 'package:eros_fe/pages/image_view/view/reader_desktop.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:eros_fe/utils/liquid_glass.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../fakes/fake_image_translate_host.dart';
import '../fakes/fake_reader_translate_controller.dart';

void main() {
  late _TestReader reader;
  late _TestState state;

  Widget wrap(
    Widget child, {
    Size size = const Size(412, 874),
    AdaptiveEnvironmentSnapshot? env,
    Locale locale = const Locale('zh', 'CN'),
  }) {
    final snapshot = env ?? AdaptiveEnvironmentSnapshot(size: size);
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
          snapshot: snapshot,
          child: CupertinoPageScaffold(
            child: Align(alignment: Alignment.bottomCenter, child: child),
          ),
        ),
      ),
    );
  }

  void setupReader({
    FakeImageTranslateHost? host,
    int fileCount = 12,
    ViewMode viewMode = ViewMode.rightToLeft,
  }) {
    Get.testMode = true;
    Get.put<LocaleService>(LocaleService());
    final settings = Get.put<EhSettingService>(_TestSettings(viewMode));
    if (host != null) {
      Get.put<ImageTranslateHost>(host);
    }
    state = _TestState(settings, fileCount: fileCount);
    reader = _TestReader(state);
    Get.put<ViewExtController>(reader);
    if (host != null) {
      reader.initImageTranslate();
    }
  }

  tearDown(() {
    PlatformCapabilities.debugHostPlatformOverride = null;
    reader.translateBridge?.dispose();
    reader.translateBridge = null;
    Get.reset();
  });

  group('ReaderDock (iOS / Duo native shell slider row)', () {
    testWidgets(
      'hides button without ImageTranslateHost and stays full width',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        setupReader(host: null);
        await tester.pumpWidget(
          wrap(const ReaderDock(), size: const Size(800, 900)),
        );
        await tester.pump();

        expect(find.byType(ReaderTranslateButton), findsNothing);
        final sliderRect = tester.getRect(find.byType(LiquidGlassSurface));
        expect(sliderRect.width, closeTo(ReaderDock.maxScrubberWidth, 1));
      },
    );

    testWidgets(
      'shares maxScrubberWidth=640 with 44pt glass circle button on right even in RTL',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        final host = FakeImageTranslateHost();
        setupReader(host: host, viewMode: ViewMode.rightToLeft);
        await tester.pumpWidget(
          wrap(const ReaderDock(), size: const Size(834, 1100)),
        );
        await tester.pump();

        final buttonFinder = find.byType(ReaderTranslateButton);
        expect(buttonFinder, findsOneWidget);

        // Button sits inside its own LiquidGlassSurface(useNativeGlass: false).
        final glassFinder = find.descendant(
          of: buttonFinder,
          matching: find.byType(LiquidGlassSurface),
        );
        expect(glassFinder, findsOneWidget);
        final buttonGlass = tester.widget<LiquidGlassSurface>(glassFinder);
        expect(buttonGlass.enabled, isTrue);
        expect(buttonGlass.useNativeGlass, isFalse);

        final buttonRect = tester.getRect(buttonFinder);
        final allGlass = find.byType(LiquidGlassSurface);
        final sliderRect = tester.getRect(allGlass.first);
        expect(buttonRect.width, 44);
        expect(buttonRect.height, 44);
        // Button is always on the right end of the slider (even in RTL reading).
        expect(buttonRect.left - sliderRect.right, closeTo(8, 0.5));
        // Whole row stays within maxScrubberWidth (640).
        expect(
          buttonRect.right - sliderRect.left,
          lessThanOrEqualTo(ReaderDock.maxScrubberWidth + 0.5),
        );
      },
    );

    testWidgets(
      'Duo vertical bar keeps >= 24pt right clearance from bar edge',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        const duoEnv = AdaptiveEnvironmentSnapshot(
          size: Size(466, 678),
          duoVerticalBar: true,
        );
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = duoEnv.size;
        addTearDown(tester.view.reset);

        final host = FakeImageTranslateHost();
        setupReader(host: host);
        await tester.pumpWidget(
          wrap(const ReaderDock(), size: duoEnv.size, env: duoEnv),
        );
        await tester.pump();

        final buttonRect = tester.getRect(find.byType(ReaderTranslateButton));
        expect(duoEnv.size.width - buttonRect.right, greaterThanOrEqualTo(24));
      },
    );

    testWidgets(
      'single-page gallery (count <= 1) still renders button on right',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        const phoneSize = Size(402, 874);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = phoneSize;
        addTearDown(tester.view.reset);

        final host = FakeImageTranslateHost();
        setupReader(host: host, fileCount: 1);
        await tester.pumpWidget(wrap(const ReaderDock(), size: phoneSize));
        await tester.pump();

        final buttonFinder = find.byType(ReaderTranslateButton);
        expect(buttonFinder, findsOneWidget);
        final buttonRect = tester.getRect(buttonFinder);
        expect(buttonRect.right, closeTo(402 - 16, 1));
      },
    );

    testWidgets(
      'reclaims full slider width when snapshot.available becomes false',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        late FakeReaderTranslateController fakeCtrl;
        final host = FakeImageTranslateHost(
          readerFactory: (_) => fakeCtrl = FakeReaderTranslateController(),
        );
        setupReader(host: host);
        await tester.pumpWidget(
          wrap(const ReaderDock(), size: const Size(800, 900)),
        );
        await tester.pump();

        final beforeSlider = tester.getRect(
          find.byType(LiquidGlassSurface).first,
        );
        expect(find.byType(ReaderTranslateButton), findsOneWidget);

        final cur = fakeCtrl.snapshot.value;
        fakeCtrl.snapshot.value = ReaderTranslateSnapshot(
          available: false,
          enabled: cur.enabled,
          activeSourceId: cur.activeSourceId,
          currentSers: cur.currentSers,
          currentProgress: cur.currentProgress,
          sources: cur.sources,
          modelState: cur.modelState,
        );
        await tester.pump();

        expect(find.byType(ReaderTranslateButton), findsNothing);
        final afterSlider = tester.getRect(
          find.byType(LiquidGlassSurface).first,
        );
        expect(afterSlider.width - beforeSlider.width, closeTo(52, 1));
      },
    );
  });

  group('ReaderGlassBottomBar (Android card slider row)', () {
    testWidgets(
      'renders bare button in card slider row without changing 4-icon bar',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.android;
        final host = FakeImageTranslateHost();
        setupReader(host: host);
        await tester.pumpWidget(
          wrap(const ReaderGlassBottomBar(), size: const Size(412, 914)),
        );
        await tester.pump();

        final buttonFinder = find.byType(ReaderTranslateButton);
        expect(buttonFinder, findsOneWidget);
        // Bare style: button itself must NOT wrap another LiquidGlassSurface.
        expect(
          find.descendant(
            of: buttonFinder,
            matching: find.byType(LiquidGlassSurface),
          ),
          findsNothing,
        );
        // Bottom toolbar still exists intact.
        expect(
          find.byKey(const ValueKey('reader-glass-tools')),
          findsOneWidget,
        );
      },
    );
  });

  group('ReaderDesktopBottomBar (Desktop scrubber row)', () {
    testWidgets(
      'places 32pt bare button (44pt hit area) before hints and updates T->G',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.macOS;
        final host = FakeImageTranslateHost();
        setupReader(host: host);
        await tester.pumpWidget(
          wrap(
            const SizedBox(
              width: 720,
              child: ReaderDesktopBottomBar(glass: true),
            ),
            size: const Size(1280, 800),
          ),
        );
        await tester.pump();

        final buttonFinder = find.byType(ReaderTranslateButton);
        expect(buttonFinder, findsOneWidget);
        final buttonWidget = tester.widget<ReaderTranslateButton>(buttonFinder);
        expect(buttonWidget.size, 32);
        expect(buttonWidget.hitTargetSize, 44);
        expect(buttonWidget.style, TranslateButtonChromeStyle.bare);

        final hintsFinder = find.byKey(const ValueKey('reader-desktop-hints'));
        expect(hintsFinder, findsOneWidget);
        // Button sits to the left of the hints block.
        expect(
          tester.getRect(buttonFinder).right,
          lessThan(tester.getRect(hintsFinder).left),
        );
        // Thumbnails hint is now 'G', not 'T'.
        expect(
          find.descendant(of: hintsFinder, matching: find.text('G')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: hintsFinder, matching: find.text('T')),
          findsNothing,
        );
      },
    );
  });
}

class _TestReader extends ViewExtController {
  _TestReader(ViewExtState state) : super(state: state);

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
  _TestSettings(ViewMode initialMode) {
    viewMode.value = initialMode;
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
  _TestState(this.ehSettingService, {required this.fileCount});

  @override
  final EhSettingService ehSettingService;
  @override
  final int fileCount;
  @override
  String? gid = '1001';
  @override
  GalleryPageState? pageState;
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
