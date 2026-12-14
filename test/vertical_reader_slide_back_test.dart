// Offline test doubles skip network, database, and platform channel init.
// ignore_for_file: must_call_super

import 'dart:io';
import 'dart:typed_data';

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
  }) async {
    PlatformCapabilities.debugHostPlatformOverride = hostPlatform;
    addTearDown(() {
      PlatformCapabilities.debugHostPlatformOverride = null;
    });

    const Size viewport = Size(400, 800);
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
        locale: const Locale('en'),
        supportedLocales: L10n.delegate.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          L10n.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
        ],
        defaultTransition: Transition.cupertino,
        getPages: AppPages.routes,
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
    await tester.pump(const Duration(milliseconds: 500));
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

  testWidgets('zoomed vertical reader pans horizontally instead of popping',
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

    // Must remain in reader and have panned horizontally rather than popping.
    expect(find.byType(ImageListView), findsOneWidget);
    expect(reader.verticalPhotoController!.position.dx, greaterThan(initialPos.dx));

    // Even at the far left edge of the zoomed image, dragging right must NOT pop.
    await _swipeRight(tester, const Offset(200, 400), dragDx: 180.0);
    expect(find.byType(ImageListView), findsOneWidget);

    // Resetting zoom back to 1.0 restores full-screen right-swipe exit.
    reader.verticalPhotoController!.scale = 1.0;
    await tester.pump();
    expect(reader.isVerticalReaderZoomed, isFalse);

    await _swipeRight(tester, const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ViewPage), findsNothing);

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
      'horizontal modes (leftToRight/rightToLeft) and disabled switch block full-screen back',
      (WidgetTester tester) async {
    final EhSettingService settings = await pumpReaderRoute(
      tester,
      viewMode: ViewMode.leftToRight,
      enableSlideOutPage: true,
    );
    expect(find.byType(ImagePageView), findsOneWidget);

    // Mid-screen right swipe in leftToRight must NOT pop reader.
    await _swipeRight(tester, const Offset(200, 400), dragDx: 180.0);
    expect(find.byType(ViewPage), findsOneWidget);

    // Switch to rightToLeft -> mid-screen right swipe must still NOT pop.
    final ViewExtController reader = Get.find<ViewExtController>();
    settings.viewMode.value = ViewMode.rightToLeft;
    await reader.handOnViewModeChanged(ViewMode.rightToLeft);
    await tester.pump(const Duration(milliseconds: 200));
    await _swipeRight(tester, const Offset(200, 400), dragDx: 180.0);
    expect(find.byType(ViewPage), findsOneWidget);

    // Switch to topToBottom with enableSlideOutPage == false -> must NOT pop.
    settings.enableSlideOutPage = false;
    settings.viewMode.value = ViewMode.topToBottom;
    await reader.handOnViewModeChanged(ViewMode.topToBottom);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(ImageListView), findsOneWidget);

    await _swipeRight(tester, const Offset(200, 400), dragDx: 180.0);
    expect(find.byType(ViewPage), findsOneWidget);

    await drainReaderTimers(tester);
  });

  testWidgets(
      'opaque iOS reader route reveals underlying gallery page live while dragging',
      (WidgetTester tester) async {
    // TargetPlatform.iOS enables PlatformCapabilities.uiKitGlass, making
    // AppPages.readerRouteOpaque == true.
    await pumpReaderRoute(
      tester,
      viewMode: ViewMode.topToBottom,
      enableSlideOutPage: true,
      hostPlatform: TargetPlatform.iOS,
    );

    expect(AppPages.readerRouteOpaque, isTrue);
    final ModalRoute<dynamic> readerRoute = ModalRoute.of(
      tester.element(find.byType(ViewPage)),
    )!;
    expect(readerRoute.opaque, isTrue);
    expect(readerRoute.overlayEntries.first.opaque, isTrue);
    expect(find.text('Underlying Gallery Detail'), findsNothing);

    // Start dragging right from mid-screen -> opaque flips to false and the
    // underlying gallery page becomes visible immediately.
    final TestGesture drag = await tester.startGesture(const Offset(200, 400));
    await drag.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 40),
    );
    await tester.pump();
    await drag.moveBy(
      const Offset(60, 0),
      timeStamp: const Duration(milliseconds: 120),
    );
    await tester.pump();

    expect(readerRoute.overlayEntries.first.opaque, isFalse);
    expect(find.text('Underlying Gallery Detail'), findsOneWidget);

    // Release early (< 28%) -> snaps back and restores opaque = true.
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
  });
}
