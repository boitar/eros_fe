// Offline test doubles skip network and storage initialization.
// ignore_for_file: must_call_super

import 'package:dio/dio.dart';
import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/common/controller/block_controller.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/controller/image_block_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/models/gallery_stats.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/gallery/controller/taginfo_controller.dart';
import 'package:eros_fe/pages/gallery/view/add_tags_page.dart';
import 'package:eros_fe/pages/gallery/view/all_thumbnails_page.dart';
import 'package:eros_fe/pages/gallery/view/comment_page.dart';
import 'package:eros_fe/pages/gallery/view/gallery_info_page.dart';
import 'package:eros_fe/pages/gallery/view/gallery_stats_section.dart';
import 'package:eros_fe/pages/gallery/view/sliver/slivers.dart';
import 'package:eros_fe/pages/tab/view/home_page_large.dart';
import 'package:eros_fe/route/app_pages.dart';
import 'package:eros_fe/route/full_screen_back_gesture.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/route/second_observer.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' show SelectableText, SelectionArea;
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:logger/logger.dart';
import 'package:oktoast/oktoast.dart' as oktoast;

class _FakeSettings extends EhSettingService {
  @override
  void onInit() {
    vibrate.value = false;
  }

  @override
  bool get jpnTitleInGalleryPage => false;
}

class _FakeTheme extends ThemeService {
  @override
  void onInit() {}
}

class _FakeLayout extends LayoutServices {
  @override
  void onInit() {}
}

class _FakeBlockController extends BlockController {
  @override
  void onInit() {}
}

class _FakeImageBlockController extends GetxController
    implements ImageBlockController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCacheController extends GetxController implements CacheController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDownloadController extends DownloadController {
  @override
  void onInit() {}

  @override
  void onClose() {}
}

class _FakeUserController extends UserController {
  @override
  void onInit() {}
}

class _FakeGalleryPageController extends GetxController
    implements GalleryPageController {
  _FakeGalleryPageController(this.gState);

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

List<GalleryImage> _makeImages(int count) => List<GalleryImage>.generate(
  count,
  (int i) => GalleryImage(
    ser: i + 1,
    href: '/s/${i + 1}',
    thumbWidth: 200,
    thumbHeight: 280,
  ),
);

GalleryPageState _registerGalleryFixture(String tag) {
  final GalleryPageState state = GalleryPageState()
    ..galleryProvider = const GalleryProvider(
      gid: '3104821',
      token: '9a4f2c1b8e',
      url: 'https://e-hentai.org/g/3104821/9a4f2c1b8e/',
      englishTitle: 'Non-H Offline Gallery Fixture',
      category: 'Non-H',
      uploader: 'fixture_uploader',
      filecount: '16',
    )
    ..firstPageImage = _makeImages(16);
  state.images.assignAll(_makeImages(16));
  Get.put<GalleryPageController>(_FakeGalleryPageController(state), tag: tag);
  return state;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

Future<void> _swipeRightPastShortenedThreshold(
  WidgetTester tester,
  Offset start, {
  double dragDx = 140.0,
}) async {
  final TestGesture gesture = await tester.startGesture(start);
  await gesture.moveBy(
    const Offset(20, 0),
    timeStamp: const Duration(milliseconds: 40),
  );
  await tester.pump();
  await gesture.moveBy(
    Offset(dragDx, 0),
    timeStamp: const Duration(milliseconds: 360),
  );
  await tester.pump();
  await gesture.moveBy(
    Offset.zero,
    timeStamp: const Duration(milliseconds: 620),
  );
  await gesture.up(timeStamp: const Duration(milliseconds: 640));
  await _settle(tester);
}

void main() {
  setUp(() {
    Logger.level = Level.off;
    Get.testMode = true;
    Get.put<LocaleService>(LocaleService());
    Get.put<EhSettingService>(_FakeSettings());
    Get.put<ThemeService>(_FakeTheme());
    Get.put<LayoutServices>(_FakeLayout());
    Get.put<BlockController>(_FakeBlockController());
    Get.put<ImageBlockController>(_FakeImageBlockController());
    Get.put<CacheController>(_FakeCacheController());
    Get.put<DownloadController>(_FakeDownloadController());
    Get.put<UserController>(_FakeUserController());
    Get.put<ControllerTagService>(ControllerTagService());
  });

  tearDown(Get.reset);

  test('AppPages.routes and onGenerateRoute wire all 5 gallery routes', () {
    const List<String> galleryRoutes = <String>[
      EHRoutes.galleryPage,
      EHRoutes.galleryComment,
      EHRoutes.galleryAllThumbnails,
      EHRoutes.galleryInfo,
      EHRoutes.addTag,
    ];

    for (final String name in galleryRoutes) {
      final GetPage<dynamic>? page = AppPages.routes.firstWhereOrNull(
        (GetPage<dynamic> r) => r.name == name,
      );
      expect(page, isNotNull, reason: 'Missing GetPage for $name');
      expect(
        page!.customTransition,
        isA<FullScreenBackCupertinoTransition>(),
        reason: '$name must use FullScreenBackCupertinoTransition in routes',
      );
      expect(
        page.popGesture,
        isFalse,
        reason: '$name must disable GetX legacy overlay CupertinoBackGestureDetector',
      );
      expect(
        page.transitionDuration,
        CupertinoRouteTransitionMixin.kTransitionDuration,
        reason: '$name must align transitionDuration across routes',
      );

      final Route<dynamic>? generated = AppPages.onGenerateRoute(
        RouteSettings(name: name),
      );
      expect(generated, isA<GetPageRoute<dynamic>>());
      final GetPageRoute<dynamic> getRoute =
          generated! as GetPageRoute<dynamic>;
      expect(
        getRoute.customTransition,
        isA<FullScreenBackCupertinoTransition>(),
        reason: '$name must use FullScreenBackCupertinoTransition in onGenerateRoute',
      );
      expect(getRoute.popGesture, isFalse);
      expect(
        getRoute.transitionDuration,
        CupertinoRouteTransitionMixin.kTransitionDuration,
      );
    }

    final GetPage<dynamic> readerPage = AppPages.routes.firstWhere(
      (GetPage<dynamic> r) => r.name == EHRoutes.galleryViewExt,
    );
    expect(
      readerPage.customTransition,
      isA<FullScreenBackCupertinoTransition>(),
    );
    expect(readerPage.popGesture, isFalse);
    expect(
      readerPage.transitionDuration,
      CupertinoRouteTransitionMixin.kTransitionDuration,
    );
  });

  testWidgets(
      'ThumbHorizontalList scrolls thumbnails instead of triggering full-screen back',
      (WidgetTester tester) async {
    const Size viewport = Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = viewport;
    addTearDown(tester.view.reset);

    const String tag = 'thumb-list-test';
    final GalleryPageState state = _registerGalleryFixture(tag);
    String selectedHeaderText = '';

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
        home: Builder(
          builder: (BuildContext context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () {
                  Navigator.of(context).push(
                    GetPageRoute<void>(
                      settings: const RouteSettings(name: EHRoutes.galleryPage),
                      customTransition:
                          AppPages.galleryFullScreenBackTransition,
                      popGesture: false,
                      page: () => ControllerTagScope(
                        snapshot: const ControllerTagSnapshot(galleryTag: tag),
                        child: CupertinoPageScaffold(
                          child: CustomScrollView(
                            slivers: <Widget>[
                              SliverToBoxAdapter(
                                child: SizedBox(
                                  height: 180,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 4),
                                      child: SelectionArea(
                                        onSelectionChanged:
                                            (SelectedContent? content) {
                                          selectedHeaderText =
                                              content?.plainText ?? '';
                                        },
                                        child: const Text(
                                          'Gallery Body Header Selectable Title Text',
                                          style: TextStyle(fontSize: 16),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SliverToBoxAdapter(
                                child: ThumbHorizontalList(
                                  images: state.images,
                                  gid: '3104821',
                                ),
                              ),
                              const SliverToBoxAdapter(
                                child: SizedBox(
                                  height: 1200,
                                  child: Align(
                                    alignment: Alignment.topCenter,
                                    child: Text('Gallery Scroll Tail'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Open Gallery'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Gallery'));
    await _settle(tester);

    expect(find.byType(ThumbHorizontalList), findsOneWidget);

    // 1) Scroll ThumbHorizontalList left first so there is scroll offset to drag right.
    final Finder thumbList = find.descendant(
      of: find.byType(ThumbHorizontalList),
      matching: find.byType(Scrollable),
    );
    final ScrollableState thumbScrollable = tester.state<ScrollableState>(
      thumbList,
    );
    thumbScrollable.position.jumpTo(300.0);
    await tester.pump();
    expect(thumbScrollable.position.pixels, closeTo(300.0, 1.0));

    // Drag right ON ThumbHorizontalList -> scrolls thumbnails toward 0, does NOT pop!
    final Offset thumbCenter = tester.getCenter(find.byType(ThumbHorizontalList));
    await _swipeRightPastShortenedThreshold(tester, thumbCenter, dragDx: 150.0);
    expect(find.byType(ThumbHorizontalList), findsOneWidget);
    expect(thumbScrollable.position.pixels, lessThan(250.0));

    // 2) Desktop mouse drag across real SelectionArea text (starting near left
    //    edge x=8) actually creates a text selection and does NOT pop!
    final Rect headerTextRect = tester.getRect(
      find.text('Gallery Body Header Selectable Title Text'),
    );
    final TestGesture mouse = await tester.startGesture(
      Offset(8, headerTextRect.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(const Offset(200, 0));
    await tester.pump();
    await mouse.up();
    await _settle(tester);
    expect(find.byType(ThumbHorizontalList), findsOneWidget);
    expect(selectedHeaderText.trim(), isNotEmpty);

    // 3) Vertical scroll on CustomScrollView works normally without popping.
    final ScrollableState bodyScrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    await tester.dragFrom(const Offset(200, 600), const Offset(0, -200));
    await _settle(tester);
    expect(find.byType(ThumbHorizontalList), findsOneWidget);
    expect(bodyScrollable.position.pixels, greaterThan(50.0));

    // 4) Touch right-swipe on regular gallery body pops the page.
    await _swipeRightPastShortenedThreshold(tester, const Offset(200, 600));
    expect(find.text('Open Gallery'), findsOneWidget);
    expect(find.byType(ThumbHorizontalList), findsNothing);
  });

  testWidgets(
      'GalleryStatsSection horizontal chart drag wins over GalleryInfoPage full-screen back',
      (WidgetTester tester) async {
    const Size viewport = Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = viewport;
    addTearDown(tester.view.reset);

    const String tag = 'info-stats-test';
    _registerGalleryFixture(tag);

    const GalleryStats sampleStats = GalleryStats(
      totalVisits: 128450,
      allTimeRanking: 18,
      allTimeScore: 4280,
      monthlyStats: <GalleryVisitStat>[
        GalleryVisitStat(period: 'January', visits: 12400, hits: 140000),
        GalleryVisitStat(period: 'February', visits: 36000, hits: 410000),
        GalleryVisitStat(period: 'March', visits: 18200, hits: 205000),
        GalleryVisitStat(period: 'April', visits: 22100, hits: 250000),
      ],
    );

    await tester.pumpWidget(
      oktoast.OKToast(
        child: GetCupertinoApp(
          locale: const Locale('en'),
          supportedLocales: L10n.delegate.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            L10n.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
          ],
          home: Builder(
            builder: (BuildContext context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      GetPageRoute<void>(
                        settings: const RouteSettings(
                          name: EHRoutes.galleryInfo,
                        ),
                        customTransition:
                            AppPages.gallerySubPageFullScreenBackTransition,
                        popGesture: false,
                        page: () => ControllerTagScope(
                          snapshot: const ControllerTagSnapshot(
                            galleryTag: tag,
                          ),
                          child: GalleryInfoPage(
                            statsLoader: (
                              String gid,
                              String token, {
                              bool refresh = false,
                              CancelToken? cancelToken,
                            }) async => sampleStats,
                          ),
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Info'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Info'));
    await tester.pumpAndSettle();

    expect(find.byType(GalleryInfoPage), findsOneWidget);

    // Scroll down to GalleryStatsSection and expand it.
    await tester.scrollUntilVisible(
      find.byKey(GalleryStatsSection.expandToggleKey),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(GalleryStatsSection.expandToggleKey));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(GalleryStatsSection.chartKey),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // Horizontal drag right across the chart must scrub chart (changing the
    // selected bucket index) and NOT pop GalleryInfoPage!
    int activeBucketIndex() {
      final CustomPaint paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byKey(GalleryStatsSection.chartKey),
          matching: find.byType(CustomPaint),
        ),
      );
      return (paint.painter! as GalleryStatsChartPainter).activeIndex;
    }

    final Rect chartRect = tester.getRect(
      find.byKey(GalleryStatsSection.chartKey),
    );
    // Tap first bar (left side) so bucket index is 0 before scrubbing right.
    await tester.tapAt(Offset(chartRect.left + 44, chartRect.center.dy));
    await tester.pumpAndSettle();
    final int beforeBucket = activeBucketIndex();

    await _swipeRightPastShortenedThreshold(
      tester,
      Offset(chartRect.left + 44, chartRect.center.dy),
      dragDx: chartRect.width - 70,
    );
    expect(find.byType(GalleryInfoPage), findsOneWidget);
    expect(activeBucketIndex(), greaterThan(beforeBucket));

    // Touch right-swipe outside chart (top area of GalleryInfoPage) pops!
    await _swipeRightPastShortenedThreshold(tester, const Offset(180, 120));
    expect(find.text('Open Info'), findsOneWidget);
    expect(find.byType(GalleryInfoPage), findsNothing);
  });

  testWidgets(
      'mouse drag across SelectableText from left edge and interior selects text without popping',
      (WidgetTester tester) async {
    const Size viewport = Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = viewport;
    addTearDown(tester.view.reset);

    _registerGalleryFixture('selectable-text-test');
    TextSelection latestSelection = const TextSelection.collapsed(offset: -1);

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
        home: Builder(
          builder: (BuildContext context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () {
                  Navigator.of(context).push(
                    GetPageRoute<void>(
                      settings: const RouteSettings(
                        name: EHRoutes.galleryInfo,
                      ),
                      customTransition:
                          AppPages.gallerySubPageFullScreenBackTransition,
                      popGesture: false,
                      page: () => CupertinoPageScaffold(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: SelectableText(
                              'Selectable gallery metadata value for mouse drag',
                              style: const TextStyle(fontSize: 16),
                              onSelectionChanged: (
                                TextSelection selection,
                                SelectionChangedCause? _,
                              ) {
                                latestSelection = selection;
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Open Selectable'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Selectable'));
    await _settle(tester);

    expect(find.byType(SelectableText), findsOneWidget);
    final Rect textRect = tester.getRect(find.byType(SelectableText));

    // Left-edge mouse drag (starting at x=8 inside 20pt edge strip) selects text and does NOT pop.
    final TestGesture edgeMouse = await tester.startGesture(
      Offset(8, textRect.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await edgeMouse.moveBy(const Offset(180, 0));
    await tester.pump();
    await edgeMouse.up();
    await _settle(tester);

    expect(find.byType(SelectableText), findsOneWidget);
    expect(latestSelection.isCollapsed, isFalse);

    // Interior mouse drag selects text and does NOT pop.
    latestSelection = const TextSelection.collapsed(offset: -1);
    final TestGesture interiorMouse = await tester.startGesture(
      Offset(120, textRect.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await interiorMouse.moveBy(const Offset(160, 0));
    await tester.pump();
    await interiorMouse.up();
    await _settle(tester);

    expect(find.byType(SelectableText), findsOneWidget);
    expect(latestSelection.isCollapsed, isFalse);
  });

  testWidgets(
      'CommentPage, AllThumbnailsPage, and AddTagPage follow enableSlideOutPage dynamically',
      (WidgetTester tester) async {
    const Size viewport = Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = viewport;
    addTearDown(tester.view.reset);

    const String tag = 'subpages-test';
    _registerGalleryFixture(tag);
    final EhSettingService settings = Get.find<EhSettingService>();
    final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      GetCupertinoApp(
        navigatorKey: navKey,
        locale: const Locale('en'),
        supportedLocales: L10n.delegate.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          L10n.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
        ],
        home: const CupertinoPageScaffold(
          child: Center(child: Text('Gallery Root')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> pushSubpage(String routeName, Widget page) async {
      if (routeName == EHRoutes.addTag) {
        Get.lazyPut<TagInfoController>(
          () => TagInfoController(galleryTag: tag),
          tag: tag,
        );
      }
      navKey.currentState!.push(
        GetPageRoute<void>(
          settings: RouteSettings(name: routeName),
          customTransition: AppPages.gallerySubPageFullScreenBackTransition,
          popGesture: false,
          page: () => ControllerTagScope(
            snapshot: const ControllerTagSnapshot(galleryTag: tag),
            child: page,
          ),
        ),
      );
      await _settle(tester);
    }

    for (final (String routeName, Widget page, Type pageType)
        in <(String, Widget, Type)>[
      (EHRoutes.galleryComment, const CommentPage(), CommentPage),
      (
        EHRoutes.galleryAllThumbnails,
        const AllThumbnailsPage(),
        AllThumbnailsPage,
      ),
      (EHRoutes.addTag, const AddTagPage(), AddTagPage),
    ]) {
      settings.enableSlideOutPage = false;
      await pushSubpage(routeName, page);
      expect(find.byType(pageType), findsOneWidget);

      // With switch OFF, mid-screen swipe must not pop.
      await _swipeRightPastShortenedThreshold(tester, const Offset(200, 420));
      expect(find.byType(pageType), findsOneWidget);

      // Toggle switch ON dynamically -> mid-screen swipe now pops!
      settings.enableSlideOutPage = true;
      await _swipeRightPastShortenedThreshold(tester, const Offset(200, 420));
      expect(find.byType(pageType), findsNothing);
      expect(find.text('Gallery Root'), findsOneWidget);
    }
  });

  testWidgets(
      'AdaptiveTabNavigator: split blocks GalleryPage->EmptyPage, allows subpage->GalleryPage; single-column reveals primary list during drag',
      (WidgetTester tester) async {
    final EhSettingService settings = Get.find<EhSettingService>();
    settings.enableSlideOutPage = true;
    final LayoutServices layout = Get.find<LayoutServices>();
    final ValueNotifier<AdaptiveEnvironmentSnapshot> geometry =
        ValueNotifier<AdaptiveEnvironmentSnapshot>(
          const AdaptiveEnvironmentSnapshot(size: Size(900, 650)),
        );
    addTearDown(geometry.dispose);

    const String tag = 'split-pane-test';
    _registerGalleryFixture(tag);
    Get.find<ControllerTagService>().pushPageCtrl(gid: '3104821', unique: false);

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = geometry.value.size;
    addTearDown(tester.view.reset);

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
        home: ValueListenableBuilder<AdaptiveEnvironmentSnapshot>(
          valueListenable: geometry,
          builder: (_, AdaptiveEnvironmentSnapshot env, Widget? _) {
            layout.layoutMode = env.isSplit ? LayoutMode.large : LayoutMode.small;
            return AdaptiveEnvironmentScope(
              snapshot: env,
              child: TabHomeLarge(
                split: env.isSplit,
                primaryRoot: const CupertinoPageScaffold(
                  child: Center(child: Text('Primary List Pane')),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Push a gallery route directly into AdaptiveTabNavigator's detail stack.
    // Note: AdaptiveTabNavigator._generateRoute looks up AppPages.routes for
    // named routes; here we push EHRoutes.galleryComment / EHRoutes.galleryPage
    // style routes through Navigator.pushNamed to verify _generateRoute wiring.
    final NavigatorState detailNav =
        Get.nestedKey(detailNavigatorId)!.currentState!;

    // Push GalleryPage-equivalent route with galleryFullScreenBackTransition
    // on top of EmptyPage in split mode.
    detailNav.push(
      GetPageRoute<void>(
        settings: const RouteSettings(name: EHRoutes.galleryPage),
        customTransition: AppPages.galleryFullScreenBackTransition,
        popGesture: false,
        showCupertinoParallax: false,
        page: () => const CupertinoPageScaffold(
          child: Center(child: Text('Detail Gallery')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Detail Gallery'), findsOneWidget);
    expect(SecondNavigatorObserver().history, hasLength(2));

    // 1) In split mode, mid-screen right swipe on Detail Gallery must NOT pop
    //    to EmptyPage!
    final Offset detailCenter = tester.getCenter(find.text('Detail Gallery'));
    await _swipeRightPastShortenedThreshold(tester, detailCenter, dragDx: 180.0);
    expect(find.text('Detail Gallery'), findsOneWidget);
    expect(SecondNavigatorObserver().history, hasLength(2));

    // 2) Push CommentPage through AdaptiveTabNavigator._generateRoute by name!
    Get.put<GalleryPageController>(
      _FakeGalleryPageController(
        GalleryPageState()
          ..galleryProvider = const GalleryProvider(
            gid: '3104821',
            englishTitle: 'Non-H',
            filecount: '4',
          ),
      ),
      tag: pageCtrlTag,
    );
    detailNav.pushNamed(EHRoutes.galleryComment);
    await tester.pumpAndSettle();
    expect(find.byType(CommentPage), findsOneWidget);

    // Verify AdaptiveTabNavigator._generateRoute forwarded customTransition & popGesture: false!
    final Route<dynamic> commentRoute = SecondNavigatorObserver().history.last;
    expect(commentRoute, isA<GetPageRoute<dynamic>>());
    expect(
      (commentRoute as GetPageRoute<dynamic>).customTransition,
      isA<FullScreenBackCupertinoTransition>(),
    );
    expect(commentRoute.popGesture, isFalse);

    // In split mode, mid-screen right swipe on CommentPage DOES pop back to Detail Gallery!
    final Offset commentCenter = tester.getCenter(find.byType(CommentPage));
    await _swipeRightPastShortenedThreshold(tester, commentCenter, dragDx: 180.0);
    expect(find.byType(CommentPage), findsNothing);
    expect(find.text('Detail Gallery'), findsOneWidget);

    // 3) Switch to single-column mode (390x844): Primary List Pane is offstage
    //    while Detail Gallery settles, and reveals live during mid-screen drag!
    tester.view.physicalSize = const Size(390, 844);
    geometry.value = const AdaptiveEnvironmentSnapshot(size: Size(390, 844));
    await tester.pumpAndSettle();
    expect(find.text('Primary List Pane'), findsNothing);
    expect(find.text('Detail Gallery'), findsOneWidget);

    final TestGesture drag = await tester.startGesture(const Offset(200, 400));
    await drag.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 40),
    );
    await tester.pump();
    await drag.moveBy(
      const Offset(120, 0),
      timeStamp: const Duration(milliseconds: 220),
    );
    await tester.pump();
    // Primary List Pane is uncovered live while dragging Detail Gallery!
    expect(find.text('Primary List Pane'), findsOneWidget);

    await drag.up(timeStamp: const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    expect(find.text('Detail Gallery'), findsNothing);
    expect(find.text('Primary List Pane'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
