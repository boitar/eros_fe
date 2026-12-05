// Offline fixture doubles skip controller startup network work.
// ignore_for_file: must_call_super

import 'dart:io';

import 'package:eros_fe/adaptive/native_sheet.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/block_controller.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/controller/image_block_controller.dart';
import 'package:eros_fe/common/controller/log_controller.dart';
import 'package:eros_fe/common/controller/quicksearch_controller.dart';
import 'package:eros_fe/common/controller/tag_controller.dart';
import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/gallery/controller/all_thumbnails_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/gallery/view/all_thumbnails_page.dart';
import 'package:eros_fe/pages/setting/log_view_page.dart';
import 'package:eros_fe/pages/tab/controller/download_view_controller.dart';
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/view/download_page.dart';
import 'package:eros_fe/pages/tab/view/search_page.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/widget/liquid_glass_scroll_controller.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'support/waterfall_fixture.dart';

const _phoneSize = Size(402, 874);
const _statusBarInset = 50.0;

class _Blocks extends BlockController {
  @override
  void onInit() {}
}

class _Cache extends GetxController implements CacheController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

class _LogService extends LogService {
  @override
  void onInit() {}
}

class _Layout extends LayoutServices {
  @override
  void onInit() {}
}

class _Home extends TabHomeController {
  @override
  void onInit() {}

  @override
  List<NativeNavigationAction> get nativeHiddenTabActions =>
      const <NativeNavigationAction>[];
}

class _Tags extends TagController {
  @override
  void onReady() {}
}

class _TagTranslations extends GetxController implements TagTransController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QuickSearch extends GetxController implements QuickSearchController {
  @override
  RxList<String> searchTextList = <String>[].obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Search extends SearchPageController {
  _Search() : super(controllerTag: 'sb-search') {
    searchHistory.assignAll(
      List<String>.generate(50, (int i) => 'non-h search history entry $i'),
    );
  }

  @override
  void onInit() {}

  @override
  void onReady() {}
}

class _Settings extends EhSettingService {
  @override
  bool get liquidGlass => false;

  @override
  bool get liquidGlassMaterial => true;

  @override
  GlassMaterial get glassMaterial => GlassMaterial.liquid;

  @override
  void onInit() {}
}

class _Theme extends ThemeService {
  @override
  void onInit() {}
}

class _DownloadCtrl extends DownloadController {
  @override
  final Future<void> downloadInitialization = Future<void>.value();

  @override
  void onInit() {}
}

class _DownloadViewCtrl extends DownloadViewController {
  _DownloadViewCtrl({required this.galleryItems, required this.archiverItems});

  final List<GalleryTask> galleryItems;
  final List<DownloadArchiverTaskInfo> archiverItems;

  @override
  void onInit() {}

  @override
  List<GalleryTask> get galleryTasks => galleryItems;

  @override
  List<DownloadArchiverTaskInfo> get archiverTasks => archiverItems;
}

class _KeepAliveList extends StatefulWidget {
  const _KeepAliveList({required this.label, required this.itemCount});

  final String label;
  final int itemCount;

  @override
  State<_KeepAliveList> createState() => _KeepAliveListState();
}

class _KeepAliveListState extends State<_KeepAliveList>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return CustomScrollView(
      key: ValueKey<String>('inner-${widget.label}'),
      slivers: <Widget>[
        SliverFixedExtentList(
          itemExtent: 80,
          delegate: SliverChildBuilderDelegate(
            (_, int index) => Text('${widget.label}-$index'),
            childCount: widget.itemCount,
          ),
        ),
      ],
    );
  }
}

Widget _host(
  Widget child, {
  String galleryTag = 'sb-gallery',
  String searchTag = 'sb-search',
}) => GetCupertinoApp(
  locale: const Locale('en'),
  supportedLocales: L10n.delegate.supportedLocales,
  localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
    L10n.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  home: MediaQuery(
    data: const MediaQueryData(
      size: _phoneSize,
      padding: EdgeInsets.only(top: _statusBarInset),
      viewPadding: EdgeInsets.only(top: _statusBarInset),
    ),
    child: NativeNavigationScope(
      child: ControllerTagScope(
        snapshot: ControllerTagSnapshot(
          galleryTag: galleryTag,
          searchTag: searchTag,
        ),
        child: child,
      ),
    ),
  ),
);

Future<void> _tapStatusBar(WidgetTester tester) async {
  final ByteData message = SystemChannels.statusBar.codec.encodeMethodCall(
    const MethodCall('handleScrollToTop'),
  );
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.statusBar.name,
    message,
    (_) {},
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final iosVariant = TargetPlatformVariant.only(TargetPlatform.iOS);

  tearDown(() {
    PlatformCapabilities.debugHostPlatformOverride = null;
    NativeNavigationBridge.enabled.value = false;
    NativeSheet.debugAvailable = null;
    KeyboardVisibilityTesting.setVisibilityForTesting(false);
    Get.reset();
  });

  testWidgets('AllThumbnailsPage scrolls to top on status bar tap', (
    WidgetTester tester,
  ) async {
    PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _phoneSize;
    addTearDown(tester.view.reset);

    for (final nativeEnabled in <bool>[true, false]) {
      registerWaterfallFixture();
      NativeNavigationBridge.enabled.value = nativeEnabled;
      Get.find<EhSettingService>().horizontalThumbnails = true;
      Get.delete<BlockController>();
      Get.put<BlockController>(_Blocks());

      final images = List<GalleryImage>.generate(
        40,
        (int i) => GalleryImage(
          ser: i + 1,
          href: '/s/${i + 1}',
          thumbWidth: 200,
          thumbHeight: 280,
        ),
      );
      final state = GalleryPageState()
        ..galleryProvider = const GalleryProvider(
          gid: '20001',
          token: 'tok',
          url: '/g/20001/tok',
          englishTitle: 'Non-H status bar test',
          category: 'Non-H',
          filecount: '40',
        )
        ..firstPageImage = images.take(20).toList();
      state.images.assignAll(images);
      Get.put<GalleryPageController>(
        _GalleryController(state),
        tag: 'sb-gallery',
      );
      Get.put<ImageBlockController>(_ImageBlockController());

      await tester.pumpWidget(_host(const AllThumbnailsPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      final ctrl = Get.find<AllThumbnailsPageController>(tag: 'sb-gallery');
      ctrl.scrollController.jumpTo(600);
      await tester.pump();
      expect(ctrl.scrollController.offset, 600);

      await _tapStatusBar(tester);
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        ctrl.scrollController.offset,
        closeTo(0.0, 0.5),
        reason: 'nativeEnabled=$nativeEnabled',
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      Get.reset();
    }
  }, variant: iosVariant);

  testWidgets('GallerySearchPage scrolls results to top on status bar tap', (
    WidgetTester tester,
  ) async {
    PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _phoneSize;
    addTearDown(tester.view.reset);

    Get.testMode = true;
    Global.profile = kDefProfile;
    Get.put<LocaleService>(LocaleService());
    Get.put<EhSettingService>(_Settings());
    Get.put<ThemeService>(_Theme());
    Get.put<LayoutServices>(_Layout()).layoutMode = LayoutMode.small;
    Get.put<TabHomeController>(_Home());
    Get.put<TagController>(_Tags());
    Get.put<TagTransController>(_TagTranslations());
    Get.put<QuickSearchController>(_QuickSearch());
    Get.put(ControllerTagService());
    Get.put<SearchPageController>(_Search(), tag: 'sb-search');
    KeyboardVisibilityTesting.setVisibilityForTesting(false);
    NativeNavigationBridge.enabled.value = true;
    NativeSheet.debugAvailable = false;

    await tester.pumpWidget(_host(const GallerySearchPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final scrollable = find.descendant(
      of: find.byKey(const ValueKey('search.nativeResultsVisibility')),
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.maxScrollExtent, greaterThan(200));

    position.jumpTo(200);
    await tester.pump();
    expect(position.pixels, 200);

    await _tapStatusBar(tester);
    expect(position.pixels, closeTo(0.0, 0.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: iosVariant);

  testWidgets('LogViewPage scrolls log content to top on status bar tap', (
    WidgetTester tester,
  ) async {
    PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _phoneSize;
    addTearDown(tester.view.reset);

    final tempDir = Directory.systemTemp.createTempSync('eros_log_sb_test_');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    final logFile = File('${tempDir.path}/sample.log');
    logFile.writeAsStringSync(
      List<String>.generate(400, (int i) => 'log line $i').join('\n'),
    );

    registerWaterfallFixture();
    NativeNavigationBridge.enabled.value = true;
    final logService = Get.put<LogService>(_LogService());
    logService.logFiles.assignAll(<File>[logFile]);

    await tester.pumpWidget(
      _host(const LogViewPage(index: 0, title: 'sample.log')),
    );
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        if (find.byType(SingleChildScrollView).evaluate().isNotEmpty) {
          break;
        }
        await tester.pump();
      }
    });
    await tester.pump();

    final verticalScrollable = find.byWidgetPredicate(
      (Widget widget) =>
          widget is SingleChildScrollView &&
          widget.scrollDirection == Axis.vertical,
    );
    final scrollState = tester.state<ScrollableState>(
      find
          .descendant(
            of: verticalScrollable,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(scrollState.position.maxScrollExtent, greaterThan(2500));

    // Jump well above LogViewPage's 500px load-more prepend threshold, then
    // verify the iOS status bar tap animates _scrollController toward 0.
    scrollState.position.jumpTo(2500);
    await tester.pump();
    expect(scrollState.position.pixels, 2500);

    final ByteData message = SystemChannels.statusBar.codec.encodeMethodCall(
      const MethodCall('handleScrollToTop'),
    );
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.statusBar.name,
      message,
      (_) {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(scrollState.position.pixels, lessThan(2000));
    expect(scrollState.position.pixels, greaterThan(500));

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  }, variant: iosVariant);

  testWidgets(
    'DownloadTab isolates gallery and archiver scroll controllers on status bar tap',
    (WidgetTester tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = _phoneSize;
      addTearDown(tester.view.reset);

      registerWaterfallFixture();
      NativeNavigationBridge.enabled.value = true;
      Get.put<CacheController>(_Cache());
      Get.put<TabHomeController>(_Home());
      Get.put<DownloadController>(_DownloadCtrl());
      final galleryTasks = List<GalleryTask>.generate(
        25,
        (int i) => GalleryTask(
          gid: 1000 + i,
          token: 'tok$i',
          title: 'Non-H Gallery Task $i',
          url: '/g/${1000 + i}/tok$i',
          dirPath: '/tmp/non_h_$i',
          fileCount: 20,
          status: 3,
        ),
      );
      final archiverTasks = List<DownloadArchiverTaskInfo>.generate(
        25,
        (int i) => DownloadArchiverTaskInfo(
          tag: 'arch-$i',
          gid: '${2000 + i}',
          title: 'Non-H Archiver Task $i',
          status: 3,
          progress: 100,
        ),
      );
      final viewCtrl = Get.put<DownloadViewController>(
        _DownloadViewCtrl(
          galleryItems: galleryTasks,
          archiverItems: archiverTasks,
        ),
      );
      viewCtrl.viewType = DownloadType.gallery;

      await tester.pumpWidget(_host(const DownloadTab()));
      await tester.pumpAndSettle();

      final galleryScrollable = find.descendant(
        of: find.byType(DownloadGalleryView),
        matching: find.byType(Scrollable),
      );
      final galleryPos = tester
          .state<ScrollableState>(galleryScrollable)
          .position;
      expect(galleryPos.maxScrollExtent, greaterThan(300));
      galleryPos.jumpTo(300);
      await tester.pump();
      expect(galleryPos.pixels, 300);

      // Swipe to Archiver tab; Gallery stays alive (wantKeepAlive = true).
      await tester.drag(find.byType(PageView), const Offset(-380, 0));
      await tester.pumpAndSettle();
      expect(viewCtrl.viewType, DownloadType.archiver);

      final archiverScrollable = find.descendant(
        of: find.byType(DownloadArchiverView),
        matching: find.byType(Scrollable),
      );
      final archiverPos = tester
          .state<ScrollableState>(archiverScrollable)
          .position;
      expect(archiverPos.maxScrollExtent, greaterThan(300));
      archiverPos.jumpTo(260);
      await tester.pump();
      expect(archiverPos.pixels, 260);

      // Tapping status bar on Archiver only scrolls Archiver, not Gallery.
      await _tapStatusBar(tester);
      expect(archiverPos.pixels, closeTo(0.0, 0.5));
      expect(galleryPos.pixels, 300);

      // Re-scroll Archiver, switch back to Gallery, and verify reverse isolation.
      archiverPos.jumpTo(220);
      await tester.pump();
      await tester.drag(find.byType(PageView), const Offset(380, 0));
      await tester.pumpAndSettle();
      expect(viewCtrl.viewType, DownloadType.gallery);

      await _tapStatusBar(tester);
      expect(galleryPos.pixels, closeTo(0.0, 0.5));
      expect(archiverPos.pixels, 220);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: iosVariant,
  );

  for (final collapsibleHeader in <bool>[true, false]) {
    testWidgets(
      'PrimaryScrollController bridge resets ExtendedNestedScrollView active tab only (collapsible=$collapsibleHeader)',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = _phoneSize;
        addTearDown(tester.view.reset);

        final outer = LiquidGlassScrollController();
        final pageCtrl = PageController();
        addTearDown(() {
          outer.dispose();
          pageCtrl.dispose();
        });

        await tester.pumpWidget(
          CupertinoApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: _phoneSize,
                padding: EdgeInsets.only(top: _statusBarInset),
                viewPadding: EdgeInsets.only(top: _statusBarInset),
              ),
              child: PrimaryScrollController(
                controller: outer,
                automaticallyInheritForPlatforms: const <TargetPlatform>{},
                child: CupertinoPageScaffold(
                  child: ExtendedNestedScrollView(
                    controller: outer,
                    onlyOneScrollInBody: true,
                    headerSliverBuilder: (_, _) => <Widget>[
                      if (collapsibleHeader)
                        const SliverToBoxAdapter(child: SizedBox(height: 120))
                      else
                        const SliverToBoxAdapter(child: SizedBox.shrink()),
                    ],
                    body: PageView(
                      controller: pageCtrl,
                      children: const <Widget>[
                        _KeepAliveList(label: 'tab0', itemCount: 40),
                        _KeepAliveList(label: 'tab1', itemCount: 40),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final tab0Scroll = find.descendant(
          of: find.byKey(const ValueKey<String>('inner-tab0')),
          matching: find.byType(Scrollable),
        );
        final tab0Pos = tester.state<ScrollableState>(tab0Scroll).position;
        await tester.drag(
          find.byKey(const ValueKey<String>('inner-tab0')),
          const Offset(0, -450),
        );
        await tester.pumpAndSettle();
        final savedTab0 = tab0Pos.pixels;
        expect(savedTab0, greaterThan(150));

        // Switch to tab 1 and scroll it down too.
        pageCtrl.jumpToPage(1);
        await tester.pumpAndSettle();
        final tab1Scroll = find.descendant(
          of: find.byKey(const ValueKey<String>('inner-tab1')),
          matching: find.byType(Scrollable),
        );
        final tab1Pos = tester.state<ScrollableState>(tab1Scroll).position;
        await tester.drag(
          find.byKey(const ValueKey<String>('inner-tab1')),
          const Offset(0, -450),
        );
        await tester.pumpAndSettle();
        expect(tab1Pos.pixels, greaterThan(150));
        if (collapsibleHeader) {
          expect(outer.offset, greaterThan(0));
        } else {
          expect(outer.offset, 0);
        }

        // Status bar tap scrolls outer header + active tab1 to 0, leaving tab0 intact.
        await _tapStatusBar(tester);
        expect(outer.offset, closeTo(0.0, 0.5));
        expect(tab1Pos.pixels, closeTo(0.0, 0.5));
        expect(tab0Pos.pixels, closeTo(savedTab0, 0.5));
        expect(tester.takeException(), isNull);
      },
      variant: iosVariant,
    );
  }
}
