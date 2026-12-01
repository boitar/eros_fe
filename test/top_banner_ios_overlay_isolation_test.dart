import 'dart:async';

import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/update_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/parser/dawn_reward_parser.dart';
import 'package:eros_fe/common/service/auth_session_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/login/widget/login_material_chrome.dart';
import 'package:eros_fe/utils/liquid_glass.dart';
import 'package:eros_fe/widget/appkit_interaction.dart';
import 'package:eros_fe/widget/auth_expiry_top_banner.dart';
import 'package:eros_fe/widget/flutter_glass.dart';
import 'package:eros_fe/widget/liquid_glass_popup.dart';
import 'package:eros_fe/widget/liquid_glass_rail.dart';
import 'package:eros_fe/widget/segmented_rail.dart';
import 'package:eros_fe/widget/top_banner_queue.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _TestSettings extends GetxService implements EhSettingService {
  bool _liquidGlass = true;
  GlassMaterial _glassMaterial = GlassMaterial.liquid;

  @override
  bool get liquidGlass => _liquidGlass;
  @override
  set liquidGlass(bool val) => _liquidGlass = val;

  @override
  GlassMaterial get glassMaterial => _glassMaterial;
  @override
  set glassMaterial(GlassMaterial val) => _glassMaterial = val;

  @override
  final RxBool vibrate = false.obs;
  @override
  bool get isPureDarkTheme => false;
  @override
  RxBool get pureDarkThemeObs => false.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected setting $invocation');
}

class _FakeLoggedInUserController extends GetxService
    implements UserController {
  @override
  bool get isLogin => true;

  @override
  Rx<User> user = const User(
    memberId: '10086',
    passHash: 'test-hash',
    username: 'Tester',
  ).obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MountProbe extends StatefulWidget {
  const _MountProbe({required this.onInit, required this.child});

  final VoidCallback onInit;
  final Widget child;

  @override
  State<_MountProbe> createState() => _MountProbeState();
}

class _MountProbeState extends State<_MountProbe> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PlatformViewSpy {
  _PlatformViewSpy() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('eros/liquid-glass-cache'),
      (call) async {
        if (call.method == 'release' && call.arguments is Map) {
          final args = call.arguments as Map<dynamic, dynamic>;
          released.add('${args['kind']}:${args['cacheId']}');
        }
        return null;
      },
    );
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        final args = call.arguments as Map<dynamic, dynamic>;
        final id = args['id'] as int;
        final viewType = args['viewType'] as String;
        final params = const StandardMessageCodec().decodeMessage(
          ByteData.sublistView(args['params'] as Uint8List),
        ) as Map<dynamic, dynamic>;
        if (viewType == 'eros/liquid-glass-categories') {
          categoryCacheIds.add(params['cacheId']);
        } else if (viewType == LiquidGlassPlatform.viewType) {
          glassCacheIds.add(params['cacheId']);
        }
        final channelName = viewType == 'eros/liquid-glass-categories'
            ? 'eros/liquid-glass-categories/$id'
            : 'eros/liquid-glass/$id';
        createdChannels.add(channelName);
        messenger.setMockMethodCallHandler(MethodChannel(channelName), (
          viewCall,
        ) async {
          if (viewCall.method == 'update' && holdCategoryUpdate) {
            final completer = Completer<void>();
            updateCompleters.add(completer);
            await completer.future;
          }
          return null;
        });
      }
      return null;
    });
  }

  final List<Object?> categoryCacheIds = <Object?>[];
  final List<Object?> glassCacheIds = <Object?>[];
  final List<String> released = <String>[];
  final List<String> createdChannels = <String>[];
  final List<Completer<void>> updateCompleters = <Completer<void>>[];
  bool holdCategoryUpdate = false;

  void dispose() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('eros/liquid-glass-cache'),
      null,
    );
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    for (final channelName in createdChannels) {
      messenger.setMockMethodCallHandler(MethodChannel(channelName), null);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _TestSettings settings;

  setUp(() {
    Get.testMode = true;
    Global.profile = kDefProfile;
    PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
    FlutterGlassRuntime.debugAvailable = null;
    settings = _TestSettings();
    Get.put<EhSettingService>(settings);
    Get.put(ThemeService());
  });

  tearDown(() async {
    PlatformCapabilities.debugHostPlatformOverride = null;
    FlutterGlassRuntime.debugAvailable = null;
    await LiquidGlassAccessibilitySettings.stopWatching();
    Get.reset();
  });

  Widget buildSegmentedHome({
    required Widget child,
    List<NavigatorObserver> observers = const <NavigatorObserver>[],
    Brightness brightness = Brightness.light,
  }) {
    return GetCupertinoApp(
      locale: const Locale('zh', 'CN'),
      supportedLocales: L10n.delegate.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        L10n.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: CupertinoThemeData(brightness: brightness),
      navigatorObservers: observers,
      home: child,
    );
  }

  Widget buildTopSegmentedRail() {
    return CupertinoPageScaffold(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: 44,
            child: SegmentedRail(
              selectedIndex: 0,
              items: <LiquidGlassRailCategory>[
                LiquidGlassRailCategory(id: 'a', title: 'Group A', onTap: () {}),
                LiquidGlassRailCategory(id: 'b', title: 'Group B', onTap: () {}),
              ],
              accessory: LiquidGlassRailAction(
                icon: CupertinoIcons.line_horizontal_3,
                label: '分组管理',
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  final categoryViewFinder = find.byWidgetPredicate(
    (w) => w is UiKitView && w.viewType == 'eros/liquid-glass-categories',
  );
  final glassViewFinder = find.byWidgetPredicate(
    (w) => w is UiKitView && w.viewType == LiquidGlassPlatform.viewType,
  );
  final categoryUnderlayFinder = find.byKey(
    const ValueKey<String>('native-category-rail-modal-underlay'),
  );
  final glassUnderlayFinder = find.byKey(
    const ValueKey<String>('liquid-glass-modal-underlay'),
  );

  group('iOS TopBannerOverlayHost UiKitView yield & top-edge clipping', () {
    testWidgets(
      'Dawn reward banner unmounts underlying iOS UiKitViews across enter/rest/exit, preserves cacheId & child tree, and keeps AppKit non-blocking',
      (tester) async {
        final spy = _PlatformViewSpy();
        addTearDown(spy.dispose);

        final queue = TopBannerQueue();
        int childMounts = 0;

        await tester.pumpWidget(
          buildSegmentedHome(
            child: TopBannerOverlayHost(
              queue: queue,
              animationDuration: const Duration(milliseconds: 240),
              child: _MountProbe(
                onInit: () => childMounts++,
                child: buildTopSegmentedRail(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(childMounts, 1);
        expect(AppKitInteraction.blocked, isFalse);
        expect(categoryViewFinder, findsOneWidget);
        expect(glassViewFinder, findsOneWidget);
        expect(categoryUnderlayFinder, findsNothing);
        expect(glassUnderlayFinder, findsNothing);
        final initialCategoryCacheId = spy.categoryCacheIds.single;
        final initialGlassCacheId = spy.glassCacheIds.single;

        // Enqueue Dawn reward banner -> first frame immediately yields both
        // UiKitViews to Flutter underlays without remounting child or blocking
        // non-modal AppKit interaction.
        queue.enqueueDawnReward(
          const DawnReward(exp: 25, credits: 500, gp: 250),
          duration: const Duration(seconds: 4),
          id: 'dawn-ios-repro',
        );
        await tester.pump();
        expect(childMounts, 1);
        expect(AppKitInteraction.blocked, isFalse);
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);
        expect(categoryUnderlayFinder, findsOneWidget);
        expect(glassUnderlayFinder, findsOneWidget);

        // Mid-enter animation & full rest: UiKitViews stay unmounted.
        await tester.pump(const Duration(milliseconds: 120));
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.byKey(const ValueKey<String>('dawn-reward-top-banner')),
          findsOneWidget,
        );
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);

        // Verify top-edge clipper clips at y = 0 (preventing overlap into
        // native navigation bar) while preserving generous shadow bleed.
        final slotFinder = find.byKey(
          const ValueKey<String>('top-banner-slot-dawn-ios-repro'),
        );
        final clipRectWidget = tester.widget<ClipRect>(
          find.descendant(of: slotFinder, matching: find.byType(ClipRect)).first,
        );
        expect(clipRectWidget.clipper, isNotNull);
        final clipBounds = clipRectWidget.clipper!.getClip(const Size(360, 64));
        expect(clipBounds.top, 0);
        expect(clipBounds.left, lessThan(-20));
        expect(clipBounds.right, greaterThan(380));
        expect(clipBounds.bottom, greaterThan(90));

        // Tap to dismiss -> mid-exit animation still keeps UiKitViews unmounted.
        spy.holdCategoryUpdate = true;
        await tester.tap(
          find.byKey(const ValueKey<String>('dawn-reward-top-banner')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);

        // Finish exit animation -> both UiKitViews remount with original
        // cacheId; category underlay stays until update + post-frame commit.
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump();
        await tester.pump();
        expect(childMounts, 1);
        expect(
          find.byKey(const ValueKey<String>('dawn-reward-top-banner')),
          findsNothing,
        );
        expect(categoryViewFinder, findsOneWidget);
        expect(glassViewFinder, findsOneWidget);
        expect(
          spy.categoryCacheIds,
          <Object?>[initialCategoryCacheId, initialCategoryCacheId],
        );
        expect(
          spy.glassCacheIds,
          <Object?>[initialGlassCacheId, initialGlassCacheId],
        );
        expect(spy.updateCompleters, hasLength(1));
        expect(categoryUnderlayFinder, findsOneWidget);

        spy.updateCompleters.single.complete();
        await tester.pumpAndSettle();
        expect(categoryUnderlayFinder, findsNothing);
        expect(glassUnderlayFinder, findsNothing);
        expect(AppKitInteraction.blocked, isFalse);
      },
    );

    testWidgets(
      'queued AuthExpiry -> Dawn -> AppUpdate banners keep UiKitViews yielded continuously without intermediate remount',
      (tester) async {
        final spy = _PlatformViewSpy();
        addTearDown(spy.dispose);

        DateTime fakeNow = DateTime(2026, 11, 1, 10, 0);
        Get.put<UserController>(_FakeLoggedInUserController());
        final authService = Get.put<AuthSessionService>(
          AuthSessionService(clock: () => fakeNow, traceProbe: () async => null),
        );
        authService.recordAuthSuccess(
          memberId: '10086',
          method: AuthMethodKind.password,
          hasExAccess: true,
        );
        fakeNow = DateTime(2026, 11, 29, 12, 0);
        authService.resetSessionBannerFlag();

        final queue = TopBannerQueue();
        await tester.pumpWidget(
          buildSegmentedHome(
            child: AuthExpiryTopBannerHost(
              queue: queue,
              launchDelay: const Duration(milliseconds: 30),
              autoHideDuration: const Duration(seconds: 2),
              enableAutoUpdateCheck: false,
              child: buildTopSegmentedRail(),
            ),
          ),
        );
        await tester.pump();
        expect(spy.categoryCacheIds, hasLength(1));
        expect(spy.glassCacheIds, hasLength(1));

        // 1) Auth expiry banner arrives automatically.
        await tester.pump(const Duration(milliseconds: 40));
        await tester.pump(const Duration(milliseconds: 350));
        expect(
          find.byKey(const ValueKey<String>('auth-expiry-top-banner')),
          findsOneWidget,
        );
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);

        // Queue Dawn & AppUpdate behind AuthExpiry.
        queue.enqueueDawnReward(
          const DawnReward(exp: 20, credits: 500),
          duration: const Duration(seconds: 2),
          id: 'queued-dawn',
        );
        queue.enqueueAppUpdate(
          const UpdateReleaseInfo(
            tagName: 'v1.12.1',
            version: '1.12.1',
            name: 'Eros-FE v1.12.1',
            body: 'Notes',
            htmlUrl: 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
            isPrerelease: false,
          ),
          duration: const Duration(seconds: 2),
          onOpenDetails: () {},
        );

        // Wait for AuthExpiry -> Dawn transition.
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 360));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 360));
        expect(
          find.byKey(const ValueKey<String>('dawn-reward-top-banner')),
          findsOneWidget,
        );
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);
        // Zero intermediate UiKitView remounts between consecutive banners.
        expect(spy.categoryCacheIds, hasLength(1));
        expect(spy.glassCacheIds, hasLength(1));

        // Dismiss Dawn -> transitions directly to AppUpdate without remount.
        await tester.tap(
          find.byKey(const ValueKey<String>('dawn-reward-top-banner')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 360));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 360));
        expect(
          find.byKey(const ValueKey<String>('app-update-top-banner')),
          findsOneWidget,
        );
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);
        expect(spy.categoryCacheIds, hasLength(1));
        expect(spy.glassCacheIds, hasLength(1));

        // Swipe up to dismiss AppUpdate -> queue empty -> UiKitViews restore once.
        await tester.fling(
          find.byKey(const ValueKey<String>('app-update-top-banner')),
          const Offset(0, -160),
          600,
        );
        await tester.pumpAndSettle();
        expect(categoryViewFinder, findsOneWidget);
        expect(glassViewFinder, findsOneWidget);
        expect(spy.categoryCacheIds, hasLength(2));
        expect(spy.glassCacheIds, hasLength(2));
      },
    );

    testWidgets(
      'coexists cleanly with root modals regardless of dismissal order and never marks topmost modal as yielded',
      (tester) async {
        final spy = _PlatformViewSpy();
        addTearDown(spy.dispose);

        final rootModals = AppKitModalObserver(root: true);
        addTearDown(rootModals.dispose);
        final queue = TopBannerQueue();

        await tester.pumpWidget(
          buildSegmentedHome(
            observers: <NavigatorObserver>[rootModals],
            child: TopBannerOverlayHost(
              queue: queue,
              animationDuration: const Duration(milliseconds: 120),
              child: Builder(
                builder: (pageContext) => Stack(
                  children: <Widget>[
                    buildTopSegmentedRail(),
                    Center(
                      child: CupertinoButton(
                        onPressed: () {
                          showCupertinoDialog<void>(
                            context: pageContext,
                            builder: (dialogContext) => EhAlertDialog(
                              insetForm: true,
                              title: const Text('测试弹窗'),
                              content: Builder(
                                builder: (innerContext) => Text(
                                  AppKitInteraction.shouldYieldUiKitViews(
                                        innerContext,
                                      )
                                      ? 'dialog-yielded'
                                      : 'dialog-topmost',
                                ),
                              ),
                              actions: <Widget>[
                                CupertinoDialogAction(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(),
                                  child: const Text('关闭弹窗'),
                                ),
                              ],
                            ),
                          );
                        },
                        child: const Text('打开弹窗'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(categoryViewFinder, findsOneWidget);
        expect(glassViewFinder, findsOneWidget);

        // 1) Show Dawn banner AND open root dialog -> dialog itself stays topmost.
        queue.enqueueDawnReward(
          const DawnReward(exp: 10),
          duration: const Duration(seconds: 5),
          id: 'coexist-1',
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(categoryViewFinder, findsNothing);

        await tester.tap(find.text('打开弹窗'));
        await tester.pumpAndSettle();
        expect(find.text('dialog-topmost'), findsOneWidget);
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);

        // 2) Close dialog first while Dawn banner is still active -> UiKitViews
        // MUST remain unmounted until Dawn banner also dismisses.
        await tester.tap(find.text('关闭弹窗'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('dawn-reward-top-banner')),
          findsOneWidget,
        );
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);

        // 3) Dismiss Dawn banner -> UiKitViews restore cleanly.
        await tester.tap(
          find.byKey(const ValueKey<String>('dawn-reward-top-banner')),
        );
        await tester.pumpAndSettle();
        expect(categoryViewFinder, findsOneWidget);
        expect(glassViewFinder, findsOneWidget);

        // 4) Reverse order: open both, let banner auto-hide first while dialog
        // stays open -> UiKitViews remain unmounted until dialog closes.
        queue.enqueueDawnReward(
          const DawnReward(exp: 15),
          duration: const Duration(milliseconds: 300),
          id: 'coexist-2',
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(find.text('打开弹窗'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          find.byKey(const ValueKey<String>('dawn-reward-top-banner')),
          findsNothing,
        );
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);

        await tester.tap(find.text('关闭弹窗'));
        await tester.pumpAndSettle();
        expect(categoryViewFinder, findsOneWidget);
        expect(glassViewFinder, findsOneWidget);
      },
    );
  });

  group('LoginFloatingMaterial outer shadow & material mode regression', () {
    testWidgets(
      'glass and frosted materials place BlurStyle.outer drop shadows outside BackdropFilter/ClipRRect across light/dark and solid fallback omits BackdropFilter',
      (tester) async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final List<bool> accessibilityEvents = <bool>[];
        messenger.setMockMethodCallHandler(
          const MethodChannel('eros/accessibility-settings'),
          (call) async {
            if (call.method == 'listen' && accessibilityEvents.isNotEmpty) {
              const codec = StandardMethodCodec();
              await messenger.handlePlatformMessage(
                'eros/accessibility-settings',
                codec.encodeSuccessEnvelope(accessibilityEvents.last),
                null,
              );
            }
            return null;
          },
        );
        addTearDown(() {
          messenger.setMockMethodCallHandler(
            const MethodChannel('eros/accessibility-settings'),
            null,
          );
        });

        // 1) iOS frosted path (light & dark, reduceTransparency == false).
        accessibilityEvents.add(false);
        for (final brightness in Brightness.values) {
          PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
          settings.liquidGlass = true;
          settings.glassMaterial = GlassMaterial.liquid;

          await tester.pumpWidget(
            buildSegmentedHome(
              brightness: brightness,
              child: const Center(
                child: LoginFloatingMaterial(
                  radius: 29,
                  child: Text('Dawn Reward'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final materialFinder = find.byType(LoginFloatingMaterial);
          final backdropFinder = find.descendant(
            of: materialFinder,
            matching: find.byType(BackdropFilter),
          );
          expect(backdropFinder, findsOneWidget);

          final outerDecorated = tester.widget<DecoratedBox>(
            find
                .descendant(
                  of: materialFinder,
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          final outerBox = outerDecorated.decoration as BoxDecoration;
          expect(outerBox.boxShadow, isNotEmpty);
          expect(
            outerBox.boxShadow!.every((s) => s.blurStyle == BlurStyle.outer),
            isTrue,
          );

          final innerDecorated = tester.widget<DecoratedBox>(
            find
                .descendant(
                  of: backdropFinder,
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          final innerBox = innerDecorated.decoration as BoxDecoration;
          expect(innerBox.boxShadow, isNull);
        }

        // 2) Glass branch (non-UIKit Flutter glass path, shader disabled fallback):
        // boxShadow must also stay outside ClipRRect/BackdropFilter.
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.android;
        FlutterGlassRuntime.debugAvailable = true;
        settings.liquidGlass = true;
        settings.glassMaterial = GlassMaterial.liquid;

        await tester.pumpWidget(
          GlassCapabilityScope(
            child: GlassPreference(
              enabled: true,
              material: GlassMaterial.liquid,
              child: buildSegmentedHome(
                child: const Center(
                  child: LoginFloatingMaterial(
                    radius: 29,
                    child: Text('Glass Pill'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final glassOuter = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byType(LoginFloatingMaterial),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        final glassOuterBox = glassOuter.decoration as BoxDecoration;
        expect(glassOuterBox.boxShadow, isNotEmpty);
        expect(
          glassOuterBox.boxShadow!.every((s) => s.blurStyle == BlurStyle.outer),
          isTrue,
        );

        // 3) iOS reduceTransparency == true fallback: push event on the live
        // EventChannel stream so LoginFloatingMaterial degrades to solid
        // without BackdropFilter.
        accessibilityEvents.add(true);
        const StandardMethodCodec codec = StandardMethodCodec();
        await messenger.handlePlatformMessage(
          'eros/accessibility-settings',
          codec.encodeSuccessEnvelope(true),
          null,
        );
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        settings.liquidGlass = true;
        settings.glassMaterial = GlassMaterial.liquid;
        await tester.pumpWidget(
          buildSegmentedHome(
            child: const Center(
              child: LoginFloatingMaterial(
                key: ValueKey<String>('reduce-transparency-pill'),
                radius: 29,
                child: Text('Reduced Transparency Pill'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('reduce-transparency-pill')),
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );
        // Reset reduceTransparency back to false so subsequent tests start clean.
        await messenger.handlePlatformMessage(
          'eros/accessibility-settings',
          codec.encodeSuccessEnvelope(false),
          null,
        );

        // 4) iOS solid fallback (liquidGlass == false): no BackdropFilter.
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        settings.liquidGlass = false;
        await tester.pumpWidget(
          buildSegmentedHome(
            child: const Center(
              child: LoginFloatingMaterial(
                radius: 29,
                child: Text('Solid Pill'),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          find.descendant(
            of: find.byType(LoginFloatingMaterial),
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'non-native-shell LiquidGlassRail also yields all UiKitViews while Dawn banner is shown and cleans up on host disposal',
      (tester) async {
        final spy = _PlatformViewSpy();
        addTearDown(spy.dispose);

        final queue = TopBannerQueue();
        await tester.pumpWidget(
          buildSegmentedHome(
            child: TopBannerOverlayHost(
              queue: queue,
              animationDuration: const Duration(milliseconds: 120),
              child: CupertinoPageScaffold(
                child: Stack(
                  children: <Widget>[
                    LiquidGlassRail(
                      title: '画廊',
                      safeTop: 44,
                      fadeProgress: 0,
                      layout: LiquidGlassTopBarLayout.inline,
                      categories: <LiquidGlassRailCategory>[
                        LiquidGlassRailCategory(title: '热门', onTap: () {}),
                        LiquidGlassRailCategory(title: '画廊', onTap: () {}),
                      ],
                      selectedIndex: 0,
                      categoryTrailing: <LiquidGlassRailAction>[
                        LiquidGlassRailAction(
                          icon: CupertinoIcons.bars,
                          label: '分组管理',
                          onPressed: () {},
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(categoryViewFinder, findsOneWidget);
        expect(glassViewFinder, findsOneWidget);

        queue.enqueueDawnReward(
          const DawnReward(exp: 30, credits: 600),
          duration: const Duration(seconds: 4),
          id: 'rail-yield-dawn',
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(categoryViewFinder, findsNothing);
        expect(glassViewFinder, findsNothing);
        expect(categoryUnderlayFinder, findsOneWidget);
        expect(glassUnderlayFinder, findsOneWidget);

        // Dispose host abruptly while banner is visible -> no leaks or errors.
        await tester.pumpWidget(const SizedBox.shrink());
        expect(AppKitInteraction.blocked, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
