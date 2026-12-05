// Offline fixture doubles skip controller startup network work.
// ignore_for_file: must_call_super

import 'package:eros_fe/common/controller/block_controller.dart';
import 'package:eros_fe/common/controller/image_block_controller.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/gallery/controller/all_thumbnails_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/gallery/view/all_thumbnails_page.dart';
import 'package:eros_fe/pages/gallery/view/sliver/gallery_page.dart';
import 'package:eros_fe/pages/gallery/view/thumb_box.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'support/waterfall_fixture.dart';

const _phoneSize = Size(402, 874);
const _compactFoldedSize = Size(390, 678);
const _duoFoldedWideSize = Size(466, 678);
const _inset = 50.0;
const _galleryTag = 'thumb-jump-test';

List<GalleryImage> _makeImages(int count, {int startSer = 1}) =>
    List<GalleryImage>.generate(
      count,
      (int i) => GalleryImage(
        ser: startSer + i,
        href: '/s/${startSer + i}',
        thumbWidth: 200,
        thumbHeight: 280,
      ),
    );

class _Blocks extends BlockController {
  @override
  void onInit() {}
}

class _ImageBlockController extends GetxController
    implements ImageBlockController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GalleryController extends GetxController
    implements GalleryPageController {
  _GalleryController(this.gState);

  @override
  final GalleryPageState gState;

  @override
  GalleryImage? uptImageBySer({
    required int ser,
    required ImageCallback imageCallback,
  }) => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GalleryPageState _registerGallery({
  required int loadedCount,
  int? totalCount,
  int startSer = 1,
}) {
  final filecount = totalCount ?? loadedCount;
  final images = _makeImages(loadedCount, startSer: startSer);
  final state = GalleryPageState()
    ..galleryProvider = GalleryProvider(
      gid: '10001',
      token: 'abcdef',
      url: '/g/10001/abcdef',
      englishTitle: 'Non-H test gallery',
      category: 'Non-H',
      filecount: '$filecount',
    )
    ..firstPageImage = _makeImages(loadedCount.clamp(0, 20));
  state.images.assignAll(images);
  Get.put<GalleryPageController>(_GalleryController(state), tag: _galleryTag);
  Get.put<ImageBlockController>(_ImageBlockController());
  return state;
}

Widget _host(
  Widget child, {
  required Size viewportSize,
  Size? mediaQuerySize,
}) => GetCupertinoApp(
  locale: const Locale('en'),
  supportedLocales: L10n.delegate.supportedLocales,
  localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
    L10n.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  home: MediaQuery(
    data: MediaQueryData(
      size: mediaQuerySize ?? viewportSize,
      padding: const EdgeInsets.only(top: _inset),
      viewPadding: const EdgeInsets.only(top: _inset),
    ),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: viewportSize.width,
        height: viewportSize.height,
        child: NativeNavigationScope(
          child: ControllerTagScope(
            snapshot: const ControllerTagSnapshot(galleryTag: _galleryTag),
            child: child,
          ),
        ),
      ),
    ),
  ),
);

Finder _thumbBoxForSer(int ser) => find.byWidgetPredicate(
  (Widget widget) => widget is ThumbBox && widget.galleryImage.ser == ser,
);

void main() {
  group('computeContinueThumbnailsOffset', () {
    test('returns 0 when entry does not request continuation', () {
      expect(
        computeContinueThumbnailsOffset(
          images: _makeImages(20),
          continueAfterSer: 0,
          crossAxisCount: 3,
          mainAxisStride: 220,
          maxScrollExtent: 1200,
        ),
        0.0,
      );
      expect(
        computeContinueThumbnailsOffset(
          images: _makeImages(20),
          continueAfterSer: -3,
          crossAxisCount: 3,
          mainAxisStride: 220,
          maxScrollExtent: 1200,
        ),
        0.0,
      );
    });

    test('lands on row 3 (#10) for 9 shown across 20 and 40 loaded images', () {
      for (final total in <int>[20, 40, 100]) {
        expect(
          computeContinueThumbnailsOffset(
            images: _makeImages(total),
            continueAfterSer: 9,
            crossAxisCount: 3,
            mainAxisStride: 220,
            maxScrollExtent: 2000,
          ),
          660.0,
          reason: 'loadedCount=$total',
        );
      }
    });

    test('floors row index when grid has more columns so no image is skipped', () {
      // 9 shown (#1..#9) in detail -> first unshown is #10 (index 9).
      // In a 4-column grid row 2 starts at #9 (indices 8..11: #9, #10, #11, #12).
      expect(
        computeContinueThumbnailsOffset(
          images: _makeImages(40),
          continueAfterSer: 9,
          crossAxisCount: 4,
          mainAxisStride: 200,
          maxScrollExtent: 2000,
        ),
        400.0,
      );
    });

    test('returns 0 when all loaded images are already shown or past target', () {
      expect(
        computeContinueThumbnailsOffset(
          images: _makeImages(9),
          continueAfterSer: 9,
          crossAxisCount: 3,
          mainAxisStride: 220,
          maxScrollExtent: 500,
        ),
        0.0,
      );
      expect(
        computeContinueThumbnailsOffset(
          images: _makeImages(20, startSer: 21),
          continueAfterSer: 9,
          crossAxisCount: 3,
          mainAxisStride: 220,
          maxScrollExtent: 1200,
        ),
        0.0,
      );
    });

    test('clamps to maxScrollExtent and handles empty or degenerate inputs', () {
      expect(
        computeContinueThumbnailsOffset(
          images: _makeImages(12),
          continueAfterSer: 9,
          crossAxisCount: 3,
          mainAxisStride: 220,
          maxScrollExtent: 180,
        ),
        180.0,
      );
      expect(
        computeContinueThumbnailsOffset(
          images: const <GalleryImage>[],
          continueAfterSer: 9,
          crossAxisCount: 3,
          mainAxisStride: 220,
          maxScrollExtent: 500,
        ),
        0.0,
      );
      expect(
        computeContinueThumbnailsOffset(
          images: _makeImages(20),
          continueAfterSer: 9,
          crossAxisCount: 0,
          mainAxisStride: 220,
          maxScrollExtent: 500,
        ),
        0.0,
      );
      expect(
        computeContinueThumbnailsOffset(
          images: _makeImages(20),
          continueAfterSer: 9,
          crossAxisCount: 3,
          mainAxisStride: double.nan,
          maxScrollExtent: 500,
        ),
        0.0,
      );
      expect(
        computeContinueThumbnailsOffset(
          images: _makeImages(20),
          continueAfterSer: 9,
          crossAxisCount: 3,
          mainAxisStride: 220,
          maxScrollExtent: double.infinity,
        ),
        0.0,
      );
      expect(
        computeContinueThumbnailsOffset(
          images: _makeImages(20),
          continueAfterSer: 9,
          crossAxisCount: 3,
          mainAxisStride: 220,
          maxScrollExtent: 0,
        ),
        0.0,
      );
    });
  });

  group('AllThumbnailsPage auto-jump', () {
    setUp(() {
      registerWaterfallFixture();
      NativeNavigationBridge.enabled.value = true;
      Get.find<EhSettingService>()
        ..horizontalThumbnails = false
        ..hideGalleryThumbnails = false;
      Get.delete<BlockController>();
      Get.put<BlockController>(_Blocks());
    });

    tearDown(() {
      NativeNavigationBridge.enabled.value = false;
      Get.reset();
    });

    testWidgets(
      'reads AllThumbnailsRouteArgs from nested navigator RouteSettings without GetObserver',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = _phoneSize;
        addTearDown(tester.view.reset);
        _registerGallery(loadedCount: 20);

        final nestedKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          _host(
            Navigator(
              key: nestedKey,
              onGenerateRoute: (RouteSettings settings) {
                if (settings.name == EHRoutes.galleryAllThumbnails) {
                  return CupertinoPageRoute<void>(
                    settings: settings,
                    builder: (_) => const AllThumbnailsPage(),
                  );
                }
                return CupertinoPageRoute<void>(
                  settings: settings,
                  builder: (_) => const CupertinoPageScaffold(
                    child: SizedBox.expand(),
                  ),
                );
              },
            ),
            viewportSize: _phoneSize,
          ),
        );
        await tester.pump();

        // Push via nested Navigator (no GetObserver, so Get.arguments stays null).
        nestedKey.currentState!.pushNamed(
          EHRoutes.galleryAllThumbnails,
          arguments: const AllThumbnailsRouteArgs(continueAfterSer: 9),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(Get.arguments, isNull);
        final ctrl = Get.find<AllThumbnailsPageController>(tag: _galleryTag);
        expect(ctrl.continueAfterSer, 9);
        expect(ctrl.scrollController.offset, greaterThan(500));
        expect(_thumbBoxForSer(10), findsOneWidget);

        // Pop and re-push without arguments (title tap) -> must start at #1.
        nestedKey.currentState!.pop();
        await tester.pumpAndSettle();
        nestedKey.currentState!.pushNamed(EHRoutes.galleryAllThumbnails);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        final reopened = Get.find<AllThumbnailsPageController>(
          tag: _galleryTag,
        );
        expect(reopened.continueAfterSer, 0);
        expect(reopened.scrollController.offset, 0.0);
        expect(_thumbBoxForSer(1), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('starts at #1 when opened without pull-up continuation args', (
      WidgetTester tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = _phoneSize;
      addTearDown(tester.view.reset);
      _registerGallery(loadedCount: 20);

      await tester.pumpWidget(
        _host(const AllThumbnailsPage(), viewportSize: _phoneSize),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      final ctrl = Get.find<AllThumbnailsPageController>(tag: _galleryTag);
      expect(ctrl.scrollController.offset, 0.0);
      expect(_thumbBoxForSer(1), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'lands #10 at row-0 top on 3-column phone with native bar on and off',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = _phoneSize;
        addTearDown(tester.view.reset);

        for (final nativeEnabled in <bool>[true, false]) {
          NativeNavigationBridge.enabled.value = nativeEnabled;
          _registerGallery(loadedCount: 20);

          // Baseline: row 0 (#1) top without continuation.
          await tester.pumpWidget(
            _host(const AllThumbnailsPage(), viewportSize: _phoneSize),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
          final row0Top = tester.getTopLeft(_thumbBoxForSer(1)).dy;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();

          // Pull-up continuation after #9 should place #10 at exact row0Top.
          await tester.pumpWidget(
            _host(
              const AllThumbnailsPage(
                args: AllThumbnailsRouteArgs(continueAfterSer: 9),
              ),
              viewportSize: _phoneSize,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));

          expect(_thumbBoxForSer(10), findsOneWidget);
          expect(
            tester.getTopLeft(_thumbBoxForSer(10)).dy,
            closeTo(row0Top, 0.5),
            reason: 'nativeEnabled=$nativeEnabled',
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();

          Get.delete<GalleryPageController>(tag: _galleryTag);
          Get.delete<ImageBlockController>();
        }
      },
    );

    testWidgets(
      'stays aligned at #10 on repeated pull-up after page 2 loads (40 images)',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = _compactFoldedSize;
        addTearDown(tester.view.reset);
        _registerGallery(loadedCount: 40);

        await tester.pumpWidget(
          _host(const AllThumbnailsPage(), viewportSize: _compactFoldedSize),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        final row0Top = tester.getTopLeft(_thumbBoxForSer(1)).dy;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        await tester.pumpWidget(
          _host(
            const AllThumbnailsPage(
              args: AllThumbnailsRouteArgs(continueAfterSer: 9),
            ),
            viewportSize: _compactFoldedSize,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(_thumbBoxForSer(10), findsOneWidget);
        expect(
          tester.getTopLeft(_thumbBoxForSer(10)).dy,
          closeTo(row0Top, 0.5),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'uses actual split-pane grid width instead of full window width',
      (WidgetTester tester) async {
        const windowSize = Size(1024, 768);
        const paneSize = Size(402, 768);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = windowSize;
        addTearDown(tester.view.reset);
        _registerGallery(loadedCount: 40);

        await tester.pumpWidget(
          _host(
            const AllThumbnailsPage(),
            viewportSize: paneSize,
            mediaQuerySize: windowSize,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        final row0Top = tester.getTopLeft(_thumbBoxForSer(1)).dy;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        await tester.pumpWidget(
          _host(
            const AllThumbnailsPage(
              args: AllThumbnailsRouteArgs(continueAfterSer: 9),
            ),
            viewportSize: paneSize,
            mediaQuerySize: windowSize,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(_thumbBoxForSer(10), findsOneWidget);
        expect(
          tester.getTopLeft(_thumbBoxForSer(10)).dy,
          closeTo(row0Top, 0.5),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'floors to #9 row when 4-column grid follows 9-item detail preview',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = _duoFoldedWideSize;
        addTearDown(tester.view.reset);
        _registerGallery(loadedCount: 40);

        await tester.pumpWidget(
          _host(const AllThumbnailsPage(), viewportSize: _duoFoldedWideSize),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        final row0Top = tester.getTopLeft(_thumbBoxForSer(1)).dy;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        await tester.pumpWidget(
          _host(
            const AllThumbnailsPage(
              args: AllThumbnailsRouteArgs(continueAfterSer: 9),
            ),
            viewportSize: _duoFoldedWideSize,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(_thumbBoxForSer(9), findsOneWidget);
        expect(_thumbBoxForSer(10), findsOneWidget);
        expect(tester.getTopLeft(_thumbBoxForSer(9)).dy, closeTo(row0Top, 0.5));
        expect(
          tester.getTopLeft(_thumbBoxForSer(10)).dy,
          closeTo(row0Top, 0.5),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('handles empty image list gracefully without throwing', (
      WidgetTester tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = _phoneSize;
      addTearDown(tester.view.reset);
      _registerGallery(loadedCount: 0);

      await tester.pumpWidget(
        _host(
          const AllThumbnailsPage(
            args: AllThumbnailsRouteArgs(continueAfterSer: 9),
          ),
          viewportSize: _phoneSize,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      final ctrl = Get.find<AllThumbnailsPageController>(tag: _galleryTag);
      expect(ctrl.scrollController.offset, 0.0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'ThumbTile records lastShownThumbnailSer across narrow and wide widths',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = _phoneSize;
        addTearDown(tester.view.reset);
        final state = _registerGallery(loadedCount: 20);
        final galleryCtrl = Get.find<GalleryPageController>(tag: _galleryTag);

        await tester.pumpWidget(
          _host(
            CupertinoPageScaffold(
              child: CustomScrollView(
                slivers: <Widget>[
                  ThumbTile(
                    provider: state.galleryProvider!,
                    controller: galleryCtrl,
                  ),
                ],
              ),
            ),
            viewportSize: _phoneSize,
          ),
        );
        await tester.pump();
        expect(state.lastShownThumbnailSer, 9);

        // Clearing firstPageImage resets lastShownThumbnailSer to 0.
        state.firstPageImage = const <GalleryImage>[];
        expect(state.lastShownThumbnailSer, 0);

        // Wider unfolded pane (4 cols x 3 rows = 12 thumbnails).
        const widePane = Size(580, 768);
        tester.view.physicalSize = widePane;
        state.firstPageImage = _makeImages(20);
        await tester.pumpWidget(
          _host(
            CupertinoPageScaffold(
              child: CustomScrollView(
                slivers: <Widget>[
                  ThumbTile(
                    provider: state.galleryProvider!,
                    controller: galleryCtrl,
                  ),
                ],
              ),
            ),
            viewportSize: widePane,
          ),
        );
        await tester.pump();
        expect(state.lastShownThumbnailSer, 12);

        // Also verifies horizontal mode clears lastShownThumbnailSer on build.
        final horizontalTile = ThumbTile(
          provider: state.galleryProvider!,
          controller: galleryCtrl,
          horizontal: true,
        );
        horizontalTile.build(tester.element(find.byType(ThumbTile)));
        expect(state.lastShownThumbnailSer, 0);

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });
}
