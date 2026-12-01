import 'dart:io';

import 'package:eros_fe/adaptive/browse_layout.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/tag_controller.dart';
import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/controller/webdav_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/component/setting/setting_scaffold.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/tab/controller/group/custom_tabbar_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/fetch_list.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_profile_setting_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_profiles_page.dart';
import 'package:eros_fe/store/hive/hive.dart';
import 'package:eros_fe/widget/scroll_edge_effect.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart' as hive;

class _Settings extends GetxService implements EhSettingService {
  _Settings({required bool liquidGlass}) : _glass = liquidGlass.obs;

  final RxBool _glass;

  @override
  bool get liquidGlass => _glass.value;

  @override
  bool get liquidGlassMaterial => true;

  @override
  bool get isTagTranslate => false;

  @override
  bool get isPureDarkTheme => false;

  @override
  RxBool get pureDarkThemeObs => false.obs;

  @override
  bool get debugMode => false;

  @override
  final Rx<ListModeEnum> listMode = ListModeEnum.list.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected setting access: ${invocation.memberName}');
}

class _Tabs extends GetxController implements TabHomeController {
  @override
  void resetTabTapSequence() {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected tab access: ${invocation.memberName}');
}

class _Webdav extends GetxController implements WebdavController {
  _Webdav({this.syncEnabled = false});

  final bool syncEnabled;

  @override
  bool get syncGroupProfile => syncEnabled;

  @override
  Future<List<CustomProfile>> getRemoteGroupList() async =>
      const <CustomProfile>[];

  @override
  Future<void> uploadGroupProfile(
    CustomProfile profile, {
    bool isEncrypt = true,
  }) async {}

  @override
  Future<void> deleteRemoteGroup(CustomProfile? profile) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected sync call: ${invocation.memberName}');
}

class _Tags extends GetxController implements TagController {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected tag call: ${invocation.memberName}');
}

class _TagTrans extends GetxController implements TagTransController {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected tag trans call: ${invocation.memberName}');
}

class _Layout extends LayoutServices {
  @override
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late hive.Box<String> config;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('eros-duo-group-done-');
    hive.Hive.init(root.path);
    config = await hive.Hive.openBox<String>(configBox, bytes: Uint8List(0));
  });

  tearDownAll(() async {
    await hive.Hive.close();
    await root.delete(recursive: true);
  });

  tearDown(() async {
    SettingGlassBar.debugActive = null;
    NativeNavigationBridge.enabled.value = false;
    debugDefaultTargetPlatformOverride = null;
    PlatformCapabilities.debugHostPlatformOverride = null;
    Get.reset();
    await config.clear();
  });

  void registerServices({
    required bool liquidGlass,
    bool syncGroupProfile = false,
    String profileName = 'My Group',
  }) {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
    Get.testMode = true;
    NativeNavigationBridge.enabled.value = true;
    SettingGlassBar.debugActive = liquidGlass;
    Get.put<EhSettingService>(_Settings(liquidGlass: liquidGlass));
    Get.put<LocaleService>(LocaleService());
    final layout = Get.put<LayoutServices>(_Layout());
    final navOwner = Object();
    final registry = layout.mountNavigation(navOwner);
    registry.select(EHRoutes.gallery);
    addTearDown(() => layout.unmountNavigation(navOwner, registry));
    Get.put<TagController>(_Tags());
    Get.put<TagTransController>(_TagTrans());
    Get.put<TabHomeController>(_Tabs());
    Get.put<WebdavController>(_Webdav(syncEnabled: syncGroupProfile));
    final initialProfile = CustomProfile(
      uuid: 'group-1',
      name: profileName,
      listTypeValue: GalleryListType.gallery.name,
    );
    Global.profile = kDefProfile.copyWith(
      customTabConfig: CustomTabConfig(
        lastIndex: 0,
        profiles: [initialProfile],
      ).oN,
    );
    Get.put(ThemeService());
    Get.put(CustomTabbarController());
    Get.replace<CustomProfile>(initialProfile);
  }

  Future<void> finishTest(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
    PlatformCapabilities.debugHostPlatformOverride = null;
  }

  Widget duoApp({
    required AdaptiveEnvironmentSnapshot env,
    required Widget home,
    Brightness brightness = Brightness.dark,
  }) {
    return GetCupertinoApp(
      locale: const Locale('zh', 'CN'),
      supportedLocales: L10n.delegate.supportedLocales,
      localizationsDelegates: const [
        L10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: CupertinoThemeData(brightness: brightness),
      home: MediaQuery(
        data: MediaQueryData(
          size: env.size,
          padding: env.safeArea,
          viewPadding: env.viewPadding,
          viewInsets: env.viewInsets,
        ),
        child: AdaptiveEnvironmentScope(
          snapshot: env,
          child: NativeNavigationScope(child: home),
        ),
      ),
    );
  }

  for (final liquidGlass in [true, false]) {
    for (final brightness in [Brightness.dark, Brightness.light]) {
      testWidgets(
        'iPhone Duo folded keeps CustomProfileSettingPage Done button clear of 84pt vertical bar and tappable (glass=$liquidGlass, $brightness)',
        (tester) async {
          const outerSize = Size(466, 678);
          const barWidth = 84.0;
          const nativeTopBand = 24.0;
          const insets = EdgeInsets.only(top: nativeTopBand, right: barWidth);
          const env = AdaptiveEnvironmentSnapshot(
            size: outerSize,
            safeArea: insets,
            viewPadding: insets,
            windowSafeArea: EdgeInsets.only(right: barWidth),
            systemBarEdge: 'right',
            duoVerticalBar: true,
            nativeSupported: true,
          );
          const verticalBarRect = Rect.fromLTWH(
            466 - barWidth,
            0,
            barWidth,
            678,
          );

          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = outerSize;
          addTearDown(tester.view.reset);

          registerServices(liquidGlass: liquidGlass, profileName: 'Duo Folded');
          final semantics = tester.ensureSemantics();
          try {
            CustomProfile? savedResult;
            final detailKey = Get.nestedKey(detailNavigatorId)!;

            await tester.pumpWidget(
              duoApp(
                env: env,
                brightness: brightness,
                home: AdaptiveBrowseLayout(
                  environment: env,
                  split: false,
                  detailActive: true,
                  primary: const CustomProfilesPage(),
                  detail: Navigator(
                    key: detailKey,
                    onGenerateRoute: (_) => CupertinoPageRoute<void>(
                      builder: (_) => const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            final pushFuture = detailKey.currentState!.push<CustomProfile>(
              CupertinoPageRoute<CustomProfile>(
                builder: (_) => const CustomProfileSettingPage(),
              ),
            );
            pushFuture.then((value) => savedResult = value);
            await tester.pumpAndSettle();

            final doneFinder = find.byKey(
              const ValueKey<String>('custom-profile-done'),
            );
            expect(doneFinder, findsOneWidget);
            final doneRect = tester.getRect(doneFinder);

            // Zero overlap with the 84pt right vertical bar & outer front camera.
            expect(doneRect.overlaps(verticalBarRect), isFalse);
            expect(doneRect.right, lessThanOrEqualTo(outerSize.width - barWidth));
            expect(doneRect.left, greaterThanOrEqualTo(0));
            expect(doneRect.top, greaterThanOrEqualTo(nativeTopBand));
            // Touch target >= 44x44pt.
            expect(doneRect.width, greaterThanOrEqualTo(44));
            expect(doneRect.height, greaterThanOrEqualTo(44));
            // Accessible label & tap action.
            final semanticDone = find.bySemanticsLabel('完成');
            expect(semanticDone, findsOneWidget);
            final semData =
                tester.getSemantics(semanticDone).getSemanticsData();
            expect(semData.hasAction(SemanticsAction.tap), isTrue);

            if (liquidGlass) {
              // Soft scroll edge stays full-bleed across the extended detail pane.
              final edgeRect =
                  tester.getRect(find.byType(SoftScrollEdgeEffect));
              expect(edgeRect.left, 0);
              expect(edgeRect.right, outerSize.width);
            }

            await tester.tap(doneFinder);
            await tester.pumpAndSettle();
            expect(savedResult, isNotNull);
            expect(savedResult!.name, 'Duo Folded');
            expect(tester.takeException(), isNull);
            await finishTest(tester);
          } finally {
            semantics.dispose();
          }
        },
      );
    }
  }

  for (final liquidGlass in [true, false]) {
    testWidgets(
      'iPhone Duo unfolded landscape split keeps Done button clear of 84pt vertical bar and aligns both panes top bars (glass=$liquidGlass)',
      (tester) async {
        const innerSize = Size(951, 669);
        const barWidth = 84.0;
        const nativeTopBand = 24.0;
        const insets = EdgeInsets.only(top: nativeTopBand, right: barWidth);
        const env = AdaptiveEnvironmentSnapshot(
          size: innerSize,
          safeArea: insets,
          viewPadding: insets,
          windowSafeArea: EdgeInsets.only(right: barWidth),
          systemBarEdge: 'right',
          duoVerticalBar: true,
          nativeSupported: true,
        );
        const verticalBarRect = Rect.fromLTWH(
          951 - barWidth,
          0,
          barWidth,
          669,
        );

        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = innerSize;
        addTearDown(tester.view.reset);

        registerServices(
          liquidGlass: liquidGlass,
          syncGroupProfile: true,
          profileName: 'Duo Unfolded',
        );

        CustomProfile? savedResult;
        final primaryKey = Get.nestedKey(primaryNavigatorId)!;
        final detailKey = Get.nestedKey(detailNavigatorId)!;

        await tester.pumpWidget(
          duoApp(
            env: env,
            home: AdaptiveBrowseLayout(
              environment: env,
              split: true,
              sideProportion: 0.0, // narrowest 320pt primary pane stress test
              detailActive: true,
              primary: Navigator(
                key: primaryKey,
                onGenerateRoute: (_) => CupertinoPageRoute<void>(
                  builder: (_) => const SizedBox.expand(),
                ),
              ),
              detail: Navigator(
                key: detailKey,
                onGenerateRoute: (_) => CupertinoPageRoute<void>(
                  builder: (_) => const SizedBox.expand(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        primaryKey.currentState!.push<void>(
          CupertinoPageRoute<void>(builder: (_) => const CustomProfilesPage()),
        );
        final pushFuture = detailKey.currentState!.push<CustomProfile>(
          CupertinoPageRoute<CustomProfile>(
            builder: (_) => const CustomProfileSettingPage(),
          ),
        );
        pushFuture.then((value) => savedResult = value);
        await tester.pumpAndSettle();

        final doneFinder = find.byKey(
          const ValueKey<String>('custom-profile-done'),
        );
        final syncFinder = find.byKey(
          const ValueKey<String>('custom-profiles-sync'),
        );
        final reorderFinder = find.byKey(
          const ValueKey<String>('custom-profiles-reorder'),
        );
        final addFinder = find.byKey(
          const ValueKey<String>('custom-profiles-add'),
        );

        expect(doneFinder, findsOneWidget);
        expect(syncFinder, findsOneWidget);
        expect(reorderFinder, findsOneWidget);
        expect(addFinder, findsOneWidget);

        final doneRect = tester.getRect(doneFinder);
        final syncRect = tester.getRect(syncFinder);
        final reorderRect = tester.getRect(reorderFinder);
        final addRect = tester.getRect(addFinder);

        // Done button in detail pane clears right vertical bar and keeps >=44pt hit area.
        expect(doneRect.overlaps(verticalBarRect), isFalse);
        expect(doneRect.right, lessThanOrEqualTo(innerSize.width - barWidth));
        expect(doneRect.width, greaterThanOrEqualTo(44));
        expect(doneRect.height, greaterThanOrEqualTo(44));

        // Primary pane buttons stay strictly inside the 320pt primary column and >=44pt.
        for (final rect in [syncRect, reorderRect, addRect]) {
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(320));
          expect(rect.width, greaterThanOrEqualTo(44));
          expect(rect.height, greaterThanOrEqualTo(44));
        }

        // Both panes keep the native top band so their navigation bars align horizontally.
        expect(addRect.top, closeTo(doneRect.top, 0.5));
        expect(doneRect.top, greaterThanOrEqualTo(nativeTopBand));

        await tester.tap(doneFinder);
        await tester.pumpAndSettle();
        expect(savedResult, isNotNull);
        expect(savedResult!.name, 'Duo Unfolded');
        expect(tester.takeException(), isNull);
        await finishTest(tester);
      },
    );
  }

  testWidgets(
    'iPhone Duo book-folded split keeps Done button clear of both hinge division and right vertical bar',
    (tester) async {
      const innerSize = Size(951, 669);
      const barWidth = 84.0;
      const foldRect = Rect.fromLTWH(462, 0, 27, 669);
      const verticalBarRect = Rect.fromLTWH(951 - barWidth, 0, barWidth, 669);
      const insets = EdgeInsets.only(top: 24, right: barWidth);
      const env = AdaptiveEnvironmentSnapshot(
        size: innerSize,
        safeArea: insets,
        viewPadding: insets,
        windowSafeArea: EdgeInsets.only(right: barWidth),
        reservedRegions: [
          AdaptiveRegion(
            frame: foldRect,
            kind: AdaptiveRegionKind.division,
            active: true,
          ),
        ],
        systemBarEdge: 'right',
        duoVerticalBar: true,
        nativeSupported: true,
      );

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = innerSize;
      addTearDown(tester.view.reset);

      registerServices(liquidGlass: true, profileName: 'Duo Book');
      final detailKey = Get.nestedKey(detailNavigatorId)!;

      await tester.pumpWidget(
        duoApp(
          env: env,
          home: AdaptiveBrowseLayout(
            environment: env,
            split: true,
            detailActive: true,
            primary: const CustomProfilesPage(),
            detail: Navigator(
              key: detailKey,
              onGenerateRoute: (_) => CupertinoPageRoute<void>(
                builder: (_) => const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      detailKey.currentState!.push<CustomProfile>(
        CupertinoPageRoute<CustomProfile>(
          builder: (_) => const CustomProfileSettingPage(),
        ),
      );
      await tester.pumpAndSettle();

      final doneRect = tester.getRect(
        find.byKey(const ValueKey<String>('custom-profile-done')),
      );
      expect(doneRect.overlaps(foldRect), isFalse);
      expect(doneRect.left, greaterThanOrEqualTo(foldRect.right));
      expect(doneRect.overlaps(verticalBarRect), isFalse);
      expect(doneRect.right, lessThanOrEqualTo(innerSize.width - barWidth));
      expect(doneRect.width, greaterThanOrEqualTo(44));
      expect(doneRect.height, greaterThanOrEqualTo(44));
      expect(tester.takeException(), isNull);
      await finishTest(tester);
    },
  );

  testWidgets(
    'iPhone Duo left-edge vertical bar keeps SettingGlassBar back button clear of left 84pt bar',
    (tester) async {
      const outerSize = Size(466, 678);
      const barWidth = 84.0;
      const insets = EdgeInsets.only(top: 24, left: barWidth);
      const env = AdaptiveEnvironmentSnapshot(
        size: outerSize,
        safeArea: insets,
        viewPadding: insets,
        windowSafeArea: EdgeInsets.only(left: barWidth),
        systemBarEdge: 'left',
        duoVerticalBar: true,
        nativeSupported: true,
      );

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = outerSize;
      addTearDown(tester.view.reset);

      registerServices(liquidGlass: true, profileName: 'Duo Left Bar');
      final detailKey = Get.nestedKey(detailNavigatorId)!;

      await tester.pumpWidget(
        duoApp(
          env: env,
          home: AdaptiveBrowseLayout(
            environment: env,
            split: false,
            detailActive: true,
            primary: const SizedBox.expand(),
            detail: Navigator(
              key: detailKey,
              onGenerateRoute: (_) => CupertinoPageRoute<void>(
                builder: (_) => const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      detailKey.currentState!.push<CustomProfile>(
        CupertinoPageRoute<CustomProfile>(
          builder: (_) => const CustomProfileSettingPage(),
        ),
      );
      await tester.pumpAndSettle();

      final backRect = tester.getRect(find.bySemanticsLabel('返回'));
      final doneRect = tester.getRect(
        find.byKey(const ValueKey<String>('custom-profile-done')),
      );
      expect(backRect.left, greaterThanOrEqualTo(barWidth));
      expect(doneRect.right, lessThanOrEqualTo(outerSize.width));
      expect(tester.takeException(), isNull);
      await finishTest(tester);
    },
  );

  testWidgets(
    'regular iPhone portrait and landscape keep expected SettingGlassBar insets without regression',
    (tester) async {
      // Portrait iPhone (no vertical bar): top pins to windowSafeArea.top (59pt), horizontal 0.
      const portraitSize = Size(402, 874);
      const portraitEnv = AdaptiveEnvironmentSnapshot(
        size: portraitSize,
        safeArea: EdgeInsets.only(top: 103, bottom: 34),
        viewPadding: EdgeInsets.only(top: 103, bottom: 34),
        windowSafeArea: EdgeInsets.only(top: 59, bottom: 34),
        systemBarEdge: 'top',
        duoVerticalBar: false,
        nativeSupported: true,
      );

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = portraitSize;
      addTearDown(tester.view.reset);

      registerServices(liquidGlass: true, profileName: 'Regular Phone');
      await tester.pumpWidget(
        duoApp(env: portraitEnv, home: const CustomProfileSettingPage()),
      );
      await tester.pumpAndSettle();

      final portraitDone = tester.getRect(
        find.byKey(const ValueKey<String>('custom-profile-done')),
      );
      // _OwnBarInsets pins top to stableSafeArea.top (59pt) when no vertical bar.
      expect(portraitDone.top, closeTo(59, 0.5));
      // Right edge matches 16pt capsule margin + 4pt inner padding = 20pt from right edge.
      expect(portraitDone.right, closeTo(portraitSize.width - 20, 0.5));

      // Landscape iPhone with Dynamic Island (59pt left/right safe area).
      const landscapeSize = Size(874, 402);
      const landscapeEnv = AdaptiveEnvironmentSnapshot(
        size: landscapeSize,
        safeArea: EdgeInsets.only(left: 59, right: 59, bottom: 21),
        viewPadding: EdgeInsets.only(left: 59, right: 59, bottom: 21),
        windowSafeArea: EdgeInsets.only(left: 59, right: 59, bottom: 21),
        duoVerticalBar: false,
        nativeSupported: true,
      );
      tester.view.physicalSize = landscapeSize;
      await tester.pumpWidget(
        duoApp(env: landscapeEnv, home: const CustomProfileSettingPage()),
      );
      await tester.pumpAndSettle();

      final landscapeDone = tester.getRect(
        find.byKey(const ValueKey<String>('custom-profile-done')),
      );
      expect(landscapeDone.right, lessThanOrEqualTo(landscapeSize.width - 59));
      expect(tester.takeException(), isNull);
      await finishTest(tester);
    },
  );
}
