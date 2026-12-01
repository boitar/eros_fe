import 'package:eros_fe/adaptive/browse_layout.dart';
import 'package:eros_fe/adaptive/native_navigation.dart';
import 'package:eros_fe/adaptive/native_top_header.dart';
import 'package:eros_fe/common/controller/quicksearch_controller.dart';
import 'package:eros_fe/common/controller/tag_controller.dart';
import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/tab/controller/favorite/favorite_selection_controller.dart';
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/view/list/tab_base.dart';
import 'package:eros_fe/pages/tab/view/search_page.dart';
import 'package:eros_fe/store/db/entity/tag_translat.dart';
import 'package:eros_fe/widget/scroll_edge_effect.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  testWidgets(
    'production search moves chrome on pane role changes without remounting its editor',
    (tester) async {
      Get.testMode = true;
      Get.put<LocaleService>(LocaleService());
      Get.put<EhSettingService>(_Settings());
      Get.put<ThemeService>(_Theme());
      Get.put<LayoutServices>(_Layout()).layoutMode = LayoutMode.large;
      Get.put<TabHomeController>(_Home());
      Get.put<TagController>(_Tags());
      Get.put<TagTransController>(_TagTranslations());
      Get.put<QuickSearchController>(_QuickSearch());
      Get.put(ControllerTagService());
      final keyboardInsets = ValueNotifier(EdgeInsets.zero);
      final search = Get.put<SearchPageController>(
        _Search(),
        tag: 'owned-search',
      );
      final split = ValueNotifier(false);
      KeyboardVisibilityTesting.setVisibilityForTesting(false);
      NativeNavigationBridge.enabled.value = true;
      addTearDown(() {
        KeyboardVisibilityTesting.setVisibilityForTesting(false);
        NativeNavigationBridge.enabled.value = false;
        split.dispose();
        keyboardInsets.dispose();
        Get.reset();
      });
      await tester.pumpWidget(
        GetCupertinoApp(
          localizationsDelegates: const [L10n.delegate],
          home: ValueListenableBuilder<EdgeInsets>(
            valueListenable: keyboardInsets,
            child: NativeNavigationScope(
              child: ControllerTagScope(
                snapshot: const ControllerTagSnapshot(
                  searchTag: 'owned-search',
                ),
                child: ValueListenableBuilder(
                  valueListenable: split,
                  child: const GallerySearchPage(),
                  builder: (_, isSplit, child) =>
                      BrowsePaneScope(split: isSplit, child: child!),
                ),
              ),
            ),
            builder: (context, insets, child) => MediaQuery(
              data: MediaQueryData(viewInsets: insets),
              child: child!,
            ),
          ),
        ),
      );
      final firstFrameResults = tester.widget<Offstage>(
        find.byKey(const ValueKey('search.nativeResultsVisibility')),
      );
      expect(firstFrameResults.offstage, isTrue);
      expect(
        tester
            .widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect))
            .bars,
        0,
      );
      await tester.pump();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Offstage>(
              find.byKey(const ValueKey('search.nativeResultsVisibility')),
            )
            .offstage,
        isFalse,
      );
      expect(
        tester
            .widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect))
            .bars,
        greaterThan(0),
      );
      final fieldState = tester.state(find.byType(CupertinoTextField));
      final page = tester.widget<NativeNavigationPage>(
        find.byType(NativeNavigationPage),
      );
      expect(page.chrome.navigationBarVisible, isTrue);
      expect(
        find.byKey(const ValueKey('search.floatingTopBar')),
        findsNothing,
      );
      search.searchTextController.value = const TextEditingValue(
        text: 'Unsent search draft',
        selection: TextSelection(baseOffset: 1, extentOffset: 7),
        composing: TextRange(start: 1, end: 7),
      );
      final draft = search.searchTextController.value;
      for (var cycle = 0; cycle < 20; cycle++) {
        for (final isSplit in [true, false]) {
          split.value = isSplit;
          await tester.pumpAndSettle();
          expect(
            tester.state(find.byType(CupertinoTextField)),
            same(fieldState),
          );
          expect(search.searchTextController.value, draft);
          expect(
            tester
                .widget<NativeNavigationPage>(find.byType(NativeNavigationPage))
                .chrome
                .navigationBarVisible,
            !isSplit,
          );
          expect(
            find.byKey(const ValueKey('search.floatingTopBar')),
            isSplit ? findsOneWidget : findsNothing,
          );
          expect(
            find.byType(SoftScrollEdgeEffect),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      }
      split.value = true;
      keyboardInsets.value = const EdgeInsets.only(bottom: 280);
      KeyboardVisibilityTesting.setVisibilityForTesting(true);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(_hideKeyboard), findsOneWidget);
      search.searchFocusNode.requestFocus();
      await tester.pump();
      expect(search.searchFocusNode.hasFocus, isTrue);
      await tester.tap(find.bySemanticsLabel(_hideKeyboard));
      await tester.pumpAndSettle();
      expect(search.searchFocusNode.hasFocus, isFalse);
      expect(search.searchTextController.text, draft.text);

      KeyboardVisibilityTesting.setVisibilityForTesting(false);
      keyboardInsets.value = EdgeInsets.zero;
      await tester.pumpAndSettle();
      split.value = false;
      await tester.pumpAndSettle();
      final resultsVisibility = find.byKey(
        const ValueKey('search.nativeResultsVisibility'),
      );
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      final initialBars = tester
          .widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect))
          .bars;
      search.searchTextController.value = const TextEditingValue(
        text: 'first line\nsecond line\nthird line',
        selection: TextSelection.collapsed(offset: 0),
      );
      await tester.pumpAndSettle();
      final collapsedBars = tester
          .widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect))
          .bars;
      expect(collapsedBars, closeTo(initialBars, 0.5));
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);

      keyboardInsets.value = const EdgeInsets.only(bottom: 280);
      KeyboardVisibilityTesting.setVisibilityForTesting(true);
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      await tester.pumpAndSettle();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      final expandedBars = tester
          .widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect))
          .bars;
      expect(expandedBars, greaterThan(initialBars));
      final pageContext = tester.element(find.byType(GallerySearchPage));
      final contentStart = tester.getSize(
        find.byKey(const ValueKey('search.nativeContentStart')),
      );
      expect(
        contentStart.height,
        closeTo(
          MediaQuery.viewPaddingOf(pageContext).top +
              expandedBars +
              NativeTopTabHeader.contentGapFor(pageContext),
          0.5,
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'typing and IME updates never hide results or trigger redundant rebuilds, while real line wraps update top padding',
    (tester) async {
      Get.testMode = true;
      Get.put<LocaleService>(LocaleService());
      Get.put<EhSettingService>(_Settings());
      Get.put<ThemeService>(_Theme());
      Get.put<LayoutServices>(_Layout()).layoutMode = LayoutMode.small;
      Get.put<TabHomeController>(_Home());
      Get.put<TagController>(_Tags());
      Get.put<TagTransController>(_TagTranslations());
      Get.put<QuickSearchController>(_QuickSearch());
      Get.put(ControllerTagService());
      final keyboardInsets = ValueNotifier(EdgeInsets.zero);
      final search = Get.put<SearchPageController>(
        _Search(),
        tag: 'typing-search',
      );
      KeyboardVisibilityTesting.setVisibilityForTesting(false);
      NativeNavigationBridge.enabled.value = true;
      addTearDown(() {
        KeyboardVisibilityTesting.setVisibilityForTesting(false);
        NativeNavigationBridge.enabled.value = false;
        keyboardInsets.dispose();
        Get.reset();
      });

      // Wide enough for the Ahem test font placeholder to stay single-line,
      // matching real SF Pro / PingFang SC on phone widths.
      const viewport = Size(700, 844);
      const topInset = 59.0;
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        GetCupertinoApp(
          localizationsDelegates: const [L10n.delegate],
          home: ValueListenableBuilder<EdgeInsets>(
            valueListenable: keyboardInsets,
            child: NativeNavigationScope(
              child: const ControllerTagScope(
                snapshot: ControllerTagSnapshot(searchTag: 'typing-search'),
                child: GallerySearchPage(),
              ),
            ),
            builder: (context, insets, child) => MediaQuery(
              data: MediaQueryData(
                size: viewport,
                padding: const EdgeInsets.only(top: topInset),
                viewPadding: const EdgeInsets.only(top: topInset),
                viewInsets: insets,
              ),
              child: child!,
            ),
          ),
        ),
      );

      final resultsVisibility = find.byKey(
        const ValueKey('search.nativeResultsVisibility'),
      );
      // Initial unmeasured frame stays offstage until height is known.
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isTrue);
      await tester.pumpAndSettle();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);

      final singleLineBars = tester
          .widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect))
          .bars;
      expect(singleLineBars, greaterThan(0));
      final pageContext = tester.element(find.byType(GallerySearchPage));
      final contentGap = NativeTopTabHeader.contentGapFor(pageContext);

      // Opening the keyboard on an empty field must not hide results.
      keyboardInsets.value = const EdgeInsets.only(bottom: 300);
      KeyboardVisibilityTesting.setVisibilityForTesting(true);
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      expect(
        tester
            .widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect))
            .bars,
        closeTo(singleLineBars, 0.5),
      );

      // First character flips _hasText once, but must keep results visible.
      search.searchTextController.value = const TextEditingValue(
        text: 'j',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      );
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);

      // Subsequent single-line keystrokes / IME composing / cursor moves must
      // never hide results or schedule redundant widget rebuilds.
      var chromeRevisionsBefore = NativeNavigationBridge.chromeRevision.value;
      final singleLineUpdates = <TextEditingValue>[
        const TextEditingValue(
          text: 'jj',
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange(start: 0, end: 2),
        ),
        const TextEditingValue(
          text: 'jjj',
          selection: TextSelection.collapsed(offset: 3),
          composing: TextRange(start: 0, end: 3),
        ),
        const TextEditingValue(
          text: '姐姐姐',
          selection: TextSelection.collapsed(offset: 3),
        ),
        const TextEditingValue(
          text: '姐姐姐',
          selection: TextSelection.collapsed(offset: 1),
        ),
        const TextEditingValue(
          text: '姐姐姐姐',
          selection: TextSelection.collapsed(offset: 4),
        ),
      ];
      for (final value in singleLineUpdates) {
        final previousEdge = tester.widget<SoftScrollEdgeEffect>(
          find.byType(SoftScrollEdgeEffect),
        );
        search.searchTextController.value = value;
        await tester.pump();
        expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
        expect(
          tester.widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect)),
          same(previousEdge),
        );
        expect(
          tester.binding.hasScheduledFrame,
          isFalse,
          reason: 'Single-line typing should not schedule extra measure frames',
        );
      }
      expect(
        NativeNavigationBridge.chromeRevision.value,
        chromeRevisionsBefore,
      );

      // Wrapping to multiple lines keeps results visible and updates bars & topPadding.
      search.searchTextController.value = const TextEditingValue(
        text: 'line one\nline two\nline three',
        selection: TextSelection.collapsed(offset: 28),
      );
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      final multilineBars = tester
          .widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect))
          .bars;
      expect(multilineBars, greaterThan(singleLineBars));
      expect(
        tester
            .getSize(find.byKey(const ValueKey('search.nativeContentStart')))
            .height,
        closeTo(topInset + multilineBars + contentGap, 0.5),
      );

      // Deleting back to single-line text keeps results visible and shrinks topPadding back.
      search.searchTextController.value = const TextEditingValue(
        text: 'line one',
        selection: TextSelection.collapsed(offset: 8),
      );
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      final shrunkBars = tester
          .widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect))
          .bars;
      expect(shrunkBars, closeTo(singleLineBars, 0.5));
      expect(
        tester
            .getSize(find.byKey(const ValueKey('search.nativeContentStart')))
            .height,
        closeTo(topInset + shrunkBars + contentGap, 0.5),
      );

      // Clearing text back to empty also keeps results visible and keeps single-line height.
      search.searchTextController.clear();
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      final clearedBars = tester
          .widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect))
          .bars;
      expect(clearedBars, closeTo(singleLineBars, 0.5));
      expect(
        tester
            .getSize(find.byKey(const ValueKey('search.nativeContentStart')))
            .height,
        closeTo(topInset + clearedBars + contentGap, 0.5),
      );

      // Dismissing keyboard also keeps results visible.
      KeyboardVisibilityTesting.setVisibilityForTesting(false);
      keyboardInsets.value = EdgeInsets.zero;
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      await tester.pumpAndSettle();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'favorite search typing updates highlight query without rebuilding top chrome or hiding results',
    (tester) async {
      Get.testMode = true;
      Get.put<LocaleService>(LocaleService());
      Get.put<EhSettingService>(_Settings());
      Get.put<ThemeService>(_Theme());
      Get.put<LayoutServices>(_Layout()).layoutMode = LayoutMode.small;
      Get.put<TabHomeController>(_Home());
      Get.put<TagController>(_Tags());
      Get.put<TagTransController>(_TagTranslations());
      Get.put<QuickSearchController>(_QuickSearch());
      Get.put(ControllerTagService());
      final search = Get.put<SearchPageController>(
        _Search()..searchType = SearchType.favorite,
        tag: 'fav-typing-search',
      );
      KeyboardVisibilityTesting.setVisibilityForTesting(false);
      NativeNavigationBridge.enabled.value = true;
      addTearDown(() {
        KeyboardVisibilityTesting.setVisibilityForTesting(false);
        NativeNavigationBridge.enabled.value = false;
        Get.reset();
      });

      await tester.pumpWidget(
        GetCupertinoApp(
          localizationsDelegates: const [L10n.delegate],
          home: NativeNavigationScope(
            child: const ControllerTagScope(
              snapshot: ControllerTagSnapshot(searchTag: 'fav-typing-search'),
              child: GallerySearchPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final resultsVisibility = find.byKey(
        const ValueKey('search.nativeResultsVisibility'),
      );
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);

      // Seed non-empty text first so _hasText is already true.
      search.searchTextController.text = 'a';
      search.searchText = 'a';
      await tester.pumpAndSettle();

      final edgeBefore = tester.widget<SoftScrollEdgeEffect>(
        find.byType(SoftScrollEdgeEffect),
      );
      final navPageBefore = tester.widget<NativeNavigationPage>(
        find.byType(NativeNavigationPage),
      );

      search.searchTextController.text = 'ab';
      search.searchText = 'ab';
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      expect(
        tester.widget<SoftScrollEdgeEffect>(find.byType(SoftScrollEdgeEffect)),
        same(edgeBefore),
      );
      expect(
        tester.widget<NativeNavigationPage>(find.byType(NativeNavigationPage)),
        same(navPageBefore),
      );
      expect(
        tester
            .widget<FavoriteListScope>(find.byType(FavoriteListScope))
            .highlightQuery,
        'ab',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'SearchPageController only rebuilds clear button suffix when emptiness changes',
    (tester) async {
      Get.testMode = true;
      Get.put<LocaleService>(LocaleService());
      Get.put<EhSettingService>(_Settings());
      Get.put<ThemeService>(_Theme());
      Get.put<LayoutServices>(_Layout()).layoutMode = LayoutMode.small;
      Get.put<TabHomeController>(_Home());
      Get.put<TagController>(_Tags());
      Get.put<TagTransController>(_TagTranslations());
      Get.put<QuickSearchController>(_QuickSearch());
      Get.put(ControllerTagService());
      final search = Get.put<SearchPageController>(
        _SearchWithDelayedListener(),
        tag: 'clear-btn-search',
      );
      addTearDown(Get.reset);

      var clearBtnBuilds = 0;
      await tester.pumpWidget(
        GetCupertinoApp(
          home: GetBuilder<SearchPageController>(
            id: GetIds.SEARCH_CLEAR_BTN,
            tag: 'clear-btn-search',
            builder: (_) {
              clearBtnBuilds++;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      search.onReady();
      expect(clearBtnBuilds, 1);

      // Empty -> non-empty rebuilds once to show the clear button.
      search.searchTextController.text = 'a';
      await tester.pump();
      expect(clearBtnBuilds, 2);

      // Additional characters while non-empty must not rebuild suffix every keystroke.
      search.searchTextController.text = 'ab';
      await tester.pump();
      search.searchTextController.text = 'abc';
      await tester.pump();
      search.searchTextController.selection = const TextSelection.collapsed(
        offset: 1,
      );
      await tester.pump();
      expect(clearBtnBuilds, 2);

      // Clearing back to empty rebuilds once to hide the clear button.
      search.searchTextController.clear();
      await tester.pump();
      expect(clearBtnBuilds, 3);

      // Flush pending 500ms debounce timers before test teardown.
      await tester.pump(const Duration(milliseconds: 600));
    },
  );

  testWidgets(
    'gallery URL debounce transitions keep native addQuickSearch action state in sync without hiding results',
    (tester) async {
      Get.testMode = true;
      Get.put<LocaleService>(_ZhLocaleService());
      Get.put<EhSettingService>(_Settings());
      Get.put<ThemeService>(_Theme());
      Get.put<LayoutServices>(_Layout()).layoutMode = LayoutMode.small;
      Get.put<TabHomeController>(_Home());
      Get.put<TagController>(_Tags());
      Get.put<TagTransController>(_TagTranslations());
      Get.put<QuickSearchController>(_QuickSearch());
      Get.put(ControllerTagService());
      final search = Get.put<SearchPageController>(
        _SearchWithDelayedListener(tag: 'url-chrome-search'),
        tag: 'url-chrome-search',
      );
      KeyboardVisibilityTesting.setVisibilityForTesting(false);
      NativeNavigationBridge.enabled.value = true;

      const urlLauncherChannel = MethodChannel(
        'plugins.flutter.io/url_launcher',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(urlLauncherChannel, (call) async {
            if (call.method == 'canLaunch') {
              return true;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(urlLauncherChannel, null);
        KeyboardVisibilityTesting.setVisibilityForTesting(false);
        NativeNavigationBridge.enabled.value = false;
        Get.reset();
      });

      await tester.pumpWidget(
        GetCupertinoApp(
          localizationsDelegates: const [L10n.delegate],
          home: NativeNavigationScope(
            child: const ControllerTagScope(
              snapshot: ControllerTagSnapshot(searchTag: 'url-chrome-search'),
              child: GallerySearchPage(),
            ),
          ),
        ),
      );
      search.onReady();
      await tester.pumpAndSettle();

      bool addQuickSearchEnabled() {
        final navPage = tester.widget<NativeNavigationPage>(
          find.byType(NativeNavigationPage),
        );
        final more = navPage.chrome.actions.singleWhere(
          (a) => a.id == 'search.more',
        );
        return more.children
            .singleWhere((a) => a.id == 'addQuickSearch')
            .enabled;
      }

      final resultsVisibility = find.byKey(
        const ValueKey('search.nativeResultsVisibility'),
      );
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      expect(addQuickSearchEnabled(), isFalse);

      // Typing a gallery URL enables addQuickSearch initially, then disables it
      // once the 500ms URL-detection debounce resolves.
      search.searchTextController.text =
          'https://e-hentai.org/g/123456/abcdef1234/';
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);
      expect(addQuickSearchEnabled(), isTrue);

      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pumpAndSettle();
      expect(search.textIsGalleryUrl, isTrue);
      expect(addQuickSearchEnabled(), isFalse);
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);

      // Replacing the URL with ordinary text re-enables addQuickSearch after
      // debounce without requiring another keystroke or hiding results.
      search.searchTextController.text = 'ordinary query';
      await tester.pump();
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);

      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pumpAndSettle();
      expect(search.textIsGalleryUrl, isFalse);
      expect(addQuickSearchEnabled(), isTrue);
      expect(tester.widget<Offstage>(resultsVisibility).offstage, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _Search extends SearchPageController {
  _Search() : super(controllerTag: 'owned-search');
  @override
  void onInit() {}
  @override
  void onReady() {}
}

class _SearchWithDelayedListener extends SearchPageController {
  _SearchWithDelayedListener({String tag = 'clear-btn-search'})
    : super(
        controllerTag: tag,
        repository: SearchRepository(),
      );

  @override
  void onInit() {}

  @override
  Future<void> firstLoad() async {}
}

class _Layout extends LayoutServices {
  @override
  void onInit() {}
}

class _Settings extends EhSettingService {
  @override
  void onInit() {}
}

class _Theme extends ThemeService {
  @override
  void onInit() {}
}

class _Home extends TabHomeController {
  @override
  void onInit() {}
}

class _Tags extends TagController {
  @override
  void onReady() {}
}

class _ZhLocaleService extends LocaleService {
  @override
  bool get isLanguageCodeZh => true;
}

class _TagTranslations extends GetxController implements TagTransController {
  @override
  Future<List<TagTranslat>> getTagTranslatesLike({
    String text = '',
    int limit = 100,
  }) async => const <TagTranslat>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Localized now (sp_hide_keyboard); the test app runs in English.
final _hideKeyboard = RegExp('^(收起键盘|Hide keyboard)\$');

class _QuickSearch extends GetxController implements QuickSearchController {
  // The start view lists the first saved quick searches.
  @override
  RxList<String> searchTextList = <String>[].obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
