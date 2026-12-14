// Offline test doubles skip network, database, and platform channel init.
// ignore_for_file: must_call_super

import 'dart:io';
import 'dart:typed_data';

import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/enum.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/view/image_page_view.dart';
import 'package:eros_fe/pages/image_view/view/reader_slide_out.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/route/app_pages.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:logger/logger.dart';
import 'package:photo_view/photo_view.dart';

final Uint8List _onePixelPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, //
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, //
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

mixin _InertLifecycle {
  final InternalFinalCallback<void> onStart =
      InternalFinalCallback<void>(callback: () {});
  final InternalFinalCallback<void> onDelete =
      InternalFinalCallback<void>(callback: () {});

  void onInit() {}
  void onReady() {}
  void onClose() {}
}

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

class _FakeGalleryCacheController extends Fake
    with _InertLifecycle
    implements GalleryCacheController {
  @override
  GalleryProvider? getGalleryProviderCache(String? gid) => null;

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

void main() {
  late Directory tempDir;
  late List<String> sampleFiles;

  setUpAll(() {
    Logger.level = Level.off;
    tempDir = Directory.systemTemp.createTempSync('eros_reader_slide_unit_');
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

  group('shouldPopReaderSlide & ReaderSlideTracker', () {
    test('uses shortened axisExtent / 9 distance threshold on regular screens',
        () {
      const Size pageSize = Size(400, 720); // 720 / 9 = 80.0 (< 96.0 cap)
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 79.9),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
        ),
        isFalse,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 80.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
        ),
        isTrue,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, -80.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
        ),
        isTrue,
      );
    });

    test('caps distance threshold at 96pt on tall or large viewports', () {
      const Size tallPage = Size(430, 1200); // 1200 / 9 = 133.3 -> capped 96
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 95.9),
          pageSize: tallPage,
          slideAxis: SlideAxis.vertical,
        ),
        isFalse,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 96.0),
          pageSize: tallPage,
          slideAxis: SlideAxis.vertical,
        ),
        isTrue,
      );
    });

    test('scales down distance threshold on short landscape viewports', () {
      const Size landscapePage = Size(844, 390); // 390 / 9 = 43.33
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 43.0),
          pageSize: landscapePage,
          slideAxis: SlideAxis.vertical,
        ),
        isFalse,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 44.0),
          pageSize: landscapePage,
          slideAxis: SlideAxis.vertical,
        ),
        isTrue,
      );
    });

    test('pops on same-direction fling >= 550 px/s with >= 24pt displacement',
        () {
      const Size pageSize = Size(400, 900);
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 24.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, 550.0)),
        ),
        isTrue,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, -24.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, -600.0)),
        ),
        isTrue,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 23.5),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, 900.0)),
        ),
        isFalse,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 40.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, 549.0)),
        ),
        isFalse,
      );
    });

    test(
        'cancels dismissal on fast reverse fling and slow/peak pullback toward origin',
        () {
      const Size pageSize = Size(400, 900);
      // High-speed reverse fling cancels.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 160.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, -550.0)),
        ),
        isFalse,
      );
      // Moderate slow reverse pullback (-300 px/s and -150 px/s) cancels.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 140.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, -300.0)),
          peakAxisOffset: 180.0,
        ),
        isFalse,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 140.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, -150.0)),
        ),
        isFalse,
      );
      // Pulled back >= 24pt from peak (180 -> 140) and paused (velocity 0) cancels.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 140.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: Velocity.zero,
          peakAxisOffset: 180.0,
        ),
        isFalse,
      );
      // Tiny jitter (< 24pt retreat) with tiny speed still pops past threshold.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 140.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, -40.0)),
          peakAxisOffset: 145.0,
        ),
        isTrue,
      );
      // Normal slow forward drag past threshold pops.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 140.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, 30.0)),
          peakAxisOffset: 140.0,
        ),
        isTrue,
      );
      // Explicit cancellation flag always cancels.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 200.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          cancelled: true,
        ),
        isFalse,
      );
    });

    test('ReaderSlideTracker tracks peak, sign flips, and resets cleanly', () {
      final ReaderSlideTracker tracker = ReaderSlideTracker();
      tracker.record(const Offset(0, 60), SlideAxis.vertical, isSliding: true);
      tracker.record(const Offset(0, 180), SlideAxis.vertical, isSliding: true);
      tracker.record(const Offset(0, 140), SlideAxis.vertical, isSliding: true);
      expect(tracker.peakSignedOffset, 180.0);

      // Crossing back to negative resets peak to new sign.
      tracker.record(const Offset(0, -30), SlideAxis.vertical, isSliding: true);
      expect(tracker.peakSignedOffset, -30.0);

      // Stopping slide resets tracker.
      tracker.record(Offset.zero, SlideAxis.vertical, isSliding: false);
      expect(tracker.peakSignedOffset, 0.0);
    });

    test('supports horizontal and both axes and guards empty sizes', () {
      expect(
        shouldPopReaderSlide(
          offset: const Offset(50, 0),
          pageSize: const Size(450, 800),
          slideAxis: SlideAxis.horizontal,
        ),
        isTrue,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(18, 18),
          pageSize: const Size(400, 800),
          slideAxis: SlideAxis.both,
          velocity: const Velocity(pixelsPerSecond: Offset(500, 500)),
        ),
        isTrue,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(100, 100),
          pageSize: const Size(400, 800),
          slideAxis: SlideAxis.both,
          velocity: const Velocity(pixelsPerSecond: Offset(-200, -200)),
        ),
        isFalse,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 100),
          pageSize: Size.zero,
          slideAxis: SlideAxis.vertical,
        ),
        isFalse,
      );
      expect(readerSlideEndHandler(const Offset(0, 200)), isFalse);
    });
  });

  Future<EhSettingService> pumpHorizontalReader(
    WidgetTester tester, {
    required Size size,
    required ReaderColumnPreference columnPreference,
    bool enableSlideOutPage = true,
    bool bookFolded = false,
  }) async {
    PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => PlatformCapabilities.debugHostPlatformOverride = null);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    Get.testMode = true;
    Get.put<LocaleService>(LocaleService());
    final EhSettingService settings = Get.put<EhSettingService>(_FakeSettings());
    settings.viewMode.value = ViewMode.leftToRight;
    settings.enableSlideOutPage = enableSlideOutPage;
    settings.setReaderColumnPreference(columnPreference);
    settings.pageViewType = PageViewType.preloadPageView;
    Get.put<ThemeService>(_FakeTheme());
    Get.put<GalleryCacheController>(_FakeGalleryCacheController());
    addTearDown(Get.reset);

    final ViewRepository repository = ViewRepository(
      gid: 'offline-horizontal-slide-test',
      index: 0,
      loadType: LoadFrom.download,
      files: sampleFiles,
    );
    final AdaptiveEnvironmentSnapshot snapshot = AdaptiveEnvironmentSnapshot(
      size: size,
      reservedRegions: bookFolded
          ? <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(size.width / 2 - 4, 0, 8, size.height),
                kind: AdaptiveRegionKind.division,
              ),
            ]
          : const <AdaptiveRegion>[],
    );

    await tester.pumpWidget(
      AdaptiveEnvironmentScope(
        snapshot: snapshot,
        child: GetCupertinoApp(
          locale: const Locale('en'),
          supportedLocales: L10n.delegate.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            L10n.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
          ],
          getPages: AppPages.routes,
          home: CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () {
                  Get.toNamed(EHRoutes.galleryViewExt, arguments: repository);
                },
                child: const Text('Underlying Gallery'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final BuildContext ctx = tester.element(find.text('Underlying Gallery'));
      for (final String path in sampleFiles.take(3)) {
        await precacheImage(ExtendedFileImageProvider(File(path)), ctx);
      }
    });
    await tester.tap(find.text('Underlying Gallery'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    return settings;
  }

  Future<void> settleRoute(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
  }

  Future<void> drainTimers(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
  }

  testWidgets(
      'single-page horizontal reader exits on vertical drag, cancels on slow pullback, and respects switch',
      (WidgetTester tester) async {
    final EhSettingService settings = await pumpHorizontalReader(
      tester,
      size: const Size(400, 800),
      columnPreference: ReaderColumnPreference.single,
      enableSlideOutPage: false,
    );
    expect(find.byType(ImagePageView), findsOneWidget);

    // 1) Switch OFF -> vertical drag does NOT exit.
    await tester.dragFrom(const Offset(200, 300), const Offset(0, 180));
    await settleRoute(tester);
    expect(find.byType(ViewPage), findsOneWidget);

    // 2) Switch ON dynamically -> slow pullback (down 180 then back up 45) cancels!
    settings.enableSlideOutPage = true;
    await tester.pump();
    expect(find.byType(ExtendedImageGesture), findsWidgets);

    final TestGesture pullback = await tester.startGesture(
      const Offset(200, 260),
    );
    Duration elapsed = Duration.zero;
    for (int i = 0; i < 10; i++) {
      elapsed += const Duration(milliseconds: 20);
      await pullback.moveBy(const Offset(0, 18), timeStamp: elapsed);
      await tester.pump();
    }
    for (int i = 0; i < 3; i++) {
      elapsed += const Duration(milliseconds: 50);
      await pullback.moveBy(const Offset(0, -15), timeStamp: elapsed);
      await tester.pump();
    }
    elapsed += const Duration(milliseconds: 20);
    await pullback.up(timeStamp: elapsed);
    await settleRoute(tester);
    expect(find.byType(ViewPage), findsOneWidget);

    // 3) Forward vertical drag past shortened threshold (~89pt on 800pt screen) exits!
    final TestGesture exitDrag = await tester.startGesture(
      const Offset(200, 260),
    );
    elapsed = Duration.zero;
    for (int i = 0; i < 10; i++) {
      elapsed += const Duration(milliseconds: 25);
      await exitDrag.moveBy(const Offset(0, 15), timeStamp: elapsed);
      await tester.pump();
    }
    elapsed += const Duration(milliseconds: 20);
    await exitDrag.up(timeStamp: elapsed);
    await settleRoute(tester);
    expect(find.byType(ViewPage), findsNothing);
    expect(find.text('Underlying Gallery'), findsOneWidget);

    await drainTimers(tester);
  });

  testWidgets(
      'double-page spread supports vertical slide-out when unzoomed, blocks when zoomed or disabled',
      (WidgetTester tester) async {
    final EhSettingService settings = await pumpHorizontalReader(
      tester,
      size: const Size(900, 700),
      columnPreference: ReaderColumnPreference.oddLeft,
      enableSlideOutPage: true,
    );
    expect(find.byType(ImagePageView), findsOneWidget);
    expect(find.byType(DoublePageView), findsOneWidget);
    expect(find.byType(ReaderVerticalSlideOutBridge), findsWidgets);

    // 1) Switch OFF -> vertical drag does not exit.
    settings.enableSlideOutPage = false;
    await tester.dragFrom(const Offset(450, 250), const Offset(0, 180));
    await settleRoute(tester);
    expect(find.byType(ViewPage), findsOneWidget);

    // 2) Switch ON, zoomed in (PhotoView scale = 2.0) -> vertical drag does not exit.
    settings.enableSlideOutPage = true;
    final PhotoView photoView = tester.widget<PhotoView>(
      find.byType(PhotoView).first,
    );
    photoView.controller!.scale = 2.0;
    await tester.pump();
    await tester.dragFrom(const Offset(450, 250), const Offset(0, 180));
    await settleRoute(tester);
    expect(find.byType(ViewPage), findsOneWidget);

    // 3) Reset zoom to 1.0 -> horizontal drag turns page rather than sliding out.
    photoView.controller!.scale = 1.0;
    await tester.pump();
    await tester.dragFrom(const Offset(600, 350), const Offset(-260, 0));
    await settleRoute(tester);
    expect(find.byType(ViewPage), findsOneWidget);

    // 4) Unzoomed vertical drag past threshold pops double-page reader!
    final TestGesture exitDrag = await tester.startGesture(
      const Offset(450, 240),
    );
    await exitDrag.moveBy(
      const Offset(0, 30),
      timeStamp: const Duration(milliseconds: 40),
    );
    await tester.pump();
    await exitDrag.moveBy(
      const Offset(0, 110),
      timeStamp: const Duration(milliseconds: 260),
    );
    await tester.pump();
    await exitDrag.up(timeStamp: const Duration(milliseconds: 280));
    await settleRoute(tester);
    expect(find.byType(ViewPage), findsNothing);
    expect(find.text('Underlying Gallery'), findsOneWidget);

    await drainTimers(tester);
  });

  testWidgets('bookFolded double-page mode supports vertical slide-out',
      (WidgetTester tester) async {
    final EhSettingService settings = await pumpHorizontalReader(
      tester,
      size: const Size(900, 700),
      columnPreference: ReaderColumnPreference.oddLeft,
      enableSlideOutPage: false,
      bookFolded: true,
    );
    expect(find.byType(DoublePageView), findsOneWidget);

    // Switch OFF -> stays in reader.
    await tester.dragFrom(const Offset(220, 240), const Offset(0, 160));
    await settleRoute(tester);
    expect(find.byType(ViewPage), findsOneWidget);

    // Switch ON -> vertical drag on spread page exits reader.
    settings.enableSlideOutPage = true;
    await tester.pump();
    expect(find.byType(ExtendedImageGesture), findsWidgets);

    final TestGesture exitDrag = await tester.startGesture(
      const Offset(220, 240),
    );
    Duration elapsed = Duration.zero;
    for (int i = 0; i < 10; i++) {
      elapsed += const Duration(milliseconds: 25);
      await exitDrag.moveBy(const Offset(0, 15), timeStamp: elapsed);
      await tester.pump();
    }
    elapsed += const Duration(milliseconds: 20);
    await exitDrag.up(timeStamp: elapsed);
    await settleRoute(tester);
    expect(find.byType(ViewPage), findsNothing);
    expect(find.text('Underlying Gallery'), findsOneWidget);

    await drainTimers(tester);
  });
}
