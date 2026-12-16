// Offline test doubles skip network, database, and platform channel init.
// ignore_for_file: must_call_super

import 'dart:io';

import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/image_view/view/image_list_view.dart';
import 'package:eros_fe/pages/image_view/view/image_page_view.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/route/app_pages.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:logger/logger.dart';
import 'package:photo_view/photo_view.dart';

/// Transparent 1x1 PNG so local file loading finishes cleanly offline.
final Uint8List _onePixelPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, //
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, //
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FakeSettings extends EhSettingService {
  @override
  void onInit() {
    vibrate.value = false;
  }
}

class _FakeTheme extends ThemeService {
  @override
  void onInit() {}
}

mixin _InertLifecycle {
  final InternalFinalCallback<void> onStart =
      InternalFinalCallback<void>(callback: () {});
  final InternalFinalCallback<void> onDelete =
      InternalFinalCallback<void>(callback: () {});

  void onInit() {}
  void onReady() {}
  void onClose() {}
}

class _FakeGalleryCacheController extends Fake
    with _InertLifecycle
    implements GalleryCacheController {
  @override
  void saveAll() {}

  @override
  Future<void> setIndex(
    String gid,
    int index, {
    bool onlyIfUnset = false,
    bool saveToStore = false,
  }) async {}
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

Future<void> _swipeRight(
  WidgetTester tester,
  Offset start, {
  double dragDx = 150.0,
}) async {
  final TestGesture gesture = await tester.startGesture(start);
  await gesture.moveBy(
    const Offset(20, 0),
    timeStamp: const Duration(milliseconds: 40),
  );
  await tester.pump();
  await gesture.moveBy(
    Offset(dragDx, 0),
    timeStamp: const Duration(milliseconds: 300),
  );
  await tester.pump();
  await gesture.moveBy(
    Offset.zero,
    timeStamp: const Duration(milliseconds: 600),
  );
  await gesture.up(timeStamp: const Duration(milliseconds: 620));
  await _settle(tester);
}

class _ReaderGestureObserver extends NavigatorObserver {
  int startCount = 0;
  int stopCount = 0;
  int popCount = 0;

  @override
  void didStartUserGesture(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) {
    startCount++;
  }

  @override
  void didStopUserGesture() {
    stopCount++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popCount++;
  }
}

void main() {
  late Directory tempDir;
  late List<String> sampleFiles;

  setUpAll(() {
    Logger.level = Level.off;
    tempDir = Directory.systemTemp.createTempSync('eros_reader_slide_back_');
    sampleFiles = List<String>.generate(6, (int i) {
      final File file = File('${tempDir.path}/page_$i.png');
      file.writeAsBytesSync(_onePixelPng);
      return file.path;
    });
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Future<EhSettingService> pumpReaderRoute(
    WidgetTester tester, {
    required ViewMode viewMode,
    bool enableSlideOutPage = true,
    TargetPlatform hostPlatform = TargetPlatform.iOS,
    Size viewport = const Size(400, 800),
    GlobalKey<NavigatorState>? navigatorKey,
    NavigatorObserver? observer,
  }) async {
    PlatformCapabilities.debugHostPlatformOverride = hostPlatform;
    addTearDown(() {
      PlatformCapabilities.debugHostPlatformOverride = null;
    });

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = viewport;
    addTearDown(tester.view.reset);

    Get.testMode = true;
    Get.put<LocaleService>(LocaleService());
    final EhSettingService settings = Get.put<EhSettingService>(_FakeSettings());
    settings.viewMode.value = viewMode;
    settings.enableSlideOutPage = enableSlideOutPage;
    Get.put<ThemeService>(_FakeTheme());
    Get.put<GalleryCacheController>(_FakeGalleryCacheController());
    addTearDown(Get.reset);

    final ViewRepository repository = ViewRepository(
      gid: 'offline-reader-test',
      index: 0,
      loadType: LoadFrom.download,
      files: sampleFiles,
    );

    await tester.pumpWidget(
      GetCupertinoApp(
        navigatorKey: navigatorKey,
        navigatorObservers: <NavigatorObserver>[
          if (observer != null) observer,
        ],
        locale: const Locale('en'),
        supportedLocales: L10n.delegate.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          L10n.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
        ],
        defaultTransition: Transition.cupertino,
        getPages: <GetPage<dynamic>>[AppPages.buildReaderGetPage()],
        home: CupertinoPageScaffold(
          child: Center(
            child: CupertinoButton(
              onPressed: () {
                Get.toNamed(
                  EHRoutes.galleryViewExt,
                  arguments: repository,
                );
              },
              child: const Text('Underlying Gallery Detail'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Underlying Gallery Detail'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    return settings;
  }

  Future<void> drainReaderTimers(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
  }

  testWidgets('unzoomed vertical reader exits on mid-screen right swipe',
      (WidgetTester tester) async {
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );

    expect(find.byType(ImageListView), findsOneWidget);
    expect(find.byType(PhotoView), findsOneWidget);

    await _swipeRight(tester, const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(ViewPage), findsNothing);
    expect(find.text('Underlying Gallery Detail'), findsOneWidget);

    await drainReaderTimers(tester);
  });

  testWidgets(
      'fast first-frame right swipes (40pt, 80pt, 150pt) and short fling win over PhotoView',
      (WidgetTester tester) async {
    for (final double firstFrameJump in <double>[40.0, 80.0, 150.0]) {
      await pumpReaderRoute(
        tester,
        viewMode: ViewMode.topToBottom,
        enableSlideOutPage: true,
      );
      expect(find.byType(ImageListView), findsOneWidget);

      final TestGesture fast = await tester.startGesture(
        const Offset(180, 400),
      );
      // Single first-frame jump directly >= 40pt (> PhotoView's 36pt kPanSlop)!
      await fast.moveBy(
        Offset(firstFrameJump, 0),
        timeStamp: const Duration(milliseconds: 16),
      );
      await tester.pump();
      // Complete remaining travel if first frame jump was < 150pt.
      if (firstFrameJump < 150.0) {
        await fast.moveBy(
          Offset(150.0 - firstFrameJump, 0),
          timeStamp: const Duration(milliseconds: 80),
        );
        await tester.pump();
      }
      await fast.up(timeStamp: const Duration(milliseconds: 96));
      await _settle(tester);

      expect(
        find.byType(ViewPage),
        findsNothing,
        reason: 'First-frame jump of ${firstFrameJump}pt must exit vertical reader',
      );
      expect(find.text('Underlying Gallery Detail'), findsOneWidget);
      await drainReaderTimers(tester);
    }

    // Short-distance fast fling (< 28% screen width) also exits cleanly.
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );
    await tester.flingFrom(const Offset(200, 400), const Offset(75, 0), 750);
    await _settle(tester);
    expect(find.byType(ViewPage), findsNothing);
    expect(find.text('Underlying Gallery Detail'), findsOneWidget);

    await drainReaderTimers(tester);
  });

  testWidgets(
      'zoomed vertical reader blocks BOTH interior AND x=10 left-edge swipe even at image boundary',
      (WidgetTester tester) async {
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );

    final ViewExtController reader = Get.find<ViewExtController>();
    expect(reader.verticalPhotoController, isNotNull);
    expect(reader.isVerticalReaderZoomed, isFalse);

    // Zoom into 2x scale.
    reader.verticalPhotoController!.scale = 2.0;
    await tester.pump();
    expect(reader.isVerticalReaderZoomed, isTrue);

    final Offset initialPos = reader.verticalPhotoController!.position;
    await _swipeRight(tester, const Offset(200, 400), dragDx: 160.0);
    expect(find.byType(ImageListView), findsOneWidget);
    expect(
      reader.verticalPhotoController!.position.dx,
      greaterThan(initialPos.dx),
    );

    // Pan all the way to the left edge boundary (position.dx = +200 on 400pt width @ 2x).
    reader.verticalPhotoController!.position = const Offset(200.0, 0.0);
    await tester.pump();

    // Drag right from x = 10 (inside 20pt left edge!) at boundary -> MUST NOT pop!
    await _swipeRight(tester, const Offset(10, 400), dragDx: 220.0);
    expect(find.byType(ImageListView), findsOneWidget);
    // Also test a fast single-frame jump from x = 10 -> MUST NOT pop!
    final TestGesture edgeFast = await tester.startGesture(
      const Offset(10, 400),
    );
    await edgeFast.moveBy(
      const Offset(180, 0),
      timeStamp: const Duration(milliseconds: 24),
    );
    await tester.pump();
    await edgeFast.up(timeStamp: const Duration(milliseconds: 40));
    await _settle(tester);
    expect(find.byType(ImageListView), findsOneWidget);

    // Resetting zoom back to 1.0 restores BOTH edge (x=10) AND interior back swipe.
    reader.verticalPhotoController!.scale = 1.0;
    await tester.pump();
    expect(reader.isVerticalReaderZoomed, isFalse);

    // 1) Verify edge (x=10) back swipe works again after zoom reset.
    await _swipeRight(tester, const Offset(10, 400));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ViewPage), findsNothing);
    expect(find.text('Underlying Gallery Detail'), findsOneWidget);

    // Re-enter reader, zoom -> reset -> verify interior back swipe works too.
    await tester.tap(find.text('Underlying Gallery Detail'));
    await _settle(tester);
    final ViewExtController reader2 = Get.find<ViewExtController>();
    reader2.verticalPhotoController!.scale = 2.0;
    await tester.pump();
    expect(reader2.isVerticalReaderZoomed, isTrue);
    reader2.verticalPhotoController!.scale = 1.0;
    await tester.pump();
    expect(reader2.isVerticalReaderZoomed, isFalse);

    await _swipeRight(tester, const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ViewPage), findsNothing);

    await drainReaderTimers(tester);
  });

  testWidgets(
      'real double-tap toggles 1x <-> 2x zoom, blocks back swipe while zoomed, and restores on second double-tap',
      (WidgetTester tester) async {
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );

    final ViewExtController reader = Get.find<ViewExtController>();
    expect(reader.isVerticalReaderZoomed, isFalse);

    // 1) Real double-tap -> zooms from 1x to ~2x!
    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(200, 400));
    await _settle(tester);

    expect(reader.isVerticalReaderZoomed, isTrue);
    expect(reader.verticalPhotoController!.scale, closeTo(2.0, 0.05));

    // 2) While double-tap zoomed, horizontal drags from interior and x=10 pan
    //    the content (mutating PhotoView position.dx) and do NOT pop.
    final double dxBeforeInteriorPan = reader.verticalPhotoController!.position.dx;
    await _swipeRight(tester, const Offset(200, 400), dragDx: 160.0);
    expect(find.byType(ImageListView), findsOneWidget);
    expect(
      reader.verticalPhotoController!.position.dx,
      greaterThan(dxBeforeInteriorPan + 40.0),
    );
    await _swipeRight(tester, const Offset(10, 400), dragDx: 200.0);
    expect(find.byType(ImageListView), findsOneWidget);

    // 3) Second real double-tap -> zooms back out to 1x!
    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(200, 400));
    await _settle(tester);

    expect(reader.isVerticalReaderZoomed, isFalse);
    expect(reader.verticalPhotoController!.scale, closeTo(1.0, 0.05));

    // 4) Right-swipe now exits reader cleanly!
    await _swipeRight(tester, const Offset(200, 400));
    expect(find.byType(ViewPage), findsNothing);
    expect(find.text('Underlying Gallery Detail'), findsOneWidget);

    await drainReaderTimers(tester);
  });

  testWidgets('desktop Ctrl+wheel zooms vertical reader and blocks swipe until reset',
      (WidgetTester tester) async {
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
      hostPlatform: TargetPlatform.macOS,
    );

    final ViewExtController reader = Get.find<ViewExtController>();
    expect(reader.isVerticalReaderZoomed, isFalse);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    try {
      tester.binding.handlePointerEvent(
        const PointerScrollEvent(
          position: Offset(200, 400),
          scrollDelta: Offset(0, 600),
        ),
      );
      await tester.pump();
    } finally {
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    }

    expect(reader.isVerticalReaderZoomed, isTrue);
    expect(reader.verticalPhotoController!.scale, greaterThan(1.01));

    // Swiping while Ctrl+wheel zoomed does NOT pop.
    await _swipeRight(tester, const Offset(200, 400), dragDx: 180.0);
    expect(find.byType(ImageListView), findsOneWidget);

    // Scrolling back down with Ctrl+wheel resets scale to 1x and restores back swipe.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    try {
      tester.binding.handlePointerEvent(
        const PointerScrollEvent(
          position: Offset(200, 400),
          scrollDelta: Offset(0, -1000),
        ),
      );
      await tester.pump();
    } finally {
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    }

    expect(reader.isVerticalReaderZoomed, isFalse);
    expect(reader.verticalPhotoController!.scale, closeTo(1.0, 0.01));

    await _swipeRight(tester, const Offset(200, 400));
    expect(find.byType(ViewPage), findsNothing);
    expect(find.text('Underlying Gallery Detail'), findsOneWidget);

    await drainReaderTimers(tester);
  });

  testWidgets('reader bottom bar Slider horizontal drag does not trigger back swipe',
      (WidgetTester tester) async {
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );

    final ViewExtController reader = Get.find<ViewExtController>();
    reader.vState.showBar = true;
    reader.update(<Object>[idViewBar]);
    await _settle(tester);

    final Finder sliderFinder = find.byType(CupertinoSlider);
    expect(sliderFinder, findsOneWidget);
    final Rect sliderRect = tester.getRect(sliderFinder);

    final double beforeSlider = reader.vState.sliderValue;
    await _swipeRight(
      tester,
      Offset(sliderRect.left + 12, sliderRect.center.dy),
      dragDx: sliderRect.width * 0.7,
    );
    expect(find.byType(ViewPage), findsOneWidget);
    expect(reader.vState.sliderValue, greaterThan(beforeSlider));

    await drainReaderTimers(tester);
  });

  testWidgets('vertical reader preserves vertical scrolling without popping',
      (WidgetTester tester) async {
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );

    final ViewExtController reader = Get.find<ViewExtController>();
    final double beforeTop = reader
        .itemPositionsListener
        .itemPositions
        .value
        .first
        .itemLeadingEdge;

    await tester.dragFrom(const Offset(200, 600), const Offset(0, -300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(ImageListView), findsOneWidget);
    final double afterTop = reader
        .itemPositionsListener
        .itemPositions
        .value
        .first
        .itemLeadingEdge;
    expect(afterTop, lessThan(beforeTop));

    await drainReaderTimers(tester);
  });

  testWidgets('two-finger pinch zooms vertical reader without triggering back',
      (WidgetTester tester) async {
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );

    final ViewExtController reader = Get.find<ViewExtController>();
    expect(reader.isVerticalReaderZoomed, isFalse);

    final TestGesture f1 = await tester.startGesture(const Offset(160, 400));
    final TestGesture f2 = await tester.startGesture(const Offset(240, 400));
    await tester.pump();
    await f1.moveBy(const Offset(-60, 0));
    await f2.moveBy(const Offset(60, 0));
    await tester.pump();
    await f1.up();
    await f2.up();
    await _settle(tester);

    expect(find.byType(ImageListView), findsOneWidget);
    expect(reader.isVerticalReaderZoomed, isTrue);

    await drainReaderTimers(tester);
  });

  testWidgets(
      'horizontal modes, disabled switch, and mode round-trip keep controller ownership clean',
      (WidgetTester tester) async {
    final EhSettingService settings = await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );
    final ViewExtController reader = Get.find<ViewExtController>();
    final PhotoViewControllerBase firstController =
        reader.verticalPhotoController!;
    expect(find.byType(ImageListView), findsOneWidget);

    // Switch topToBottom -> leftToRight: vertical controller detaches and horizontal back disabled.
    settings.viewMode.value = ViewMode.leftToRight;
    await reader.handOnViewModeChanged(ViewMode.leftToRight);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(ImagePageView), findsOneWidget);
    expect(reader.verticalPhotoController, isNull);

    await _swipeRight(tester, const Offset(200, 400), dragDx: 180.0);
    expect(find.byType(ViewPage), findsOneWidget);

    // Switch to rightToLeft -> mid-screen right swipe still blocked.
    settings.viewMode.value = ViewMode.rightToLeft;
    await reader.handOnViewModeChanged(ViewMode.rightToLeft);
    await tester.pump(const Duration(milliseconds: 200));
    await _swipeRight(tester, const Offset(200, 400), dragDx: 180.0);
    expect(find.byType(ViewPage), findsOneWidget);

    // Switch back to topToBottom with switch OFF -> fresh vertical controller attached, blocked.
    settings.enableSlideOutPage = false;
    settings.viewMode.value = ViewMode.topToBottom;
    await reader.handOnViewModeChanged(ViewMode.topToBottom);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(ImageListView), findsOneWidget);
    expect(reader.verticalPhotoController, isNotNull);
    expect(identical(reader.verticalPhotoController, firstController), isFalse);

    await _swipeRight(tester, const Offset(200, 400), dragDx: 180.0);
    expect(find.byType(ViewPage), findsOneWidget);

    // Re-enable switch -> exits cleanly!
    settings.enableSlideOutPage = true;
    await _swipeRight(tester, const Offset(200, 400));
    expect(find.byType(ViewPage), findsNothing);

    await drainReaderTimers(tester);
  });

  testWidgets(
      'reader route opacity builds independently per platform (Android non-opaque; iOS/macOS opaque reveals on first move and restores on cancel)',
      (WidgetTester tester) async {
    // Verify Android builds a non-opaque reader page independently.
    PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.android;
    addTearDown(() => PlatformCapabilities.debugHostPlatformOverride = null);
    expect(PlatformCapabilities.uiKitGlass, isFalse);
    expect(AppPages.readerRouteOpaque, isFalse);
    expect(AppPages.buildReaderGetPage().opaque, isFalse);

    for (final (TargetPlatform platform, bool expectedUiKitGlass)
        in <(TargetPlatform, bool)>[
      (TargetPlatform.iOS, true),
      (TargetPlatform.macOS, false),
    ]) {
      await pumpReaderRoute(
        tester,
        viewMode: ViewMode.topToBottom,
        enableSlideOutPage: true,
        hostPlatform: platform,
      );

      expect(PlatformCapabilities.uiKitGlass, expectedUiKitGlass);
      expect(AppPages.readerRouteOpaque, isTrue);
      expect(AppPages.buildReaderGetPage().opaque, isTrue);
      final ModalRoute<dynamic> readerRoute = ModalRoute.of(
        tester.element(find.byType(ViewPage)),
      )!;
      expect(readerRoute.opaque, isTrue);
      expect(readerRoute.overlayEntries.first.opaque, isTrue);
      expect(find.text('Underlying Gallery Detail'), findsNothing);

      // Assert immediately after the FIRST effective move (40pt)!
      final TestGesture drag = await tester.startGesture(
        const Offset(200, 400),
      );
      await drag.moveBy(
        const Offset(40, 0),
        timeStamp: const Duration(milliseconds: 20),
      );
      await tester.pump();

      expect(
        readerRoute.overlayEntries.first.opaque,
        isFalse,
        reason: '$platform opaque reader must clear opaque on first move',
      );
      expect(find.text('Underlying Gallery Detail'), findsOneWidget);

      // Cancel / release early (< 28%) -> snaps back and restores opaque = true.
      await drag.moveBy(
        Offset.zero,
        timeStamp: const Duration(milliseconds: 500),
      );
      await drag.up(timeStamp: const Duration(milliseconds: 520));
      await _settle(tester);

      expect(find.byType(ViewPage), findsOneWidget);
      expect(readerRoute.overlayEntries.first.opaque, isTrue);
      expect(find.text('Underlying Gallery Detail'), findsNothing);

      await drainReaderTimers(tester);
    }
  });

  testWidgets(
      'R2-B1: second finger on revealed underlying gallery area cancels vertical reader participant drag past 28%',
      (WidgetTester tester) async {
    final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
    final _ReaderGestureObserver observer = _ReaderGestureObserver();
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
      navigatorKey: navKey,
      observer: observer,
    );

    final TestGesture finger1 = await tester.startGesture(
      const Offset(200, 400),
    );
    await finger1.moveBy(
      const Offset(50, 0),
      timeStamp: const Duration(milliseconds: 25),
    );
    await tester.pump();
    await finger1.moveBy(
      const Offset(150, 0),
      timeStamp: const Duration(milliseconds: 180),
    );
    await tester.pump();

    expect(observer.startCount, 1);
    expect(navKey.currentState!.userGestureInProgress, isTrue);

    // Second finger lands at x=20 inside the revealed underlying gallery strip.
    final TestGesture finger2 = await tester.startGesture(
      const Offset(20, 400),
    );
    await tester.pump();
    await finger1.up(timeStamp: const Duration(milliseconds: 240));
    await finger2.up(timeStamp: const Duration(milliseconds: 260));
    await _settle(tester);

    expect(find.byType(ImageListView), findsOneWidget);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
    expect(observer.popCount, 0);
    expect(navKey.currentState!.userGestureInProgress, isFalse);

    // Next normal back swipe exits cleanly.
    await _swipeRight(tester, const Offset(200, 400));
    expect(find.byType(ViewPage), findsNothing);
    expect(observer.startCount, 2);
    expect(observer.stopCount, 2);
    expect(observer.popCount, 1);
    expect(navKey.currentState!.userGestureInProgress, isFalse);

    await drainReaderTimers(tester);
  });

  testWidgets(
      'R2-B2: switching viewMode away from topToBottom mid-drag cancels participant gesture without leaking userGestureInProgress',
      (WidgetTester tester) async {
    final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
    final _ReaderGestureObserver observer = _ReaderGestureObserver();
    final EhSettingService settings = await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
      navigatorKey: navKey,
      observer: observer,
    );
    final ViewExtController reader = Get.find<ViewExtController>();

    final TestGesture drag = await tester.startGesture(const Offset(200, 400));
    await drag.moveBy(
      const Offset(60, 0),
      timeStamp: const Duration(milliseconds: 25),
    );
    await tester.pump();
    await drag.moveBy(
      const Offset(130, 0),
      timeStamp: const Duration(milliseconds: 160),
    );
    await tester.pump();

    expect(observer.startCount, 1);
    expect(navKey.currentState!.userGestureInProgress, isTrue);

    // Switch reading mode mid-drag -> unmounts ImageListView and its participant!
    settings.viewMode.value = ViewMode.leftToRight;
    await reader.handOnViewModeChanged(ViewMode.leftToRight);
    await _settle(tester);
    await drag.up(timeStamp: const Duration(milliseconds: 240));
    await _settle(tester);

    expect(find.byType(ImagePageView), findsOneWidget);
    expect(find.byType(ImageListView), findsNothing);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
    expect(observer.popCount, 0);
    expect(navKey.currentState!.userGestureInProgress, isFalse);

    // Switch back to topToBottom -> normal back swipe works again!
    settings.viewMode.value = ViewMode.topToBottom;
    await reader.handOnViewModeChanged(ViewMode.topToBottom);
    await _settle(tester);
    expect(find.byType(ImageListView), findsOneWidget);

    await _swipeRight(tester, const Offset(200, 400));
    expect(find.byType(ViewPage), findsNothing);
    expect(observer.startCount, 2);
    expect(observer.stopCount, 2);
    expect(observer.popCount, 1);
    expect(navKey.currentState!.userGestureInProgress, isFalse);

    await drainReaderTimers(tester);
  });

  testWidgets(
      'R2-I3: double-tap zoom animation stops immediately on mid-animation pinch, pan, Ctrl+wheel, or dispose without overwriting user input',
      (WidgetTester tester) async {
    // 1) Mid-animation two-finger pinch is not overwritten by remaining animation frames.
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );
    ViewExtController reader = Get.find<ViewExtController>();

    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(200, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final TestGesture p1 = await tester.startGesture(const Offset(140, 400));
    final TestGesture p2 = await tester.startGesture(const Offset(260, 400));
    await tester.pump(const Duration(milliseconds: 16));
    await p1.moveBy(const Offset(-30, 0));
    await p2.moveBy(const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await p1.up();
    await p2.up();
    await tester.pump();
    final double scaleAfterPinch = reader.verticalPhotoController!.scale!;
    expect(scaleAfterPinch, greaterThan(2.1));
    expect(scaleAfterPinch, lessThan(2.95));

    // Advance well past the 220ms double-tap duration: scale must NOT revert to 2.0!
    await tester.pump(const Duration(milliseconds: 300));
    expect(reader.verticalPhotoController!.scale, closeTo(scaleAfterPinch, 0.02));
    await drainReaderTimers(tester);

    // 2) Mid-animation single-finger pan is not overwritten by remaining animation frames.
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );
    reader = Get.find<ViewExtController>();
    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(200, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final double midAnimScale = reader.verticalPhotoController!.scale!;
    expect(midAnimScale, greaterThan(1.1));
    expect(midAnimScale, lessThan(1.98));

    final TestGesture pan = await tester.startGesture(const Offset(200, 400));
    await pan.moveBy(const Offset(-50, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await pan.up();
    await tester.pump();
    final Offset posAfterPan = reader.verticalPhotoController!.position;
    final double scaleAfterPan = reader.verticalPhotoController!.scale!;

    await tester.pump(const Duration(milliseconds: 300));
    expect(reader.verticalPhotoController!.scale, closeTo(scaleAfterPan, 0.01));
    expect(reader.verticalPhotoController!.position.dx, closeTo(posAfterPan.dx, 1.0));
    await drainReaderTimers(tester);

    // 3) Mid-animation desktop Ctrl+wheel is not overwritten by remaining animation frames.
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
      hostPlatform: TargetPlatform.macOS,
    );
    reader = Get.find<ViewExtController>();
    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(200, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    try {
      tester.binding.handlePointerEvent(
        const PointerScrollEvent(
          position: Offset(200, 400),
          scrollDelta: Offset(0, 700),
        ),
      );
      await tester.pump();
    } finally {
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    }
    final double scaleAfterWheel = reader.verticalPhotoController!.scale!;
    expect(scaleAfterWheel, greaterThan(2.05));

    await tester.pump(const Duration(milliseconds: 300));
    expect(reader.verticalPhotoController!.scale, closeTo(scaleAfterWheel, 0.01));

    // 4) Disposing ImageListView mid-animation leaves no ticker/state exceptions.
    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(200, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await drainReaderTimers(tester);
  });

  testWidgets(
      'P0: single-tap center toggles toolbar in vertical reader while double-tap zooms 1x <-> 2x without toggling toolbar',
      (WidgetTester tester) async {
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
    );

    final ViewExtController reader = Get.find<ViewExtController>();
    expect(find.byType(ImageGestureDetector), findsOneWidget);
    expect(find.byType(ImageListView), findsOneWidget);
    expect(reader.vState.showBar, isFalse);

    // 1) Single-tap center -> wait past kDoubleTapTimeout (300ms) -> showBar flips false -> true!
    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(reader.vState.showBar, isTrue);

    // 2) Second single-tap center -> showBar flips true -> false!
    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(reader.vState.showBar, isFalse);

    // 3) Double-tap off-center (120, 260) -> zooms to 2.0x centered toward tap and does NOT toggle showBar!
    await tester.tapAt(const Offset(120, 260));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(120, 260));
    await _settle(tester);

    expect(reader.isVerticalReaderZoomed, isTrue);
    expect(reader.verticalPhotoController!.scale, closeTo(2.0, 0.05));
    expect(reader.verticalPhotoController!.position.dx, greaterThan(40.0));
    expect(reader.verticalPhotoController!.position.dy, greaterThan(80.0));
    expect(reader.vState.showBar, isFalse);

    // 4) Second double-tap -> zooms back out to 1.0x and STILL does NOT toggle showBar!
    await tester.tapAt(const Offset(120, 260));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(120, 260));
    await _settle(tester);

    expect(reader.isVerticalReaderZoomed, isFalse);
    expect(reader.verticalPhotoController!.scale, closeTo(1.0, 0.05));
    expect(reader.vState.showBar, isFalse);

    // 5) Single-tap center after double-tap cycle still toggles toolbar cleanly!
    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(reader.vState.showBar, isTrue);

    await drainReaderTimers(tester);
  });
}
