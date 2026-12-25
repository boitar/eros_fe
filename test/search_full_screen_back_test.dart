// Offline test doubles skip network initialization.
// ignore_for_file: must_call_super

import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/adaptive/browse_layout.dart';
import 'package:eros_fe/adaptive/native_navigation.dart';
import 'package:eros_fe/common/controller/block_controller.dart';
import 'package:eros_fe/common/controller/history_controller.dart';
import 'package:eros_fe/common/controller/quicksearch_controller.dart';
import 'package:eros_fe/common/controller/tag_controller.dart';
import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/pages/controller/fav_controller.dart';
import 'package:eros_fe/pages/controller/favorite_sel_controller.dart';
import 'package:eros_fe/pages/tab/controller/favorite/fav_search_scope.dart';
import 'package:eros_fe/pages/tab/controller/favorite/favorite_selection_controller.dart';
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/view/home_page_large.dart';
import 'package:eros_fe/pages/tab/view/list/tab_base.dart';
import 'package:eros_fe/pages/tab/view/search_page.dart';
import 'package:eros_fe/route/app_pages.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/store/db/entity/tag_translat.dart';
import 'package:eros_fe/store/hive/hive.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:logger/logger.dart';

class _FakeSettings extends EhSettingService {
  _FakeSettings({bool enableSlideOutPage = true})
      : _slideOutEnabled = enableSlideOutPage;

  bool _slideOutEnabled;

  @override
  bool get enableSlideOutPage => _slideOutEnabled;

  @override
  set enableSlideOutPage(bool val) => _slideOutEnabled = val;

  @override
  void onInit() {
    vibrate.value = false;
  }
}

class _FakeTheme extends ThemeService {
  @override
  void onInit() {}
}

class _FakeLayout extends LayoutServices {
  @override
  void onInit() {}
}

class _FakeHome extends TabHomeController {
  @override
  void onInit() {}
}

class _FakeTags extends TagController {
  @override
  void onReady() {}
}

class _FakeTagTranslations extends GetxController
    implements TagTransController {
  @override
  Future<List<TagTranslat>> getTagTranslatesLike({
    String text = '',
    int limit = 100,
  }) async =>
      const <TagTranslat>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeQuickSearch extends GetxController implements QuickSearchController {
  @override
  RxList<String> searchTextList = <String>[].obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBlockController extends BlockController {
  @override
  void onInit() {}
}

class _FakeUserController extends UserController {
  @override
  void onInit() {}
}

class _FakeHistoryController extends GetxController
    implements HistoryController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFavController extends GetxController implements FavController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFavSelectorController extends GetxController
    implements FavoriteSelectorController {
  @override
  RxList<Favcat> favcatList = <Favcat>[
    const Favcat(favId: '0', favTitle: 'Favorites 0'),
  ].obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestSearchController extends SearchPageController {
  _TestSearchController({
    required String tag,
    SearchType searchType = SearchType.normal,
    ListType initialListType = ListType.init,
    List<GalleryProvider> initialResults = const <GalleryProvider>[],
    List<TagTranslat> initialTags = const <TagTranslat>[],
    String initialQuery = '',
  }) : super(
          controllerTag: tag,
          repository: SearchRepository(searchType: searchType),
        ) {
    this.searchType = searchType;
    if (initialQuery.isNotEmpty) {
      searchTextController.text = initialQuery;
      searchText = initialQuery;
      lastSearchText = initialQuery;
    }
    currQryText = initialQuery;
    qryTags.assignAll(initialTags);
    listType = initialListType;
    if (initialListType == ListType.gallery) {
      change(initialResults, status: RxStatus.success());
    } else {
      change(<GalleryProvider>[], status: RxStatus.empty());
    }
  }

  @override
  void onInit() {}

  @override
  void onReady() {}

  @override
  Future<GalleryList?> fetchData({bool refresh = false}) async {
    return GalleryList(
      gallerys: state ?? const <GalleryProvider>[],
      nextGid: '',
      prevGid: '',
      maxPage: 1,
    );
  }
}

List<GalleryProvider> _sampleGalleries(int count) =>
    List<GalleryProvider>.generate(
      count,
      (int i) => GalleryProvider(
        gid: '${71000 + i}',
        token: 'tok$i',
        englishTitle: 'Non-H Search Result #$i',
        category: 'Non-H',
        uploader: 'uploader_$i',
        filecount: '16',
        favcat: '0',
        favTitle: 'Favorites 0',
      ),
    );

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

Future<void> _fastSingleStepSwipeRight(
  WidgetTester tester,
  Offset start, {
  double dragDx = 160.0,
}) async {
  final TestGesture gesture = await tester.startGesture(start);
  // Single jump >= kPanSlop (36px) to verify no child PanGestureRecognizer
  // steals the arena from FullScreenBackGestureDetector.
  await gesture.moveBy(
    Offset(dragDx, 0),
    timeStamp: const Duration(milliseconds: 60),
  );
  await tester.pump();
  await gesture.up(timeStamp: const Duration(milliseconds: 90));
  await _settle(tester);
}

Widget _searchPushApp({
  required String tag,
  required SearchPageController Function() buildController,
  bool split = false,
}) {
  return GetCupertinoApp(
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
              Get.put<SearchPageController>(buildController(), tag: tag);
              Navigator.of(context).push(
                GetPageRoute<void>(
                  settings: const RouteSettings(name: EHRoutes.search),
                  customTransition: AppPages.searchFullScreenBackTransition,
                  transitionDuration:
                      CupertinoRouteTransitionMixin.kTransitionDuration,
                  popGesture: false,
                  page: () => BrowsePaneScope(
                    split: split,
                    child: ControllerTagScope(
                      snapshot: ControllerTagSnapshot(searchTag: tag),
                      child: const GallerySearchPage(),
                    ),
                  ),
                ),
              );
            },
            child: const Text('Gallery List Root'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Hive.openBox<String>(searchHistoryBox, bytes: Uint8List(0));
  });

  tearDownAll(() async {
    await Hive.close();
  });

  late _FakeSettings settings;

  setUp(() {
    Logger.level = Level.off;
    Get.testMode = true;
    Global.profile = kDefProfile;
    Get.put<LocaleService>(LocaleService(), permanent: true);
    settings = _FakeSettings(enableSlideOutPage: true);
    Get.put<EhSettingService>(settings, permanent: true);
    Get.put<ThemeService>(_FakeTheme(), permanent: true);
    Get.put<LayoutServices>(_FakeLayout(), permanent: true).layoutMode =
        LayoutMode.small;
    Get.put<TabHomeController>(_FakeHome(), permanent: true);
    Get.put<TagController>(_FakeTags(), permanent: true);
    Get.put<TagTransController>(_FakeTagTranslations(), permanent: true);
    Get.put<QuickSearchController>(_FakeQuickSearch(), permanent: true);
    Get.put<BlockController>(_FakeBlockController(), permanent: true);
    Get.put<UserController>(_FakeUserController(), permanent: true);
    Get.put<HistoryController>(_FakeHistoryController(), permanent: true);
    Get.put<FavController>(_FakeFavController(), permanent: true);
    Get.put<FavoriteSelectorController>(
      _FakeFavSelectorController(),
      permanent: true,
    );
    Get.put<ControllerTagService>(ControllerTagService(), permanent: true);
    KeyboardVisibilityTesting.setVisibilityForTesting(false);
    NativeNavigationBridge.enabled.value = false;
  });

  tearDown(() {
    KeyboardVisibilityTesting.setVisibilityForTesting(false);
    NativeNavigationBridge.enabled.value = false;
    Get.reset();
  });

  test('AppPages.routes and onGenerateRoute wire EHRoutes.search for full-screen back', () {
    final GetPage<dynamic>? page = AppPages.routes.firstWhereOrNull(
      (GetPage<dynamic> r) => r.name == EHRoutes.search,
    );
    expect(page, isNotNull);
    expect(page!.customTransition, same(AppPages.searchFullScreenBackTransition));
    expect(page.popGesture, isFalse);
    expect(
      page.transitionDuration,
      CupertinoRouteTransitionMixin.kTransitionDuration,
    );

    final Route<dynamic>? generated = AppPages.onGenerateRoute(
      const RouteSettings(name: EHRoutes.search),
    );
    expect(generated, isA<GetPageRoute<dynamic>>());
    final GetPageRoute<dynamic> getRoute = generated! as GetPageRoute<dynamic>;
    expect(
      getRoute.customTransition,
      same(AppPages.searchFullScreenBackTransition),
    );
    expect(getRoute.popGesture, isFalse);
    expect(
      getRoute.transitionDuration,
      CupertinoRouteTransitionMixin.kTransitionDuration,
    );
  });

  testWidgets(
    'Search initial screen supports interior full-screen back when enabled and blocks interior swipe when disabled',
    (WidgetTester tester) async {
      const Size viewport = Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _searchPushApp(
          tag: 'init-swipe',
          buildController: () => _TestSearchController(
            tag: 'init-swipe',
            initialListType: ListType.init,
          )..searchHistory.assignAll(<String>['non-h', 'artbook']),
        ),
      );
      await tester.pumpAndSettle();

      // Enabled: interior right-swipe pops Search initial screen back to Gallery List.
      await tester.tap(find.text('Gallery List Root'));
      await _settle(tester);
      expect(find.byType(GallerySearchPage), findsOneWidget);

      await _swipeRightPastShortenedThreshold(tester, const Offset(200, 420));
      expect(find.byType(GallerySearchPage), findsNothing);
      expect(find.text('Gallery List Root'), findsOneWidget);

      // Disabled: interior right-swipe stays on Search screen, left-edge swipe pops.
      settings.enableSlideOutPage = false;
      await tester.tap(find.text('Gallery List Root'));
      await _settle(tester);
      expect(find.byType(GallerySearchPage), findsOneWidget);

      await _swipeRightPastShortenedThreshold(tester, const Offset(200, 420));
      expect(find.byType(GallerySearchPage), findsOneWidget);

      // 20pt left-edge swipe still pops using classic Cupertino threshold.
      await _swipeRightPastShortenedThreshold(
        tester,
        const Offset(10, 420),
        dragDx: 240.0,
      );
      expect(find.byType(GallerySearchPage), findsNothing);
    },
  );

  testWidgets(
    'Tag suggestions screen supports full-screen back swipe',
    (WidgetTester tester) async {
      const Size viewport = Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _searchPushApp(
          tag: 'tag-swipe',
          buildController: () => _TestSearchController(
            tag: 'tag-swipe',
            initialListType: ListType.tag,
            initialQuery: 'non',
            initialTags: <TagTranslat>[
              TagTranslat(
                namespace: 'misc',
                key: 'non-h',
                name: 'Non-H',
              ),
              TagTranslat(
                namespace: 'artist',
                key: 'sample_artist',
                name: 'Sample Artist',
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Gallery List Root'));
      await _settle(tester);
      expect(find.byType(GallerySearchPage), findsOneWidget);
      expect(find.textContaining('non-h'), findsWidgets);

      await _swipeRightPastShortenedThreshold(tester, const Offset(200, 320));
      expect(find.byType(GallerySearchPage), findsNothing);
    },
  );

  testWidgets(
    'Search results screen supports normal & fast single-step full-screen back swipe on cards while preserving vertical scroll',
    (WidgetTester tester) async {
      const Size viewport = Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _searchPushApp(
          tag: 'results-swipe',
          buildController: () => _TestSearchController(
            tag: 'results-swipe',
            initialListType: ListType.gallery,
            initialQuery: 'non-h',
            initialResults: _sampleGalleries(12),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Gallery List Root'));
      await _settle(tester);
      expect(find.byType(GallerySearchPage), findsOneWidget);

      // Vertical scroll works without popping.
      final ScrollableState scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.dragFrom(const Offset(200, 560), const Offset(0, -200));
      await _settle(tester);
      expect(find.byType(GallerySearchPage), findsOneWidget);
      expect(scrollable.position.pixels, greaterThan(40));

      // Fast single-step swipe directly over gallery result cards pops cleanly.
      await _fastSingleStepSwipeRight(tester, const Offset(200, 420));
      await tester.pumpAndSettle();
      expect(find.byType(GallerySearchPage), findsNothing);
    },
  );

  testWidgets(
    'starting full-screen back swipe dismisses focused search keyboard immediately',
    (WidgetTester tester) async {
      const Size viewport = Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.reset);

      late _TestSearchController searchCtrl;
      await tester.pumpWidget(
        _searchPushApp(
          tag: 'kb-swipe',
          buildController: () {
            searchCtrl = _TestSearchController(
              tag: 'kb-swipe',
              initialListType: ListType.init,
            );
            return searchCtrl;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Gallery List Root'));
      await _settle(tester);

      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      expect(searchCtrl.searchFocusNode.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);

      // Start interior right-swipe past slop: focus & keyboard dismiss right away.
      final TestGesture gesture =
          await tester.startGesture(const Offset(200, 460));
      await gesture.moveBy(
        const Offset(30, 0),
        timeStamp: const Duration(milliseconds: 40),
      );
      await tester.pump();
      expect(searchCtrl.searchFocusNode.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);

      await gesture.moveBy(
        const Offset(140, 0),
        timeStamp: const Duration(milliseconds: 220),
      );
      await tester.pump();
      await gesture.up(timeStamp: const Duration(milliseconds: 240));
      await _settle(tester);
      expect(find.byType(GallerySearchPage), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
    },
  );

  testWidgets(
    'favorite search disables full-screen back while multi-selecting and yields to scope segmented control',
    (WidgetTester tester) async {
      // Wide enough for the Ahem test font inside FavoriteBatchActionBar.
      const Size viewport = Size(600, 800);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.reset);

      late _TestSearchController favCtrl;
      await tester.pumpWidget(
        _searchPushApp(
          tag: 'fav-swipe',
          buildController: () {
            favCtrl = _TestSearchController(
              tag: 'fav-swipe',
              searchType: SearchType.favorite,
              initialListType: ListType.gallery,
              initialQuery: 'non-h',
              initialResults: _sampleGalleries(6),
            );
            return favCtrl;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Gallery List Root'));
      await _settle(tester);
      expect(find.byType(GallerySearchPage), findsOneWidget);

      // Horizontal drag on CupertinoSlidingSegmentedControl switches scope
      // instead of popping the route.
      final Finder segFinder = find.byType(
        CupertinoSlidingSegmentedControl<FavSearchScope>,
      );
      expect(segFinder, findsOneWidget);
      final Rect segRect = tester.getRect(segFinder);
      final TestGesture segDrag = await tester.startGesture(
        Offset(segRect.left + segRect.width * 0.125, segRect.center.dy),
      );
      await segDrag.moveBy(
        const Offset(24, 0),
        timeStamp: const Duration(milliseconds: 40),
      );
      await tester.pump();
      await segDrag.moveBy(
        Offset(segRect.width * 0.35, 0),
        timeStamp: const Duration(milliseconds: 140),
      );
      await tester.pump();
      await segDrag.up(timeStamp: const Duration(milliseconds: 180));
      await _settle(tester);
      expect(find.byType(GallerySearchPage), findsOneWidget);
      expect(favCtrl.favSearchScope.value, isNot(FavSearchScope.all));

      // Enter favorite batch multi-selection mode -> both interior AND left-edge
      // back swipes are disabled so FavoriteSwipeSelectRegion owns drags cleanly.
      final BuildContext listCtx = tester.element(
        find.byType(CustomScrollView),
      );
      final FavoriteSelectionController selection =
          FavoriteListScope.maybeOf(listCtx)!.selection!;
      selection.enter();
      await tester.pumpAndSettle();
      expect(selection.selecting.value, isTrue);

      await _swipeRightPastShortenedThreshold(
        tester,
        const Offset(240, 480),
        dragDx: 220.0,
      );
      expect(
        find.byType(GallerySearchPage),
        findsOneWidget,
        reason:
            'Full-screen back swipe must be disabled during favorite multi-select',
      );

      // Left-edge swipe (x=8) must ALSO be blocked during favorite multi-select.
      await _swipeRightPastShortenedThreshold(
        tester,
        const Offset(8, 480),
        dragDx: 340.0,
      );
      expect(
        find.byType(GallerySearchPage),
        findsOneWidget,
        reason:
            'Left-edge back swipe must also be disabled during favorite multi-select',
      );

      // Exit selection mode -> full-screen back swipe is re-enabled and pops!
      selection.exit();
      await tester.pumpAndSettle();
      expect(selection.selecting.value, isFalse);

      await _swipeRightPastShortenedThreshold(
        tester,
        const Offset(240, 480),
        dragDx: 220.0,
      );
      await tester.pumpAndSettle();
      expect(find.byType(GallerySearchPage), findsNothing);
    },
  );

  testWidgets(
    'split-pane primary stack allows swiping Search back to Gallery List while guarding empty detail root',
    (WidgetTester tester) async {
      const Size viewport = Size(1000, 760);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.reset);

      Get.find<LayoutServices>().layoutMode = LayoutMode.large;
      const AdaptiveEnvironmentSnapshot splitEnv = AdaptiveEnvironmentSnapshot(
        size: viewport,
      );

      await tester.pumpWidget(
        AdaptiveEnvironmentScope(
          snapshot: splitEnv,
          child: GetCupertinoApp(
            locale: const Locale('en'),
            supportedLocales: L10n.delegate.supportedLocales,
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              L10n.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
            ],
            home: TabHomeLarge(
              split: true,
              primaryRoot: CupertinoPageScaffold(
                child: Center(
                  child: CupertinoButton(
                    onPressed: () {
                      final tags = Get.find<ControllerTagService>();
                      final tag = tags.pushSearchPageCtrl();
                      Get.put<SearchPageController>(
                        _TestSearchController(
                          tag: tag,
                          initialListType: ListType.init,
                        ),
                        tag: tag,
                      );
                      Get.toNamed(
                        EHRoutes.search,
                        id: primaryNavigatorId,
                        preventDuplicates: false,
                      );
                    },
                    child: const Text('Split Gallery List'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await _settle(tester);

      // Push Search onto the primary list navigator in split mode.
      await tester.tap(find.text('Split Gallery List'));
      await _settle(tester);
      expect(find.byType(GallerySearchPage), findsOneWidget);

      // Swiping right inside the left pane pops Search back to Split Gallery List!
      await _swipeRightPastShortenedThreshold(tester, const Offset(180, 420));
      expect(find.byType(GallerySearchPage), findsNothing);
      expect(find.text('Split Gallery List'), findsOneWidget);

      // Push a real EHRoutes.search onto the split detail Navigator directly
      // above EHRoutes.empty and verify BOTH interior and left-edge drags are
      // blocked from exposing the empty detail pane.
      final ControllerTagService tags = Get.find<ControllerTagService>();
      final String detailTag = tags.pushSearchPageCtrl();
      Get.put<SearchPageController>(
        _TestSearchController(
          tag: detailTag,
          initialListType: ListType.init,
        ),
        tag: detailTag,
      );
      Get.toNamed(
        EHRoutes.search,
        id: detailNavigatorId,
        preventDuplicates: false,
      );
      await _settle(tester);

      final Finder detailSearchFinder = find.byType(GallerySearchPage);
      expect(detailSearchFinder, findsOneWidget);
      final Rect detailRect = tester.getRect(detailSearchFinder);
      expect(detailRect.left, greaterThan(300));

      final BuildContext detailSearchCtx = tester.element(detailSearchFinder);
      final PageRoute<dynamic> detailSearchRoute =
          ModalRoute.of(detailSearchCtx)! as PageRoute<dynamic>;
      expect(isSearchBackSafe(detailSearchCtx, detailSearchRoute), isFalse);
      expect(
        isSearchFullScreenBackEnabled(detailSearchCtx, detailSearchRoute),
        isFalse,
      );

      // Interior drag in split detail Search must NOT pop to EHRoutes.empty.
      await _swipeRightPastShortenedThreshold(
        tester,
        detailRect.center,
        dragDx: 260.0,
      );
      expect(detailSearchFinder, findsOneWidget);

      // Left-edge drag at the detail pane's start edge must ALSO NOT pop to EHRoutes.empty.
      await _swipeRightPastShortenedThreshold(
        tester,
        Offset(detailRect.left + 8, detailRect.center.dy),
        dragDx: 320.0,
      );
      expect(detailSearchFinder, findsOneWidget);
    },
  );
}
