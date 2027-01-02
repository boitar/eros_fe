// Offline test doubles skip network initialization.
// ignore_for_file: must_call_super

import 'dart:async';

import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/adaptive/browse_layout.dart';
import 'package:eros_fe/adaptive/native_navigation.dart';
import 'package:eros_fe/adaptive/tab_navigation.dart';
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
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/view/list/tab_base.dart';
import 'package:eros_fe/pages/tab/view/search_page.dart';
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

class _TestSearchController extends SearchPageController {
  _TestSearchController({
    required String tag,
    super.repository,
    this.fakeResults = const <GalleryProvider>[],
    this.fetchOverride,
  }) : super(controllerTag: tag);

  final List<GalleryProvider> fakeResults;
  final Future<GalleryList?> Function(String query)? fetchOverride;
  final List<String> fetchedQueries = <String>[];

  @override
  void onInit() {}

  @override
  Future<void> firstLoad() async {
    await super.firstLoad();
  }

  @override
  Future<GalleryList?> fetchData({bool refresh = false}) async {
    fetchedQueries.add(searchText);
    if (fetchOverride != null) {
      return fetchOverride!(searchText);
    }
    return GalleryList(
      gallerys: fakeResults,
      nextGid: '',
      prevGid: '',
      maxPage: 1,
    );
  }
}

class _ZhLocaleService extends LocaleService {
  @override
  bool get isLanguageCodeZh => true;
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

List<GalleryProvider> _sampleGalleries(int count) => List<GalleryProvider>.generate(
      count,
      (int i) => GalleryProvider(
        gid: '${90000 + i}',
        token: 'tok$i',
        englishTitle: 'Non-H Sample Gallery #$i',
        category: 'Non-H',
        uploader: 'sample_uploader',
        filecount: '12',
      ),
    );

void _registerCoreServices() {
  Logger.level = Level.off;
  Get.testMode = true;
  Global.profile = kDefProfile;
  Get.put<LocaleService>(_ZhLocaleService());
  Get.put<EhSettingService>(_FakeSettings());
  Get.put<ThemeService>(_FakeTheme());
  Get.put<LayoutServices>(_FakeLayout()).layoutMode = LayoutMode.small;
  Get.put<TabHomeController>(_FakeHome());
  Get.put<TagController>(_FakeTags());
  Get.put<TagTransController>(_FakeTagTranslations());
  Get.put<QuickSearchController>(_FakeQuickSearch());
  Get.put<BlockController>(_FakeBlockController());
  Get.put<UserController>(_FakeUserController());
  Get.put<HistoryController>(_FakeHistoryController());
  Get.put<FavController>(_FakeFavController());
  Get.put<ControllerTagService>(ControllerTagService());
}

Widget _app({required Widget home}) => GetCupertinoApp(
      locale: const Locale('en'),
      supportedLocales: L10n.delegate.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        L10n.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
      ],
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Hive.openBox<String>(searchHistoryBox, bytes: Uint8List(0));
  });

  tearDownAll(() async {
    await Hive.close();
  });

  setUp(() {
    _registerCoreServices();
    KeyboardVisibilityTesting.setVisibilityForTesting(false);
    NativeNavigationBridge.enabled.value = false;
  });

  tearDown(() {
    KeyboardVisibilityTesting.setVisibilityForTesting(false);
    NativeNavigationBridge.enabled.value = false;
    Get.reset();
  });

  testWidgets(
    'repeated searches preserve query text, keep clear button synced with placeholder, and dismiss keyboard on submit',
    (WidgetTester tester) async {
      final controller = Get.put<SearchPageController>(
        _TestSearchController(
          tag: 'repeat-search',
          repository: SearchRepository(),
          fakeResults: _sampleGalleries(3),
        ),
        tag: 'repeat-search',
      ) as _TestSearchController;

      await tester.pumpWidget(
        _app(
          home: const ControllerTagScope(
            snapshot: ControllerTagSnapshot(searchTag: 'repeat-search'),
            child: GallerySearchPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pageContext = tester.element(find.byType(GallerySearchPage));
      final clearLabel = L10n.of(pageContext).sp_clear_text;
      final placeholderText = L10n.of(pageContext).sp_search_placeholder;

      final textFieldFinder = find.byType(CupertinoTextField);
      final clearBtnFinder = find.byWidgetPredicate(
        (Widget w) => w is Semantics && w.properties.label == clearLabel,
      );
      final placeholderFinder = find.byWidgetPredicate(
        (Widget w) =>
            w is Visibility &&
            w.child is SizedBox &&
            find
                .descendant(
                  of: find.byWidget(w),
                  matching: find.text(placeholderText),
                )
                .evaluate()
                .isNotEmpty,
      );

      // Initially empty: placeholder visible, clear button absent.
      expect(tester.widget<Visibility>(placeholderFinder).visible, isTrue);
      expect(clearBtnFinder, findsNothing);

      // 1st search: focus, enter text, submit via keyboard search action.
      await tester.tap(textFieldFinder);
      await tester.pump();
      expect(controller.searchFocusNode.hasFocus, isTrue);

      await tester.enterText(textFieldFinder, 'first query');
      await tester.pump();
      expect(tester.widget<Visibility>(placeholderFinder).visible, isFalse);
      expect(clearBtnFinder, findsOneWidget);

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(controller.searchFocusNode.hasFocus, isFalse);
      expect(controller.searchTextController.text, 'first query');
      expect(controller.listType, ListType.gallery);
      expect(controller.fetchedQueries, <String>['first query']);
      expect(tester.widget<Visibility>(placeholderFinder).visible, isFalse);
      expect(clearBtnFinder, findsOneWidget);

      // Waiting past 500ms debounce must keep results and query text intact.
      await tester.pump(const Duration(milliseconds: 600));
      expect(controller.listType, ListType.gallery);
      expect(controller.searchTextController.text, 'first query');

      // Clear text: both placeholder and clear button flip in lockstep.
      await tester.tap(clearBtnFinder);
      await tester.pump();
      expect(controller.searchTextController.text, isEmpty);
      expect(tester.widget<Visibility>(placeholderFinder).visible, isTrue);
      expect(clearBtnFinder, findsNothing);

      // 2nd search (quick submit before 500ms debounce): text must remain
      // intact, results must stay visible after debounce, keyboard must hide.
      await tester.tap(textFieldFinder);
      await tester.pump();
      expect(controller.searchFocusNode.hasFocus, isTrue);

      await tester.enterText(textFieldFinder, 'second query');
      await tester.pump();
      expect(tester.widget<Visibility>(placeholderFinder).visible, isFalse);
      expect(clearBtnFinder, findsOneWidget);

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(controller.searchFocusNode.hasFocus, isFalse);
      expect(controller.searchTextController.text, 'second query');
      expect(controller.listType, ListType.gallery);
      expect(controller.fetchedQueries, <String>['first query', 'second query']);
      expect(tester.widget<Visibility>(placeholderFinder).visible, isFalse);
      expect(clearBtnFinder, findsOneWidget);

      // 3rd search replacing text directly without clearing first.
      await tester.tap(textFieldFinder);
      await tester.pump();
      expect(controller.searchFocusNode.hasFocus, isTrue);

      await tester.enterText(textFieldFinder, 'third query');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(controller.searchFocusNode.hasFocus, isFalse);
      expect(controller.searchTextController.text, 'third query');
      expect(controller.listType, ListType.gallery);
      expect(
        controller.fetchedQueries,
        <String>['first query', 'second query', 'third query'],
      );
      expect(tester.widget<Visibility>(placeholderFinder).visible, isFalse);
      expect(clearBtnFinder, findsOneWidget);
    },
  );

  testWidgets(
    'SearchTextFieldIn keeps keyboardType stable across keyboard visibility toggles and resists external Get deletion',
    (WidgetTester tester) async {
      final keyboardInsets = ValueNotifier<EdgeInsets>(EdgeInsets.zero);
      addTearDown(keyboardInsets.dispose);

      final controller = Get.put<SearchPageController>(
        _TestSearchController(
          tag: 'stable-field',
          repository: SearchRepository(),
        ),
        tag: 'stable-field',
      );

      final textInputMethods = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.textInput,
        (MethodCall call) async {
          textInputMethods.add(call.method);
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.textInput,
          null,
        );
      });

      await tester.pumpWidget(
        _app(
          home: ValueListenableBuilder<EdgeInsets>(
            valueListenable: keyboardInsets,
            builder: (BuildContext context, EdgeInsets insets, Widget? child) {
              return MediaQuery(
                data: MediaQueryData(
                  size: const Size(390, 844),
                  viewInsets: insets,
                ),
                child: child!,
              );
            },
            child: const ControllerTagScope(
              snapshot: ControllerTagSnapshot(searchTag: 'stable-field'),
              child: GallerySearchPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final fieldBefore = tester.widget<CupertinoTextField>(
        find.byType(CupertinoTextField),
      );
      expect(fieldBefore.maxLines, 1);
      expect(fieldBefore.keyboardType, TextInputType.text);

      controller.searchFocusNode.requestFocus();
      controller.searchTextController.text = 'hakutamayu';
      await tester.pump();

      textInputMethods.clear();
      keyboardInsets.value = const EdgeInsets.only(bottom: 300);
      KeyboardVisibilityTesting.setVisibilityForTesting(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final fieldExpanded = tester.widget<CupertinoTextField>(
        find.byType(CupertinoTextField),
      );
      expect(fieldExpanded.maxLines, isNull);
      expect(fieldExpanded.keyboardType, TextInputType.text);
      expect(
        textInputMethods,
        isNot(contains('TextInput.updateConfig')),
        reason:
            'Opening keyboard must not trigger mid-session TextInput.updateConfig on iOS',
      );

      // Even if a replacement controller with the same tag is registered in Get
      // externally, the mounted GallerySearchPage keeps using its owned
      // controller so text, focusNode, and clear button never desync.
      final replacement = _TestSearchController(
        tag: 'stable-field',
        repository: SearchRepository(),
      );
      Get.replace<SearchPageController>(replacement, tag: 'stable-field');
      keyboardInsets.value = EdgeInsets.zero;
      KeyboardVisibilityTesting.setVisibilityForTesting(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final fieldAfter = tester.widget<CupertinoTextField>(
        find.byType(CupertinoTextField),
      );
      expect(fieldAfter.controller, same(controller.searchTextController));
      expect(fieldAfter.focusNode, same(controller.searchFocusNode));
      expect(fieldAfter.controller!.text, 'hakutamayu');

      // Unmounting the page must not delete the newer replacement instance.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(Get.isRegistered<SearchPageController>(tag: 'stable-field'), isTrue);
      expect(
        Get.find<SearchPageController>(tag: 'stable-field'),
        same(replacement),
      );
      Get.delete<SearchPageController>(tag: 'stable-field');
    },
  );

  testWidgets(
    'scrolling search results dismisses focus and keyboard via onDrag',
    (WidgetTester tester) async {
      final controller = Get.put<SearchPageController>(
        _TestSearchController(
          tag: 'scroll-dismiss',
          repository: SearchRepository(),
          fakeResults: _sampleGalleries(20),
        ),
        tag: 'scroll-dismiss',
      );
      controller.searchHistory.assignAll(
        List<String>.generate(25, (int i) => 'recent query $i'),
      );

      await tester.pumpWidget(
        _app(
          home: const ControllerTagScope(
            snapshot: ControllerTagSnapshot(searchTag: 'scroll-dismiss'),
            child: GallerySearchPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      expect(
        scrollView.keyboardDismissBehavior,
        ScrollViewKeyboardDismissBehavior.onDrag,
      );

      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      expect(controller.searchFocusNode.hasFocus, isTrue);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(controller.searchFocusNode.hasFocus, isFalse);
    },
  );

  testWidgets(
    'leaving GallerySearchPage releases focus without leaking keyboard to pushed routes or disturbing foreground inputs',
    (WidgetTester tester) async {
      final controller = Get.put<SearchPageController>(
        _TestSearchController(
          tag: 'route-dismiss',
          repository: SearchRepository(),
        ),
        tag: 'route-dismiss',
      );
      final foregroundFocus = FocusNode();
      final foregroundText = TextEditingController();
      addTearDown(() {
        foregroundFocus.dispose();
        foregroundText.dispose();
      });

      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _app(
          home: Navigator(
            key: navKey,
            onGenerateRoute: (RouteSettings settings) => CupertinoPageRoute<void>(
              settings: settings,
              builder: (_) => const ControllerTagScope(
                snapshot: ControllerTagSnapshot(searchTag: 'route-dismiss'),
                child: GallerySearchPage(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Focus the search field, then push a gallery-detail-like route.
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      expect(controller.searchFocusNode.hasFocus, isTrue);

      navKey.currentState!.push(
        CupertinoPageRoute<void>(
          builder: (_) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoTextField(
                key: const ValueKey<String>('detail.commentField'),
                controller: foregroundText,
                focusNode: foregroundFocus,
                placeholder: 'Detail comment field',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Search focus must be released immediately on route cover.
      expect(controller.searchFocusNode.hasFocus, isFalse);

      // Focusing a text field on the foreground route must NOT be cancelled by
      // the covered background GallerySearchPage.
      await tester.tap(
        find.byKey(const ValueKey<String>('detail.commentField')),
      );
      await tester.pumpAndSettle();
      expect(foregroundFocus.hasFocus, isTrue);
    },
  );

  testWidgets(
    'covering GallerySearchPage via single-column detail stack releases search focus',
    (WidgetTester tester) async {
      final controller = Get.put<SearchPageController>(
        _TestSearchController(
          tag: 'detail-cover-search',
          repository: SearchRepository(),
        ),
        tag: 'detail-cover-search',
      );
      final stack = TabNavigationStack('gallery', 101, 102);

      await tester.pumpWidget(
        _app(
          home: TabNavigationScope(
            stack: stack,
            child: const BrowsePaneScope(
              split: false,
              child: ControllerTagScope(
                snapshot: ControllerTagSnapshot(
                  searchTag: 'detail-cover-search',
                ),
                child: GallerySearchPage(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      expect(controller.searchFocusNode.hasFocus, isTrue);

      // Simulate detail navigator pushing empty root + gallery route on top.
      final emptyRoute = CupertinoPageRoute<void>(
        settings: const RouteSettings(name: '/empty'),
        builder: (_) => const SizedBox.shrink(),
      );
      final detailRoute = CupertinoPageRoute<void>(
        settings: const RouteSettings(name: '/galleryPage'),
        builder: (_) => const SizedBox.shrink(),
      );
      stack.detailObserver.didPush(emptyRoute, null);
      stack.detailObserver.didPush(detailRoute, emptyRoute);
      await tester.pumpAndSettle();

      expect(stack.detailOnTop, isTrue);
      expect(controller.searchFocusNode.hasFocus, isFalse);
    },
  );

  testWidgets(
    'opening a second GallerySearchPage after closing the first keeps text and releases focus cleanly',
    (WidgetTester tester) async {
      final navKey = GlobalKey<NavigatorState>();
      var nextTag = 0;

      Future<void> openSearch() async {
        final tag = 'seq-${++nextTag}';
        Get.lazyPut<SearchPageController>(
          () => _TestSearchController(
            tag: tag,
            repository: SearchRepository(),
            fakeResults: _sampleGalleries(2),
          ),
          tag: tag,
        );
        await navKey.currentState!.push(
          CupertinoPageRoute<void>(
            builder: (_) => ControllerTagScope(
              snapshot: ControllerTagSnapshot(searchTag: tag),
              child: const GallerySearchPage(),
            ),
          ),
        );
      }

      await tester.pumpWidget(
        _app(
          home: Navigator(
            key: navKey,
            onGenerateRoute: (_) => CupertinoPageRoute<void>(
              builder: (_) => CupertinoPageScaffold(
                child: Center(
                  child: CupertinoButton(
                    onPressed: openSearch,
                    child: const Text('Open Search'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1st search page session.
      await tester.tap(find.text('Open Search'));
      await tester.pumpAndSettle();
      final ctrl1 = Get.find<SearchPageController>(tag: 'seq-1');
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      await tester.enterText(find.byType(CupertinoTextField), 'session one');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(ctrl1.searchTextController.text, 'session one');
      expect(ctrl1.searchFocusNode.hasFocus, isFalse);

      // Pop 1st search page.
      navKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(Get.isRegistered<SearchPageController>(tag: 'seq-1'), isFalse);

      // 2nd search page session.
      await tester.tap(find.text('Open Search'));
      await tester.pumpAndSettle();
      final ctrl2 = Get.find<SearchPageController>(tag: 'seq-2');
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      await tester.enterText(find.byType(CupertinoTextField), 'session two');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(ctrl2.searchTextController.text, 'session two');
      expect(ctrl2.searchFocusNode.hasFocus, isFalse);

      // Pop 2nd search page while re-focused -> no leaked keyboard on home page.
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      expect(ctrl2.searchFocusNode.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      navKey.currentState!.pop();
      await tester.pump();
      expect(ctrl2.searchFocusNode.hasFocus, isFalse);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(
        FocusManager.instance.primaryFocus,
        anyOf(isNull, isA<FocusScopeNode>()),
      );
      expect(Get.isRegistered<SearchPageController>(tag: 'seq-2'), isFalse);
    },
  );

  testWidgets(
    'clearText immediately returns to ListType.init across debounce and ignores late in-flight results',
    (WidgetTester tester) async {
      Completer<GalleryList?>? pendingFetch;
      final controller = Get.put<SearchPageController>(
        _TestSearchController(
          tag: 'clear-init-test',
          repository: SearchRepository(),
          fetchOverride: (String query) {
            final pending = pendingFetch;
            if (pending != null) {
              return pending.future;
            }
            return Future<GalleryList?>.value(
              GalleryList(
                gallerys: _sampleGalleries(2),
                nextGid: '',
                prevGid: '',
                maxPage: 1,
              ),
            );
          },
        ),
        tag: 'clear-init-test',
      ) as _TestSearchController;

      await tester.pumpWidget(
        _app(
          home: const ControllerTagScope(
            snapshot: ControllerTagSnapshot(searchTag: 'clear-init-test'),
            child: GallerySearchPage(),
          ),
        ),
      );
      controller.onReady();
      await tester.pumpAndSettle();

      final pageContext = tester.element(find.byType(GallerySearchPage));
      final clearLabel = L10n.of(pageContext).sp_clear_text;
      final clearBtnFinder = find.byWidgetPredicate(
        (Widget w) => w is Semantics && w.properties.label == clearLabel,
      );

      // 1) Tag suggestion view -> tapping clear returns immediately to
      //    ListType.init and stays there past the 500ms debounce window.
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      await tester.enterText(find.byType(CupertinoTextField), 'tagprefix');
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await tester.pump(const Duration(milliseconds: 550));
      expect(controller.listType, ListType.tag);

      await tester.tap(clearBtnFinder);
      await tester.pump();
      expect(controller.searchTextController.text, isEmpty);
      expect(controller.listType, ListType.init);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await tester.pump(const Duration(milliseconds: 550));
      expect(controller.listType, ListType.init);

      // 2) Completed search -> tapping clear returns immediately to ListType.init
      //    and stays there past the 500ms debounce window.
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      await tester.enterText(find.byType(CupertinoTextField), 'completed query');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(controller.listType, ListType.gallery);
      expect(controller.state, hasLength(2));

      await tester.tap(clearBtnFinder);
      await tester.pump();
      expect(controller.searchTextController.text, isEmpty);
      expect(controller.listType, ListType.init);
      expect(controller.qryTags, isEmpty);

      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await tester.pump(const Duration(milliseconds: 550));
      expect(controller.listType, ListType.init);

      // 3) In-flight search -> clearText cancels & bumps generation so a late
      //    response never overwrites the cleared ListType.init view.
      pendingFetch = Completer<GalleryList?>();
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      await tester.enterText(find.byType(CupertinoTextField), 'slow query');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(controller.listType, ListType.gallery);
      expect(controller.status.isLoading, isTrue);

      controller.clearText();
      await tester.pump();
      expect(controller.listType, ListType.init);
      expect(controller.searchTextController.text, isEmpty);

      // Complete the stale request after clearText().
      pendingFetch.complete(
        GalleryList(
          gallerys: _sampleGalleries(5),
          nextGid: 'next-stale',
          prevGid: '',
          maxPage: 2,
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await tester.pump(const Duration(milliseconds: 550));
      expect(controller.listType, ListType.init);
      expect(controller.nextGid, isEmpty);
      expect(controller.state?.length ?? 0, isNot(5));
    },
  );

  testWidgets(
    'gallery URL detection clears immediately on edit and discards stale async canLaunch results',
    (WidgetTester tester) async {
      const urlLauncherChannel = MethodChannel(
        'plugins.flutter.io/url_launcher',
      );
      Completer<bool>? pendingCanLaunch;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        urlLauncherChannel,
        (MethodCall call) async {
          if (call.method == 'canLaunch') {
            final pending = pendingCanLaunch;
            if (pending != null) {
              return pending.future;
            }
            return true;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          urlLauncherChannel,
          null,
        );
      });

      final controller = Get.put<SearchPageController>(
        _TestSearchController(
          tag: 'url-stale-test',
          repository: SearchRepository(),
        ),
        tag: 'url-stale-test',
      );

      await tester.pumpWidget(
        _app(
          home: const ControllerTagScope(
            snapshot: ControllerTagSnapshot(searchTag: 'url-stale-test'),
            child: GallerySearchPage(),
          ),
        ),
      );
      controller.onReady();
      await tester.pumpAndSettle();

      final pageContext = tester.element(find.byType(GallerySearchPage));
      final openLinkLabel = L10n.of(pageContext).sp_open_link;
      final openLinkBtnFinder = find.byWidgetPredicate(
        (Widget w) => w is Semantics && w.properties.label == openLinkLabel,
      );

      // Part A: Detect gallery URL after debounce, then edit immediately ->
      // textIsGalleryUrl and jump button clear right away (no 500ms stale window).
      controller.searchTextController.text =
          'https://e-hentai.org/g/123456/abcdef1234/';
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pumpAndSettle();
      expect(controller.textIsGalleryUrl, isTrue);
      expect(openLinkBtnFinder, findsOneWidget);

      controller.searchTextController.text = 'plain keyword';
      await tester.pump();
      expect(controller.textIsGalleryUrl, isFalse);
      expect(openLinkBtnFinder, findsNothing);

      // Flush pending debounce timer from 'plain keyword'.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await tester.pump(const Duration(milliseconds: 550));

      // Part B: In-flight canLaunch resolves AFTER text changed -> must not
      // flip textIsGalleryUrl back to true for the newer non-URL query.
      pendingCanLaunch = Completer<bool>();
      controller.searchTextController.text =
          'https://e-hentai.org/g/999999/deadbeef00/';
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await tester.pump(const Duration(milliseconds: 550));

      controller.searchTextController.text = 'not a url';
      await tester.pump();
      pendingCanLaunch.complete(true);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await tester.pump(const Duration(milliseconds: 550));
      expect(controller.textIsGalleryUrl, isFalse);
      expect(openLinkBtnFinder, findsNothing);
    },
  );

  testWidgets(
    'single-column GallerySearchPage on detail stack (tag search from gallery detail) keeps focus across keyboard insets updates and supports editing/submitting and clean pop',
    (WidgetTester tester) async {
      final keyboardInsets = ValueNotifier<EdgeInsets>(EdgeInsets.zero);
      addTearDown(keyboardInsets.dispose);

      final controller = Get.put<SearchPageController>(
        _TestSearchController(
          tag: 'detail-tag-search',
          repository: SearchRepository(searchText: 'female:catgirl\$'),
          fakeResults: _sampleGalleries(3),
        ),
        tag: 'detail-tag-search',
      ) as _TestSearchController;

      final galleryCommentFocus = FocusNode();
      final galleryCommentText = TextEditingController();
      addTearDown(() {
        galleryCommentFocus.dispose();
        galleryCommentText.dispose();
      });

      final textInputMethods = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.textInput,
        (MethodCall call) async {
          textInputMethods.add(call.method);
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.textInput,
          null,
        );
      });

      final stack = TabNavigationStack('gallery', 201, 202);
      final detailNavKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        _app(
          home: ValueListenableBuilder<EdgeInsets>(
            valueListenable: keyboardInsets,
            builder: (BuildContext context, EdgeInsets insets, Widget? child) {
              const size = Size(390, 844);
              return MediaQuery(
                data: MediaQueryData(
                  size: size,
                  viewInsets: insets,
                ),
                child: AdaptiveEnvironmentScope(
                  snapshot: AdaptiveEnvironmentSnapshot(
                    size: size,
                    viewInsets: insets,
                  ),
                  child: child!,
                ),
              );
            },
            child: TabNavigationScope(
              stack: stack,
              child: BrowsePaneScope(
                split: false,
                child: Navigator(
                  key: detailNavKey,
                  observers: <NavigatorObserver>[stack.detailObserver],
                  onGenerateRoute: (RouteSettings settings) =>
                      CupertinoPageRoute<void>(
                    settings: const RouteSettings(name: '/empty'),
                    builder: (_) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Push a gallery detail page onto the detail stack (making detailOnTop true).
      detailNavKey.currentState!.push(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: '/galleryPage'),
          builder: (_) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoTextField(
                key: const ValueKey<String>('gallery.detailInput'),
                controller: galleryCommentText,
                focusNode: galleryCommentFocus,
                placeholder: 'Gallery detail comment',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(stack.detailOnTop, isTrue);

      // Simulate tapping a tag on the gallery detail page: single-column
      // listNavigatorId pushes GallerySearchPage onto the same detail stack.
      detailNavKey.currentState!.push(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: '/search'),
          builder: (_) => const ControllerTagScope(
            snapshot: ControllerTagSnapshot(searchTag: 'detail-tag-search'),
            child: GallerySearchPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.searchTextController.text = 'female:catgirl\$';
      await tester.pump();
      expect(stack.detailOnTop, isTrue);
      expect(stack.detailObserver.history.length, 3);

      // Tap the top search field; keyboard opens and updates MediaQuery +
      // AdaptiveEnvironmentScope (triggering didChangeDependencies).
      textInputMethods.clear();
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      expect(controller.searchFocusNode.hasFocus, isTrue);

      keyboardInsets.value = const EdgeInsets.only(bottom: 336);
      KeyboardVisibilityTesting.setVisibilityForTesting(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        controller.searchFocusNode.hasFocus,
        isTrue,
        reason:
            'GallerySearchPage on detail stack must not self-dismiss focus when detailOnTop is true',
      );
      expect(
        textInputMethods,
        isNot(contains('TextInput.hide')),
        reason:
            'Opening keyboard on detail-stack GallerySearchPage must not call TextInput.hide',
      );

      // User can continue typing and submit a follow-up search.
      await tester.enterText(
        find.byType(CupertinoTextField),
        'female:fox_girl\$',
      );
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(controller.searchTextController.text, 'female:fox_girl\$');
      expect(controller.listType, ListType.gallery);
      expect(controller.fetchedQueries, <String>['female:fox_girl\$']);
      expect(controller.searchFocusNode.hasFocus, isFalse);

      // Popping search back to the gallery detail page must not throw or
      // interfere with focusing an input on the revealed gallery detail page.
      keyboardInsets.value = EdgeInsets.zero;
      KeyboardVisibilityTesting.setVisibilityForTesting(false);
      detailNavKey.currentState!.pop();
      await tester.pumpAndSettle();

      expect(stack.detailOnTop, isTrue);
      await tester.tap(find.byKey(const ValueKey<String>('gallery.detailInput')));
      await tester.pumpAndSettle();
      expect(galleryCommentFocus.hasFocus, isTrue);
    },
  );

  testWidgets(
    'single-column GallerySearchPage on detail stack releases focus when covered by same-stack push or when primary stack takes over',
    (WidgetTester tester) async {
      final controller = Get.put<SearchPageController>(
        _TestSearchController(
          tag: 'detail-stack-cover',
          repository: SearchRepository(),
        ),
        tag: 'detail-stack-cover',
      );
      final pushedInputFocus = FocusNode();
      final pushedInputText = TextEditingController();
      addTearDown(() {
        pushedInputFocus.dispose();
        pushedInputText.dispose();
      });

      final stack = TabNavigationStack('gallery', 203, 204);
      final detailNavKey = GlobalKey<NavigatorState>();

      // Seed primary root route so primaryObserver matches real app layout.
      final primaryRoot = CupertinoPageRoute<void>(
        settings: const RouteSettings(name: '/gallery'),
        builder: (_) => const SizedBox.shrink(),
      );
      stack.primaryObserver.didPush(primaryRoot, null);

      await tester.pumpWidget(
        _app(
          home: TabNavigationScope(
            stack: stack,
            child: BrowsePaneScope(
              split: false,
              child: Navigator(
                key: detailNavKey,
                observers: <NavigatorObserver>[stack.detailObserver],
                onGenerateRoute: (RouteSettings settings) =>
                    CupertinoPageRoute<void>(
                  settings: const RouteSettings(name: '/empty'),
                  builder: (_) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Push gallery detail then GallerySearchPage onto the detail stack.
      detailNavKey.currentState!.push(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: '/galleryPage'),
          builder: (_) => const SizedBox.shrink(),
        ),
      );
      detailNavKey.currentState!.push(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: '/search'),
          builder: (_) => const ControllerTagScope(
            snapshot: ControllerTagSnapshot(searchTag: 'detail-stack-cover'),
            child: GallerySearchPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(stack.detailOnTop, isTrue);

      // 1) Pushing another route above GallerySearchPage on the same detail
      //    stack (isCurrent == false) releases search focus and leaves the
      //    foreground input undisturbed.
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      expect(controller.searchFocusNode.hasFocus, isTrue);

      detailNavKey.currentState!.push(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: '/galleryPage'),
          builder: (_) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoTextField(
                key: const ValueKey<String>('pushed.galleryInput'),
                controller: pushedInputText,
                focusNode: pushedInputFocus,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.searchFocusNode.hasFocus, isFalse);

      await tester.tap(find.byKey(const ValueKey<String>('pushed.galleryInput')));
      await tester.pumpAndSettle();
      expect(pushedInputFocus.hasFocus, isTrue);

      // Pop back to detail-stack GallerySearchPage and re-focus.
      detailNavKey.currentState!.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();
      expect(controller.searchFocusNode.hasFocus, isTrue);

      // 2) When primary stack takes over the top pane (detailOnTop -> false),
      //    detail-stack GallerySearchPage releases focus cleanly.
      final primaryPushed = CupertinoPageRoute<void>(
        settings: const RouteSettings(name: '/search'),
        builder: (_) => const SizedBox.shrink(),
      );
      stack.primaryObserver.didPush(primaryPushed, primaryRoot);
      await tester.pumpAndSettle();

      expect(stack.detailOnTop, isFalse);
      expect(controller.searchFocusNode.hasFocus, isFalse);
    },
  );
}
